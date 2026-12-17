package vision.native.portable;

using vision.tools.ImageTools;

import vision.ds.ByteArray;
import vision.ds.Color;
import vision.ds.Image;
import vision.exceptions.VisionError;
import vision.native.ImageBackend.ImageOperation;
import vision.tools.MathTools;
import vision.native.ImageBackend.DeviceImageStorage;

/** Owns CPU pixel bytes and synchronizes optional graphics storage. Selection state belongs to ImageBackend. **/
@:noCompletion
class CpuImage {
	public final width:Int;
	public final height:Int;
	final packed:ByteArray;
	// Callers with a mutable byte reference can write without going through writePixels().
	var exposed:Bool;
	/** Optional pixel storage supplied by a graphics backend, when available. **/
	public var deviceStorage(default, null):DeviceImageStorage;
	// CPU writes invalidate the device copy. Device transforms invalidate the CPU pixels.
	// The next access to a stale copy synchronizes it with the current one.
	var cpuValid = true;
	var deviceValid = false;

	/**
		Wraps packed row-major ARGB bytes with fixed dimensions. The exposed flag records whether another caller can mutate the bytes directly.
	**/
	public function new(packed:ByteArray, width:Int, height:Int, exposed:Bool = false) {
		this.packed = packed;
		this.width = width;
		this.height = height;
		this.exposed = exposed;
	}

	/**
		Returns an independent copy of the latest pixel bytes, reading back device pixels if needed.
	**/
	public function exportPixels():ByteArray {
		final pixels = readPixels();
		return pixels.sub(0, pixels.length);
	}

	/**
		Decodes the latest packed pixels into a row-major array of Color values.
	**/
	public function colors():Array<Color> {
		final pixels = readPixels();
		final result:Array<Color> = [];
		var offset = 0;
		while (offset < pixels.length) {
			result.push(Color.fromRGBA(pixels[offset + 1], pixels[offset + 2], pixels[offset + 3], pixels[offset]));
			offset += 4;
		}
		return result;
	}

	public var isGpuBacked(get, never):Bool;

	inline function get_isGpuBacked():Bool
		return this.deviceStorage != null && this.deviceStorage.isAvailable();

	/**
		Reads the current color at a zero-based linear pixel index, without checking image coordinates or selection.
	**/
	public inline function readColor(position:Int):Color {
		position *= 4;
		final pixels = readPixels();
		var value = pixels[position] << 24 | pixels[position + 1] << 16 | pixels[position + 2] << 8 | pixels[position + 3];
		#if (python || php || lua)
		var signedValue:haxe.Int32 = value;
		signedValue = signedValue + 0;
		value = signedValue;
		#end
		return new Color(value);
	}

	/**
		Replaces the packed color at a linear pixel index, making the CPU copy authoritative. Returns the supplied color.
	**/
	public inline function writeColor(position:Int, color:Color):Color {
		position *= 4;
		final pixels = writePixels();
		pixels[position] = color.alpha;
		pixels[position + 1] = color.red;
		pixels[position + 2] = color.green;
		pixels[position + 3] = color.blue;
		return color;
	}

	/**
		Registers a graphics resource for future use. Returns false when bytes have escaped to the caller or another resource is already bound.
	**/
	public function bindDeviceStorage(deviceStorage:DeviceImageStorage):Bool {
		if (this.exposed || this.deviceStorage != null) return false;
		this.deviceStorage = deviceStorage;
		return true;
	}

	/**
		Synchronizes the CPU pixels, then disposes the attached graphics resource and clears its validity flag.
	**/
	public function releaseDeviceStorage():Void {
		if (this.deviceStorage != null) {
			readPixels();
			this.deviceStorage.dispose();
			this.deviceStorage = null;
			this.deviceValid = false;
		}
	}

	/** Uploads the CPU pixels before the first device use or after a CPU write. **/
	public function prepareDeviceStorage():Bool {
		final deviceStorage = this.deviceStorage;
		if (deviceStorage == null || !deviceStorage.isAvailable()) return false;
		if (!this.deviceValid) this.deviceValid = deviceStorage.upload(this.packed, 0);
		return this.deviceValid;
	}

	/**
		Records that a graphics operation changed the pixels. The next CPU read must retrieve the updated bytes.
	**/
	public function markDeviceWritten():Void {
		cpuValid = false;
		deviceValid = true;
	}

	/**
		Attempts to apply a graphics transform to the entire device raster. Returns whether a device operation succeeded.
	**/
	public function transform(operation:ImageOperation, value:Int):Bool {
		if (prepareDeviceStorage() && this.deviceStorage.transform(operation, value)) {
			this.cpuValid = false;
			return true;
		}
		return false;
	}

	/** Reads back device pixels only when a device transform made the CPU copy stale. **/
	public function readPixels():ByteArray {
		if (!this.cpuValid) {
			this.deviceStorage.download(this.packed, 0);
			this.cpuValid = true;
		}
		return this.packed;
	}

	/**
		Returns the latest CPU bytes for an internal write and invalidates the corresponding device copy.
	**/
	public function writePixels():ByteArray {
		final pixels = readPixels();
		this.deviceValid = false;
		return pixels;
	}

	/**
		Returns the actual mutable CPU array, preserving any device edits first. Future device binding is disabled because external writes cannot be tracked.
	**/
	public function bytes():ByteArray {
		releaseDeviceStorage();
		this.exposed = true;
		return this.packed;
	}

	/**
		Copies the current pixel bytes and dimensions into independent CPU storage.
	**/
	public function copy():CpuImage {
		final pixels = readPixels();
		final copy = new ByteArray(pixels.length);
		copy.blit(0, pixels, 0, pixels.length);
		return new CpuImage(copy, width, height);
	}

	/**
		Copies the supplied bytes into the beginning of the current raster and invalidates any device copy.
	**/
	public inline function replacePixels(bytes:ByteArray):Void writePixels().blit(0, bytes, 0, bytes.length);

	/**
		Tests whether a nonnegative pixel count fits the signed byte-length limit at four bytes per pixel.
	**/
	public static inline function canStorePixels(count:Float):Bool return count >= 0 && count * 4 <= 0x7fffffff;

	/** Keeps exposed mutable byte references valid when a batch replaces graphics storage. **/
	public function adopt(source:CpuImage):CpuImage {
		if (!exposed) return source;
		copyFrom(source);
		return this;
	}

	/**
		Overwrites this raster with current bytes from another compatible raster.
	**/
	public function copyFrom(source:CpuImage):Void {
		final bytes = source.readPixels();
		writePixels().blit(0, bytes, 0, bytes.length);
	}

	/**
		Allocates a raster from rectangular rows of colors and stores each row in order.
	**/
	public static function fromColors(rows:Array<Array<Color>>):CpuImage {
		final width = rows.length == 0 ? 0 : rows[0].length;
		final image = allocate(width, rows.length, 0);
		var index = 0;
		for (row in rows)
			for (color in row) image.writeColor(index++, color);
		return image;
	}

	/**
		Copies raw ARGB bytes into a raster of the given width. If height is omitted, rounds the row count up to accommodate a partial final row.
	**/
	public static function fromPixels(bytes:ByteArray, width:Int, ?height:Int):CpuImage {
		final rows = height == null ? (width == 0 ? 0 : Math.ceil(bytes.length / (4.0 * width))) : height;
		final image = allocate(width, rows, 0);
		image.replacePixels(bytes);
		return image;
	}

	/**
		Allocates four bytes per pixel and initializes the raster to the supplied color. Invalid dimensions raise VisionError.
	**/
	public static function allocate(width:Int, height:Int, color:Color):CpuImage {
		if (width < 0 || height < 0 || !canStorePixels(width * 1.0 * height))
			throw new VisionError("Invalid image dimensions", "Image");
		final bytes = new ByteArray(width * height * 4);
		if (color != 0) {
			var offset = 0;
			while (offset < bytes.length) {
				bytes[offset] = color.alpha;
				bytes[offset + 1] = color.red;
				bytes[offset + 2] = color.green;
				bytes[offset + 3] = color.blue;
				offset += 4;
			}
		}
		return new CpuImage(bytes, width, height);
	}

	/**
		Runs an in-place CPU color transform over the destination pixels selected by the current image view. Thresholding compares the maximum RGB channel to value.
	**/
	public static function apply(image:Image, operation:ImageOperation, value:Int):Void {
		image.forEachPixelInView((x, y, pixel) -> image.setUnsafePixel(x, y, transformColor(pixel, operation, value)));
	}

	/** Evaluates one color operation. Used for portable execution and synchronous WebGPU read replay. **/
	public static inline function transformColor(pixel:Color, operation:ImageOperation, value:Int):Color {
		return switch operation {
			case Invert: Color.fromRGBA(255 - pixel.red, 255 - pixel.green, 255 - pixel.blue);
			case SimpleGrayscale:
				final gray = Std.int((pixel.red + pixel.green + pixel.blue) / 3);
				Color.fromRGBA(gray, gray, gray);
			case Grayscale:
				final gray = Std.int(0.2126 * pixel.red + 0.7152 * pixel.green + 0.0722 * pixel.blue);
				Color.fromRGBA(gray, gray, gray);
			case BlackAndWhite:
				MathTools.max(pixel.red, pixel.green, pixel.blue) > value ? Color.WHITE : Color.BLACK;
		};
	}
}
