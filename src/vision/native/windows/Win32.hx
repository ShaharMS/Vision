package vision.native.windows;

#if (cpp && windows)
import cpp.ConstCharStar;
import cpp.Star;

/**
	Subset of the Win32 APIs used to create a window, update presentation geometry and dispatch messages.
**/
@:include("windows.h")
@:buildXml('<target id="haxe"><lib name="user32.lib" /></target>')
extern class Win32 {
	/**
		Creates the Win32 window using the supplied styles, placement and owning instance.
	**/
	@:native("CreateWindowExA")
	static function createWindow(exStyle:Int, className:ConstCharStar, title:ConstCharStar, style:Int, x:Int, y:Int, width:Int, height:Int,
		parent:Star<WinWindow>, menu:Star<WinMenu>, instance:Star<WinInstance>, data:Star<cpp.Void>):Star<WinWindow>;

	/**
		Looks up a loaded module. Null selects the executable’s module handle.
	**/
	@:native("GetModuleHandleA")
	static function moduleHandle(name:ConstCharStar):Star<WinInstance>;

	/**
		Expands desired client bounds to include decorations for the requested style.
	**/
	@:native("AdjustWindowRect")
	static function adjustWindowRect(bounds:Star<WinRect>, style:Int, hasMenu:Bool):Int;

	/**
		Updates window placement and size subject to the supplied flags.
	**/
	@:native("SetWindowPos")
	static function setWindowPos(window:Star<WinWindow>, insertAfter:Star<WinWindow>, x:Int, y:Int, width:Int, height:Int, flags:Int):Int;

	/**
		Requests the specified show, hide, minimize or maximize state.
	**/
	@:native("ShowWindow")
	static function showWindow(window:Star<WinWindow>, command:Int):Int;

	/**
		Updates the selected window attribute, such as its style flags.
	**/
	@:native("SetWindowLongW")
	static function setWindowLong(window:Star<WinWindow>, index:Int, value:Int):Int;

	/**
		Finds the display monitor selected for this window and flags.
	**/
	@:native("MonitorFromWindow")
	static function monitorFromWindow(window:Star<WinWindow>, flags:Int):Star<WinMonitor>;

	/**
		Fills the caller’s native monitor structure with display information.
	**/
	@:native("GetMonitorInfoW")
	static function getMonitorInfo(monitor:Star<WinMonitor>, info:Star<WinMonitorInfo>):Int;

	/**
		Destroys the native window.
	**/
	@:native("DestroyWindow")
	static function destroyWindow(window:Star<WinWindow>):Int;

	/**
		Checks whether the handle still identifies an existing window.
	**/
	@:native("IsWindow")
	static function isWindow(window:Star<WinWindow>):Int;

	/**
		Checks or removes a queued message according to the supplied flags.
	**/
	@:native("PeekMessageA")
	static function peekMessage(message:Star<WinMessage>, window:Star<WinWindow>, minimum:Int, maximum:Int, remove:Int):Int;

	/**
		Lets Windows translate a queued key message into a character message.
	**/
	@:native("TranslateMessage")
	static function translateMessage(message:Star<WinMessage>):Int;

	/**
		Dispatches the native message to the target window procedure.
	**/
	@:native("DispatchMessageA")
	static function dispatchMessage(message:Star<WinMessage>):cpp.Int64;

}

/**
	Opaque HWND allocation type.
**/
@:include("windows.h")
@:native("HWND__")
extern class WinWindow {}

/**
	Opaque HMENU allocation type.
**/
@:include("windows.h")
@:native("HMENU__")
extern class WinMenu {}

/**
	Opaque module instance type.
**/
@:include("windows.h")
@:native("HINSTANCE__")
extern class WinInstance {}

/**
	Opaque display monitor type.
**/
@:include("windows.h")
@:native("HMONITOR__")
extern class WinMonitor {}

/**
	Native monitor description with its byte size and desktop bounds.
**/
@:include("windows.h")
@:native("MONITORINFO")
@:structAccess
extern class WinMonitorInfo {
	@:native("MONITORINFO") static function make():WinMonitorInfo;
	var cbSize:Int;
	var rcMonitor:WinRect;
}

/**
	Native rectangle with integer edges.
**/
@:include("windows.h")
@:native("RECT")
@:structAccess
extern class WinRect {
	@:native("RECT") static function make():WinRect;
	var left:Int;
	var top:Int;
	var right:Int;
	var bottom:Int;
}

/**
	Native queued window message used for message dispatch.
**/
@:include("windows.h")
@:native("MSG")
@:structAccess
extern class WinMessage {
	@:native("MSG") static function make():WinMessage;
	var hwnd:Star<WinWindow>;
	var message:Int;
}

#end
