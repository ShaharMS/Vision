package vision.native.linux;

#if (cpp && !cppia && vision_vulkan)
import cpp.Star;
import vision.exceptions.ScreenError;
import vision.native.desktop.DesktopImageStorage;
import vision.native.desktop.DesktopScreenBackend;
import vision.native.ScreenBackend.ScreenWindowMode;
import vision.native.linux.VulkanDevice.VulkanBuffer;

/** Presents Vulkan buffers through Wayland or X11. Wayland compositors place top-level windows. **/
@:noCompletion
class VulkanScreenBackend extends DesktopScreenBackend {
	var window:Star<VulkanWindow>;

	/**
		Opens a Wayland or X11 surface, allocates the initial frame, and presents it. Releases resources if initial presentation fails.
	**/
	public function new(x:Int, y:Int, width:Int, height:Int, visible:Bool) {
		super(width, height);
		window = VulkanWindowApi.openWindow(x, y, width, height, visible);
		if (window == null) throw new ScreenError("Could not open a Vulkan presentation surface");
		try presentFrame() catch (error:Dynamic) {
			dispose();
			throw error;
		}
	}

	/**
		Moves or resizes the surface and replaces the logical frame after the swapchain change succeeds. Wayland compositors choose placement.
	**/
	override public function setBounds(x:Int, y:Int, width:Int, height:Int):Void {
		final replacement = resizedFrame(width, height);
		if (!VulkanWindowApi.setBounds(window, x, y, width, height))
			throw new ScreenError("Could not resize the Vulkan swapchain");
		frame = replacement;
		presentFrame();
	}

	/**
		Submits the device frame to the Vulkan window swapchain.
	**/
	override public function present():Bool return VulkanWindowApi.present(window, DesktopImageStorage.pixels(frame));

	/**
		Requests the specified platform window mode.
	**/
	override public function setWindowMode(mode:ScreenWindowMode):Bool {
		return VulkanWindowApi.setWindowMode(window, mode) && (mode == Minimize || present());
	}
	/**
		Processes native events. Re-presents after an expose or swapchain change when requested.
	**/
	override public function processEvents():Bool {
		if (window == null || !VulkanWindowApi.pollWindow(window)) return false;
		if (VulkanWindowApi.needsRepaint(window)) presentFrame();
		return true;
	}
	/**
		Reports whether the native window handle is still owned by this backend.
	**/
	override public function hasWindow():Bool return window != null;

	/**
		Closes the native window and releases its associated frame resources.
	**/
	override public function dispose():Void {
		if (window != null) VulkanWindowApi.closeWindow(window);
		window = null;
		super.dispose();
	}
}

/**
	Haxe bindings for creating, updating and presenting a Wayland or X11 surface.
**/
@:include("VulkanWindow.hpp")
@:native("vision_vulkan")
extern class VulkanWindowApi {
	/**
		Creates a native platform window and graphics presentation resources.
	**/
	static function openWindow(x:Int, y:Int, width:Int, height:Int, visible:Bool):Star<VulkanWindow>;
	/**
		Releases the window and its graphics resources.
	**/
	static function closeWindow(window:Star<VulkanWindow>):Void;
	/**
		Updates the native position and drawable size.
	**/
	static function setBounds(window:Star<VulkanWindow>, x:Int, y:Int, width:Int, height:Int):Bool;
	/**
		Processes the platform event queue and reports whether the window is still open.
	**/
	static function pollWindow(window:Star<VulkanWindow>):Bool;
	/**
		Reports whether the presentation surface needs another frame.
	**/
	static function needsRepaint(window:Star<VulkanWindow>):Bool;
	/**
		Returns the active Vulkan window system name.
	**/
	static function windowSystem(window:Star<VulkanWindow>):cpp.ConstCharStar;
	/**
		Checks the native swapchain extent against the expected raster dimensions.
	**/
	static function swapchainSizeMatches(window:Star<VulkanWindow>, width:Int, height:Int):Bool;
	/**
		Requests a presentation state transition for the given window.
	**/
	static function setWindowMode(window:Star<VulkanWindow>, mode:Int):Bool;
	/**
		Requests the same closure path as a platform close event.
	**/
	static function requestClose(window:Star<VulkanWindow>):Void;
	/**
		Presents a native device buffer on the window.
	**/
	static function present(window:Star<VulkanWindow>, frame:Star<VulkanBuffer>):Bool;
}

/**
	Opaque handle for the native Wayland or X11 surface.
**/
@:include("VulkanWindow.hpp")
@:native("vision_vulkan::Window")
extern class VulkanWindow {}
#end
