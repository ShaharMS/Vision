package vision.formats._internal;

import vision.ds.ByteArray;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.exceptions.ImageLoadingFailed;
import vision.exceptions.ImageSavingFailed;
import vision.native.portable.CpuImage;

/** Vision 3 stores dimensions and ARGB pixels. Selection state is deliberately excluded. **/
class VisionImage {
	static inline final SIGNATURE = 0x33534956;
	static inline final HEADER_BYTE_COUNT = 12;

	/**
		Export a Vision 3 record with the VIS3 signature, 32-bit width and height,
		and row-major ARGB bytes. The selection is runtime state and is omitted.
		Raises ImageSavingFailed when the header and raster cannot fit in one byte array.
	**/
	public static function write(image:Image):ByteArray {
		final pixels = image.exportToBytes();
		if (pixels.length > 0x7fffffff - HEADER_BYTE_COUNT) throw new ImageSavingFailed(VISION, "Image is too large");
		final bytes = new ByteArray(HEADER_BYTE_COUNT + pixels.length);
		bytes.setInt32(0, SIGNATURE);
		bytes.setInt32(4, image.width);
		bytes.setInt32(8, image.height);
		bytes.blit(HEADER_BYTE_COUNT, pixels, 0, pixels.length);
		return bytes;
	}

	/**
		Decodes a Vision 3 raster or a legacy Vision record. The new layout has
		a 12-byte header and an explicit height. Legacy files have five width
		and selection fields, a shape byte, and pixels. The payload size identifies
		the legacy field width and provides the raster height. Nondefault legacy
		selection fields restore a corresponding view. Invalid records raise ImageLoadingFailed.
	**/
	public static function read(bytes:ByteArray):Image {
		if (bytes.length >= HEADER_BYTE_COUNT && bytes.length % 4 == 0 && bytes.getInt32(0) == SIGNATURE) {
			final width = bytes.getInt32(4), height = bytes.getInt32(8);
			if (width < 0 || height < 0 || !CpuImage.canStorePixels(width * 1.0 * height)
				|| width * 1.0 * height * 4 != bytes.length - HEADER_BYTE_COUNT) throw invalid();
			return Image.loadFromBytes(bytes.sub(HEADER_BYTE_COUNT, bytes.length - HEADER_BYTE_COUNT), width, height);
		}
		final fieldByteCount = bytes.length >= 21 && (bytes.length - 21) % 4 == 0 ? 4 : 2;
		final pixelOffset = fieldByteCount * 5 + 1;
		if (bytes.length < pixelOffset || (bytes.length - pixelOffset) % 4 != 0) throw invalid();
		/**
			Reads one legacy header field with the width derived from the record layout.
		**/
		function readField(index:Int):Int return fieldByteCount == 4 ? bytes.getInt32(index * fieldByteCount) : bytes.getUInt16(index * fieldByteCount);
		final width = readField(0);
		final length = bytes.length - pixelOffset;
		if (width < 0 || (width == 0 && length != 0) || (width > 0 && length % (width * 4.0) != 0)) throw invalid();
		final height = width == 0 ? 0 : Std.int(length / (width * 4.0));
		final image = Image.loadFromBytes(bytes.sub(pixelOffset, length), width, height);
		final x = readField(1), y = readField(2), viewWidth = readField(3), viewHeight = readField(4);
		final shape = bytes[pixelOffset - 1];
		if (shape > 5 || x < 0 || y < 0 || viewWidth < 0 || viewHeight < 0) throw invalid();
		if (x != 0 || y != 0 || viewWidth != 0 || viewHeight != 0 || shape != 0) {
			final boundsWidth = viewWidth == 0 ? width : viewWidth, boundsHeight = viewHeight == 0 ? height : viewHeight;
			final view = switch shape {
				case 2, 3: ImageView.ellipse(x, y, boundsWidth, boundsHeight);
				case 4, 5: ImageView.rhombus(x, y, boundsWidth, boundsHeight);
				default: ImageView.rectangle(x, y, boundsWidth, boundsHeight);
			};
			image.setView(shape % 2 == 1 ? view.invert({x: 0, y: 0, width: width, height: height}) : view);
		}
		return image;
	}

	/**
		Constructs the error used for malformed Vision image records.
	**/
	static function invalid():ImageLoadingFailed return new ImageLoadingFailed(VISION, "Invalid Vision image");
}
