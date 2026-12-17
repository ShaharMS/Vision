package vision.native.windows;

#if (hl && windows && vision_hashlink_screen)
/**
	Opaque HashLink wrapper for a Direct3D image resource.
**/
typedef HashLinkTexture = hl.Abstract<"vision_d3d11_image">;
/**
	Opaque HashLink wrapper for a Windows presentation target.
**/
typedef HashLinkWindow = hl.Abstract<"vision_screen_window">;

/**
	HashLink calls to the Windows window and Direct3D implementation in the vision_screen native library.
**/
@:noCompletion
@:hlNative("vision_screen")
extern class HashLinkWindows {
	/**
		Opens the native window and its graphics target.
	**/
	static function open(x:Int, y:Int, width:Int, height:Int, visible:Bool):HashLinkWindow;
	/**
		Changes the normal window bounds and its drawable dimensions.
	**/
	static function setBounds(window:HashLinkWindow, x:Int, y:Int, width:Int, height:Int):Bool;
	/**
		Changes visibility or fullscreen state, using the supplied normal geometry when restoring.
	**/
	static function setWindowMode(window:HashLinkWindow, mode:Int, wasFullscreen:Bool, x:Int, y:Int, width:Int, height:Int):Bool;
	/**
		Processes pending events and returns the native open and repaint status bits.
	**/
	static function poll(window:HashLinkWindow):Int;
	/**
		Presents the supplied device frame on the window swapchain.
	**/
	static function present(window:HashLinkWindow, texture:HashLinkTexture):Bool;
	/**
		Reports whether native graphics resources can be created.
	**/
	static function available():Bool;
	/**
		Waits for the submitted device work to complete and reports success.
	**/
	static function synchronize():Bool;
	/**
		Returns the number of device-to-CPU image readbacks recorded by the native backend.
	**/
	static function readbackCount():Int;
	/**
		Releases the referenced native image resource.
	**/
	static function release(texture:HashLinkTexture):Void;
	/**
		Creates a native raster of the supplied dimensions and copies the packed ARGB bytes into it.
	**/
	static function upload(width:Int, height:Int, bytes:hl.Bytes, offset:Int):HashLinkTexture;
	/**
		Copies the device image into the supplied CPU buffer and reports success.
	**/
	static function download(texture:HashLinkTexture, bytes:hl.Bytes, offset:Int):Bool;
	/**
		Composites the source into an existing target at the specified pixel offset. The invert flag requests inversion while drawing.
	**/
	static function draw(target:HashLinkTexture, source:HashLinkTexture, x:Int, y:Int, invert:Bool):Bool;
	/**
		Dispatches the requested kernel or pixel operation. Optional bounds and mask restrict destination writes. The return value is the resulting resource, or null on failure.
	**/
	static function filter(texture:HashLinkTexture, width:Int, height:Int, mode:Int, value:Int, stepX:Float, stepY:Float,
		kernelWidth:Int, kernelHeight:Int, x:Int, y:Int, w:Int, h:Int, weights:hl.Bytes, region:hl.Bytes, mask:HashLinkTexture):HashLinkTexture;
	/**
		Closes the presentation target and native window.
	**/
	static function close(window:HashLinkWindow):Void;
}
#end
