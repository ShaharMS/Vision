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
import vision.native.browser.WebGpuImageBackend;
#elseif ((cpp && !cppia && (windows || mac || vision_vulkan)) || (windows && hl && vision_hashlink_screen))
import vision.native.desktop.DesktopImageStorage;
#end

/** Image dimensions and selection state over independently owned pixel storage. **/
abstract ImageBackend(ImageState) {
	/**
		Wraps pixel storage with a separate, initially empty slot for the live selection.
	**/
	public inline function new(pixels:CpuImage) this = new ImageState(pixels);

	public var width(get, never):Int;
	public var height(get, never):Int;
	public var isGpuBacked(get, never):Bool;
	public var deviceStorage(get, never):Null<DeviceImageStorage>;
	inline function get_width():Int return this.pixels.width;
	inline function get_height():Int return this.pixels.height;
	inline function get_isGpuBacked():Bool return this.pixels.isGpuBacked;
	inline function get_deviceStorage():Null<DeviceImageStorage> return this.pixels.deviceStorage;

	/**
		Attempts to associate the pixel storage with a graphics resource.
	**/
	public inline function bindDeviceStorage(storage:DeviceImageStorage):Bool return this.pixels.bindDeviceStorage(storage);
	/**
		Makes the current pixels available to the graphics resource before use.
	**/
	public inline function prepareDeviceStorage():Bool return this.pixels.prepareDeviceStorage();
	/**
		Marks the CPU bytes stale after writing the graphics resource.
	**/
	public inline function markDeviceWritten():Void this.pixels.markDeviceWritten();
	/**
		Synchronizes CPU bytes and releases the graphics resource.
	**/
	public inline function releaseDeviceStorage():Void this.pixels.releaseDeviceStorage();
	/**
		Attempts a device transform directly on the full pixel raster. Use apply for selection-aware dispatch.
	**/
	public inline function transform(operation:ImageOperation, value:Int):Bool return this.pixels.transform(operation, value);
	/**
		Returns synchronized packed pixels for internal reading.
	**/
	public inline function readPixels():ByteArray return this.pixels.readPixels();
	/**
		Exposes the mutable CPU pixel bytes and gives up graphics storage.
	**/
	public inline function bytes():ByteArray return this.pixels.bytes();
	/**
		Reads the pixel at a row-major index regardless of the active selection.
	**/
	public inline function readColor(index:Int):Color return this.pixels.readColor(index);
	/**
		Writes a pixel only if its index falls in the active selection. Outside the selection, returns the existing color.
	**/
	public inline function writeColor(index:Int, color:Color):Color {
		if (this.view != null && !this.view.compile(width, height).contains(index % width, Std.int(index / width)))
			return this.pixels.readColor(index);
		return this.pixels.writeColor(index, color);
	}
	/**
		Returns a separate copy of the current ARGB bytes.
	**/
	public inline function exportPixels():ByteArray return this.pixels.exportPixels();
	/**
		Returns all raster colors in row-major order.
	**/
	public inline function colors():Array<Color> return this.pixels.colors();
	/**
		Copies replacement bytes directly into pixel storage.
	**/
	public inline function replacePixels(bytes:ByteArray):Void this.pixels.replacePixels(bytes);
	/**
		Reports whether an explicit view is installed, including an empty view.
	**/
	public inline function hasView():Bool return this.view != null;
	/**
		Returns the active shared selection, or null when the whole image is selected.
	**/
	public inline function getView():Null<ImageView> return this.view;
	/**
		Retains the supplied selection by reference. Null permits writes throughout the raster.
	**/
	public inline function setView(view:Null<ImageView>):Void this.view = view;
	/**
		Clears the active selection reference.
	**/
	public inline function removeView():Void this.view = null;

	/**
		Returns either the image-clipped selection or an unmasked rectangle covering the full raster.
	**/
	public inline function viewRegion():ViewRegion {
		return this.view == null ? new ViewRegion({x: 0, y: 0, width: width, height: height}, null) : this.view.compile(width, height);
	}

	/**
		Creates a new backend and fills its raster with the supplied color.
	**/
	public static inline function allocate(width:Int, height:Int, color:Color = 0):ImageBackend
		return new ImageBackend(CpuImage.allocate(width, height, color));

	/**
		Creates a new backend from rectangular rows of colors.
	**/
	public static inline function fromColors(rows:Array<Array<Color>>):ImageBackend
		return new ImageBackend(CpuImage.fromColors(rows));

	/**
		Creates a new backend by copying row-major ARGB pixels.
	**/
	public static inline function fromPixels(bytes:ByteArray, width:Int, ?height:Int):ImageBackend
		return new ImageBackend(CpuImage.fromPixels(bytes, width, height));

	/**
		Applies a color operation using the current view. Eligible device-backed or large images attempt GPU execution, with CPU execution as a fallback.
	**/
	public static function apply(image:Image, operation:ImageOperation, value:Int = 0):Void {
		final backend = image.backend();
		#if js
		if (operation != ImageOperation.Grayscale && (backend.isGpuBacked || image.width * 1.0 * image.height >= 65536)) {
			if (WebGpuImageBackend.applyView(image, operation, value) || WebGLImageBackend.applyView(image, operation, value)) return;
		}
		#elseif ((cpp && !cppia && (windows || mac || vision_vulkan)) || (windows && hl && vision_hashlink_screen))
		if (backend.isGpuBacked || image.width * 1.0 * image.height >= 65536) {
			if (DesktopImageStorage.execute(image, [Transform(operation, value)], InPlace, image.getView()) != null) return;
		}
		#end
		CpuImage.apply(image, operation, value);
	}

	/**
		Validates options and draws a decoded font outline, or uses the browser text implementation if a browser document is available and no font was supplied.
	**/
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

	/**
		Copies the current pixels and snapshots the selection into an independently editable backend.
	**/
	public function copy():ImageBackend {
		final copy = new ImageBackend(this.pixels.copy());
		copy.setView(this.view == null ? null : this.view.snapshot());
		return copy;
	}

	/**
		Copies a snapshot of the source selection without moving either raster.
	**/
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

	/**
		Returns the storage owner, separate from selection state.
	**/
	inline function pixelStorage():CpuImage return this.pixels;
}

/**
	Holds the raster owner and optional live view referenced by ImageBackend.
**/
@:noCompletion
class ImageState {
	public var pixels:CpuImage;
	public var view:Null<ImageView>;
	/** Starts with the given storage owner and no active selection. **/
	public function new(pixels:CpuImage) this.pixels = pixels;
}

/** Stores and transforms one image's pixels in a graphics context. **/
@:noCompletion
interface DeviceImageStorage {
	/**
		Reports whether the native image resource can be used.
	**/
	function isAvailable():Bool;
	/**
		Writes the packed ARGB bytes at offset into the device image.
	**/
	function upload(pixels:ByteArray, offset:Int):Bool;
	/**
		Reads the current device image into packed ARGB bytes at offset.
	**/
	function download(pixels:ByteArray, offset:Int):Void;
	/** Attempts a pixel operation on the whole device image. **/
	function transform(operation:ImageOperation, value:Int):Bool;
	/**
		Releases the device resource.
	**/
	function dispose():Void;
}

/**
	Color transform identifiers shared by CPU and graphics implementations.
**/
@:noCompletion
enum abstract ImageOperation(Int) to Int {
	var Invert = 1;
	var SimpleGrayscale = 2;
	var BlackAndWhite = 3;
	var Grayscale = 4;
}
