package vision.native.windows;

#if (windows && cpp && !cppia)
import cpp.Star;
import cpp.UInt8;

/**
	hxcpp bindings for Direct3D 11 image resources, compute passes, and swapchain presentation.
**/
@:include("D3D11Device.hpp")
@:native("vision_d3d11")
extern class D3D11Device {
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
		Creates a swapchain target associated with an existing system window.
	**/
	static function openWindow(window:Star<vision.native.windows.Win32.WinWindow>, width:Int, height:Int):Star<D3D11Window>;
	/**
		Resizes the swapchain buffers for the requested raster dimensions.
	**/
	static function resizeWindow(window:Star<D3D11Window>, width:Int, height:Int):Bool;
	/**
		Releases the presentation target and its swapchain resources.
	**/
	static function closeWindow(window:Star<D3D11Window>):Void;
	/**
		Presents the supplied device frame on the window swapchain.
	**/
	static function present(window:Star<D3D11Window>, frame:Star<D3D11Texture>):Bool;
	/**
		Composites the source into an existing target at the specified pixel offset. The invert flag requests inversion while drawing.
	**/
	static function draw(target:Star<D3D11Texture>, source:Star<D3D11Texture>, x:Int, y:Int, invert:Bool):Bool;
	/**
		Releases the referenced native image resource.
	**/
	static function release(texture:Star<D3D11Texture>):Void;
	/**
		Creates a native raster of the supplied dimensions and copies the packed ARGB bytes into it.
	**/
	static function upload(width:Int, height:Int, bytes:cpp.RawConstPointer<UInt8>):Star<D3D11Texture>;
	/**
		Copies the device image into the supplied CPU buffer and reports success.
	**/
	static function download(texture:Star<D3D11Texture>, bytes:cpp.RawPointer<UInt8>):Bool;
	/**
		Dispatches the requested kernel or pixel operation. Optional bounds and mask restrict destination writes. The return value is the resulting resource, or null on failure.
	**/
	static function filter(texture:Star<D3D11Texture>, width:Int, height:Int, mode:Int, value:Int, stepX:Float, stepY:Float,
		kernelWidth:Int, kernelHeight:Int, x:Int, y:Int, w:Int, h:Int, weights:cpp.RawConstPointer<UInt8>, region:cpp.RawConstPointer<UInt8>, mask:Star<D3D11Texture>):Star<D3D11Texture>;
}

/**
	Opaque Direct3D 11 texture resource owned by the native backend.
**/
@:include("D3D11Device.hpp")
@:native("vision_d3d11::Texture")
extern class D3D11Texture {}
/**
	Opaque swapchain target associated with a Win32 window.
**/
@:include("D3D11Device.hpp")
@:native("vision_d3d11::WindowTarget")
extern class D3D11Window {}
#end
