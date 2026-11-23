package vision.native;

import vision.ds.ByteArray;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.ds.specifics.ViewRegion;
import vision.ds.specifics.ImageCommitMode;
import vision.ds.specifics.TextOptions;
import vision.algorithms.TextDrawing;
import vision.exceptions.TextDrawingError;
import vision.native.portable.CpuImage;
#if js
import vision.native.browser.BrowserText;
import vision.native.browser.WebGLImageBackend;
#elseif ((cpp && !cppia && (windows || mac || vision_vulkan)) || (windows && hl && vision_hashlink_screen))
import vision.native.desktop.DesktopImageStorage;
#end

/** Image dimensions and selection state over independently owned pixel storage. **/
abstract ImageBackend(ImageState) {
	public inline function new(pixels:CpuImage) this = new ImageState(pixels);

	public var width(get, never):Int;
	public var height(get, never):Int;
	public var isGpuBacked(get, never):Bool;
	public var deviceStorage(get, never):Null<DeviceImageStorage>;
	inline function get_width():Int return this.pixels.width;
	inline function get_height():Int return this.pixels.height;
	inline function get_isGpuBacked():Bool return this.pixels.isGpuBacked;
	inline function get_deviceStorage():Null<DeviceImageStorage> return this.pixels.deviceStorage;

	public inline function bindDeviceStorage(storage:DeviceImageStorage):Bool return this.pixels.bindDeviceStorage(storage);
	public inline function prepareDeviceStorage():Bool return this.pixels.prepareDeviceStorage();
	public inline function markDeviceWritten():Void this.pixels.markDeviceWritten();
	public inline function releaseDeviceStorage():Void this.pixels.releaseDeviceStorage();
	public inline function transform(operation:ImageOperation, value:Int):Bool return this.pixels.transform(operation, value);
	public inline function readPixels():ByteArray return this.pixels.readPixels();
	public inline function bytes():ByteArray return this.pixels.bytes();
	public inline function readColor(index:Int):Color return this.pixels.readColor(index);
	public inline function writeColor(index:Int, color:Color):Color {
		if (this.view != null && !this.view.compile(width, height).contains(index % width, Std.int(index / width)))
			return this.pixels.readColor(index);
		return this.pixels.writeColor(index, color);
	}
	public inline function exportPixels():ByteArray return this.pixels.exportPixels();
	public inline function colors():Array<Color> return this.pixels.colors();
	public inline function replacePixels(bytes:ByteArray):Void this.pixels.replacePixels(bytes);
	public inline function hasView():Bool return this.view != null;
	public inline function getView():Null<ImageView> return this.view;
	public inline function setView(view:Null<ImageView>):Void this.view = view;
	public inline function removeView():Void this.view = null;

	public inline function viewRegion():ViewRegion {
		return this.view == null ? new ViewRegion({x: 0, y: 0, width: width, height: height}, null) : this.view.compile(width, height);
	}

	public static inline function allocate(width:Int, height:Int, color:Color = 0):ImageBackend
		return new ImageBackend(CpuImage.allocate(width, height, color));

	public static inline function fromColors(rows:Array<Array<Color>>):ImageBackend
		return new ImageBackend(CpuImage.fromColors(rows));

	public static inline function fromPixels(bytes:ByteArray, width:Int, ?height:Int):ImageBackend
		return new ImageBackend(CpuImage.fromPixels(bytes, width, height));

	public static function apply(image:Image, operation:ImageOperation, value:Int = 0):Void {
		final backend = image.backend();
		#if js
		if (operation != ImageOperation.Grayscale && (backend.isGpuBacked || image.width * 1.0 * image.height >= 65536)) {
			if (WebGLImageBackend.prepare(image)) {
				if (WebGLImageBackend.applyView(image, operation, value)) return;
			}
		}
		#elseif ((cpp && !cppia && (windows || mac || vision_vulkan)) || (windows && hl && vision_hashlink_screen))
		if (backend.isGpuBacked || image.width * 1.0 * image.height >= 65536) {
			if (DesktopImageStorage.execute(image, [Transform(operation, value)], InPlace, image.getView()) != null) return;
		}
		#end
		CpuImage.apply(image, operation, value);
	}

	public static function drawText(image:Image, x:Int, y:Int, text:String, options:TextOptions):Void {
		TextDrawing.validateOptions(options);
		if (options.font != null) {
			TextDrawing.draw(image, x, y, text, options.font, options);
			return;
		}
		#if js
		if (js.Syntax.code("typeof document !== 'undefined'")) {
			BrowserText.draw(image, x, y, text, options);
			return;
		}
		#end
		throw new TextDrawingError("Provide a Font in TextOptions.font for portable text drawing.");
	}

	public function copy():ImageBackend {
		final copy = new ImageBackend(this.pixels.copy());
		copy.setView(this.view == null ? null : this.view.snapshot());
		return copy;
	}

	public inline function copyViewFrom(source:ImageBackend):Void {
		final view = source.getView();
		this.view = view == null ? null : view.snapshot();
	}

	/** Copies pixels while preserving this image's independent selection. **/
	public inline function copyFrom(source:ImageBackend):Void this.pixels.copyFrom(source.pixelStorage());

	/** Transfers batch-owned pixel storage while retaining this image's live selection. **/
	public function takePixelsFrom(source:ImageBackend):Void {
		if (width != source.width || height != source.height) throw new vision.exceptions.VisionError("Image dimensions differ", "Image");
		this.pixels = this.pixels.adopt(source.pixelStorage());
	}

	inline function pixelStorage():CpuImage return this.pixels;
}

@:noCompletion
class ImageState {
	public var pixels:CpuImage;
	public var view:Null<ImageView>;
	public function new(pixels:CpuImage) this.pixels = pixels;
}

/** Stores and transforms one image's pixels in a graphics context. **/
@:noCompletion
interface DeviceImageStorage {
	function isAvailable():Bool;
	function upload(pixels:ByteArray, offset:Int):Bool;
	function download(pixels:ByteArray, offset:Int):Void;
	function transform(operation:ImageOperation, value:Int):Bool;
	function dispose():Void;
}

@:noCompletion
enum abstract ImageOperation(Int) to Int {
	var Invert = 1;
	var SimpleGrayscale = 2;
	var BlackAndWhite = 3;
	var Grayscale = 4;
}
