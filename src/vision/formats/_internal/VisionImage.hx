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
	static inline final HEADER = 12;

	public static function write(image:Image):ByteArray {
		final pixels = image.exportToBytes();
		if (pixels.length > 0x7fffffff - HEADER) throw new ImageSavingFailed(VISION, "Image is too large");
		final bytes = new ByteArray(HEADER + pixels.length);
		bytes.setInt32(0, SIGNATURE);
		bytes.setInt32(4, image.width);
		bytes.setInt32(8, image.height);
		bytes.blit(HEADER, pixels, 0, pixels.length);
		return bytes;
	}

	/** Reads Vision 3 and legacy 11-byte or 21-byte headers, including legacy selections. **/
	public static function read(bytes:ByteArray):Image {
		if (bytes.length >= HEADER && bytes.length % 4 == 0 && bytes.getInt32(0) == SIGNATURE) {
			final width = bytes.getInt32(4), height = bytes.getInt32(8);
			if (width < 0 || height < 0 || !CpuImage.canStorePixels(width * 1.0 * height)
				|| width * 1.0 * height * 4 != bytes.length - HEADER) throw invalid();
			return Image.loadFromBytes(bytes.sub(HEADER, bytes.length - HEADER), width, height);
		}
		final field = bytes.length >= 21 && (bytes.length - 21) % 4 == 0 ? 4 : 2;
		final offset = field * 5 + 1;
		if (bytes.length < offset || (bytes.length - offset) % 4 != 0) throw invalid();
		function readField(index:Int):Int return field == 4 ? bytes.getInt32(index * field) : bytes.getUInt16(index * field);
		final width = readField(0);
		final length = bytes.length - offset;
		if (width < 0 || (width == 0 && length != 0) || (width > 0 && length % (width * 4.0) != 0)) throw invalid();
		final height = width == 0 ? 0 : Std.int(length / (width * 4.0));
		final image = Image.loadFromBytes(bytes.sub(offset, length), width, height);
		final x = readField(1), y = readField(2), w = readField(3), h = readField(4);
		final shape = bytes[offset - 1];
		if (shape > 5 || x < 0 || y < 0 || w < 0 || h < 0) throw invalid();
		if (x != 0 || y != 0 || w != 0 || h != 0 || shape != 0) {
			final boundsWidth = w == 0 ? width : w, boundsHeight = h == 0 ? height : h;
			final view = switch shape {
				case 2, 3: ImageView.ellipse(x, y, boundsWidth, boundsHeight);
				case 4, 5: ImageView.rhombus(x, y, boundsWidth, boundsHeight);
				default: ImageView.rectangle(x, y, boundsWidth, boundsHeight);
			};
			image.setView(shape % 2 == 1 ? view.invert({x: 0, y: 0, width: width, height: height}) : view);
		}
		return image;
	}

	static function invalid():ImageLoadingFailed return new ImageLoadingFailed(VISION, "Invalid Vision image");
}
