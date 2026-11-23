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

	public function new(packed:ByteArray, width:Int, height:Int, exposed:Bool = false) {
		this.packed = packed;
		this.width = width;
		this.height = height;
		this.exposed = exposed;
	}

	public function exportPixels():ByteArray {
		final pixels = readPixels();
		return pixels.sub(0, pixels.length);
	}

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

	public inline function writeColor(position:Int, color:Color):Color {
		position *= 4;
		final pixels = writePixels();
		pixels[position] = color.alpha;
		pixels[position + 1] = color.red;
		pixels[position + 2] = color.green;
		pixels[position + 3] = color.blue;
		return color;
	}

	public function bindDeviceStorage(deviceStorage:DeviceImageStorage):Bool {
		if (this.exposed || this.deviceStorage != null) return false;
		this.deviceStorage = deviceStorage;
		return true;
	}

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

	public function markDeviceWritten():Void {
		cpuValid = false;
		deviceValid = true;
	}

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

	public function writePixels():ByteArray {
		final pixels = readPixels();
		this.deviceValid = false;
		return pixels;
	}

	public function bytes():ByteArray {
		releaseDeviceStorage();
		this.exposed = true;
		return this.packed;
	}

	public function copy():CpuImage {
		final pixels = readPixels();
		final copy = new ByteArray(pixels.length);
		copy.blit(0, pixels, 0, pixels.length);
		return new CpuImage(copy, width, height);
	}

	public inline function replacePixels(bytes:ByteArray):Void writePixels().blit(0, bytes, 0, bytes.length);

	public static inline function canStorePixels(count:Float):Bool return count >= 0 && count * 4 <= 0x7fffffff;

	/** Keeps exposed mutable byte references valid when a batch replaces graphics storage. **/
	public function adopt(source:CpuImage):CpuImage {
		if (!exposed) return source;
		copyFrom(source);
		return this;
	}

	public function copyFrom(source:CpuImage):Void {
		final bytes = source.readPixels();
		writePixels().blit(0, bytes, 0, bytes.length);
	}

	public static function fromColors(rows:Array<Array<Color>>):CpuImage {
		final width = rows.length == 0 ? 0 : rows[0].length;
		final image = allocate(width, rows.length, 0);
		var index = 0;
		for (row in rows)
			for (color in row) image.writeColor(index++, color);
		return image;
	}

	public static function fromPixels(bytes:ByteArray, width:Int, ?height:Int):CpuImage {
		final rows = height == null ? (width == 0 ? 0 : Math.ceil(bytes.length / (4.0 * width))) : height;
		final image = allocate(width, rows, 0);
		image.replacePixels(bytes);
		return image;
	}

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

	public static function apply(image:Image, operation:ImageOperation, value:Int):Void {
		image.forEachPixelInView((x, y, pixel) -> {
			final color:Color = switch operation {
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
			image.setUnsafePixel(x, y, color);
		});
	}
}
