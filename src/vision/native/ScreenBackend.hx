package vision.native;

import vision.ds.Color;
import vision.ds.Image;
import vision.ds.specifics.ScreenOptions;
import vision.exceptions.ScreenError;
import vision.native.portable.CpuImage;
import vision.native.portable.CpuScreenBackend;
#if js
import vision.native.browser.BrowserScreenBackend;
#elseif (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
import vision.native.windows.WindowsScreenBackend;
#elseif (cpp && !cppia && mac)
import vision.native.apple.MetalScreenBackend;
#elseif (cpp && !cppia && vision_vulkan)
import vision.native.linux.VulkanScreenBackend;
#end

/**
	Selects a presentation backend by platform. Platform packages own their
	bindings. The desktop package shares GPU image storage and window drawing
	code across Linux, macOS, and Windows.
**/
@:forward(setBounds, clear, draw, drawInverted, capture, setWindowMode, processEvents, dispose, hasWindow)
abstract ScreenBackend(ScreenDriver) {
	/**
		Chooses the platform driver at construction. Offscreen mode always uses the CPU driver, as do targets without a supported presentation surface.
	**/
	public function new(x:Int, y:Int, width:Int, height:Int, options:ScreenOptions) {
		if (options.offscreen) {
			this = new CpuScreenBackend(width, height);
			return;
		}
		#if js
		if (BrowserScreenBackend.isAvailable()) {
			this = new BrowserScreenBackend(x, y, width, height, options);
			return;
		}
		#elseif (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
		this = new WindowsScreenBackend(width, height, options.visible, x, y);
		return;
		#elseif (cpp && !cppia && mac)
		this = new MetalScreenBackend(x, y, width, height, options.visible);
		return;
		#elseif (cpp && !cppia && vision_vulkan)
		this = new VulkanScreenBackend(x, y, width, height, options.visible);
		return;
		#end
		this = new CpuScreenBackend(width, height);
	}
	/** Validates the drawable size before a backend allocates its frame. **/
	public static function validateSize(width:Int, height:Int):Void {
		if (width <= 0 || height <= 0 || !CpuImage.canStorePixels(width * 1.0 * height))
			throw new ScreenError("Invalid screen dimensions");
	}

}

/** Operations shared by windowed and in-memory screen implementations. **/
@:noCompletion
interface ScreenDriver {
	/**
		Updates the drawable geometry and retains the overlapping frame pixels.
	**/
	function setBounds(x:Int, y:Int, width:Int, height:Int):Void;
	/**
		Replaces the whole frame with the supplied color.
	**/
	function clear(color:Color):Void;
	/**
		Composites an image at the supplied frame coordinate.
	**/
	function draw(image:Image, x:Int, y:Int):Void;
	/**
		Composites a color-inverted image without mutating the source.
	**/
	function drawInverted(image:Image, x:Int, y:Int):Void;
	/**
		Returns a separate image containing the current frame.
	**/
	function capture():Image;
	/**
		Requests a presentation mode and reports whether the driver supports it.
	**/
	function setWindowMode(mode:ScreenWindowMode):Bool;
	/**
		Processes platform events and returns false when the presentation surface has closed.
	**/
	function processEvents():Bool;
	/**
		Releases the frame and resources owned by this driver.
	**/
	function dispose():Void;
	/**
		Reports whether the driver owns a presentation surface.
	**/
	function hasWindow():Bool;
}


/** Presentation states shared by native windows and browser canvases. **/
@:noCompletion
enum abstract ScreenWindowMode(Int) to Int {
	var Show = 0;
	var Minimize = 1;
	var Maximize = 2;
	var Fullscreen = 3;
}
