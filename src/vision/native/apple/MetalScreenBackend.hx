package vision.native.apple;

#if (cpp && !cppia && mac)
import cpp.Star;
import vision.exceptions.ScreenError;
import vision.native.desktop.DesktopImageStorage;
import vision.native.desktop.DesktopScreenBackend;
import vision.native.ScreenBackend.ScreenWindowMode;
import vision.native.apple.MetalDevice.MetalBuffer;

/** Presents Metal buffers through an AppKit window and CAMetalLayer. **/
@:noCompletion
class MetalScreenBackend extends DesktopScreenBackend {
	var window:Star<MetalWindow>;

	/**
		Opens a AppKit window, allocates the initial frame, and presents it. Releases resources if initial presentation fails.
	**/
	public function new(x:Int, y:Int, width:Int, height:Int, visible:Bool) {
		super(width, height);
		window = MetalWindowApi.openWindow(x, y, width, height, visible);
		if (window == null) throw new ScreenError("Could not open a Metal presentation surface");
		try presentFrame() catch (error:Dynamic) {
			dispose();
			throw error;
		}
	}

	/**
		Updates AppKit window bounds, replaces the logical frame while preserving overlap, and presents.
	**/
	override public function setBounds(x:Int, y:Int, width:Int, height:Int):Void {
		final replacement = resizedFrame(width, height);
		MetalWindowApi.setBounds(window, x, y, width, height);
		frame = replacement;
		presentFrame();
	}

	/**
		Submits the frame buffer to the Metal layer for the current AppKit window.
	**/
	override public function present():Bool return MetalWindowApi.present(window, DesktopImageStorage.pixels(frame));

	/**
		Requests the specified platform window mode.
	**/
	override public function setWindowMode(mode:ScreenWindowMode):Bool return MetalWindowApi.setWindowMode(window, mode);
	/**
		Processes AppKit events and reports whether the window is still open.
	**/
	override public function processEvents():Bool return window != null && MetalWindowApi.pollWindow(window);
	/**
		Reports whether the native window handle is still owned by this backend.
	**/
	override public function hasWindow():Bool return window != null;

	/**
		Closes the native window and releases its associated frame resources.
	**/
	override public function dispose():Void {
		if (window != null) MetalWindowApi.closeWindow(window);
		window = null;
		super.dispose();
	}
}

/**
	Haxe bindings for creating, updating and presenting a AppKit window.
**/
@:include("MetalWindow.hpp")
@:native("vision_metal")
extern class MetalWindowApi {
	/**
		Creates a native platform window and graphics presentation resources.
	**/
	static function openWindow(x:Int, y:Int, width:Int, height:Int, visible:Bool):Star<MetalWindow>;
	/**
		Releases the window and its graphics resources.
	**/
	static function closeWindow(window:Star<MetalWindow>):Void;
	/**
		Updates the native position and drawable size.
	**/
	static function setBounds(window:Star<MetalWindow>, x:Int, y:Int, width:Int, height:Int):Void;
	/**
		Processes the platform event queue and reports whether the window is still open.
	**/
	static function pollWindow(window:Star<MetalWindow>):Bool;
	/**
		Requests a presentation state transition for the given window.
	**/
	static function setWindowMode(window:Star<MetalWindow>, mode:Int):Bool;
	/**
		Requests the same closure path as a platform close event.
	**/
	static function requestClose(window:Star<MetalWindow>):Void;
	/**
		Presents a native device buffer on the window.
	**/
	static function present(window:Star<MetalWindow>, frame:Star<MetalBuffer>):Bool;
}

/**
	Opaque handle for the native AppKit window.
**/
@:include("MetalWindow.hpp")
@:native("vision_metal::Window")
extern class MetalWindow {}
#end
