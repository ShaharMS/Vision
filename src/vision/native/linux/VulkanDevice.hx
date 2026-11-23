package vision.native.linux;

#if (cpp && !cppia && vision_vulkan)
import cpp.Star;
import cpp.UInt8;

/**
	Bindings to the native device for pixel storage, compute passes and compositing.
**/
@:include("VulkanDevice.hpp")
@:native("vision_vulkan")
extern class VulkanDevice {
	/**
		Composites the source into an existing target at the specified pixel offset. The invert flag requests inversion while drawing.
	**/
	static function composite(target:Star<VulkanBuffer>, source:Star<VulkanBuffer>, x:Int, y:Int, invert:Bool):Bool;
	/**
		Reports whether native graphics resources can be created.
	**/
	static function available():Bool;
	/**
		Returns the selected adapter’s native name.
	**/
	static function adapterName():cpp.ConstCharStar;
	/**
		Reports the backend’s hardware detection result for the selected adapter.
	**/
	static function hardware():Bool;
	/**
		Returns the number of device-to-CPU image readbacks recorded by the native backend.
	**/
	static function readbackCount():Int;
	/**
		Releases the referenced native image resource.
	**/
	static function release(texture:Star<VulkanBuffer>):Void;
	/**
		Creates a native raster of the supplied dimensions and copies the packed ARGB bytes into it.
	**/
	static function upload(width:Int, height:Int, bytes:cpp.RawConstPointer<UInt8>):Star<VulkanBuffer>;
	/**
		Copies the device image into the supplied CPU buffer and reports success.
	**/
	static function download(texture:Star<VulkanBuffer>, bytes:cpp.RawPointer<UInt8>):Bool;
	/**
		Dispatches the requested kernel or pixel operation. Optional bounds and mask restrict destination writes. The return value is the resulting resource, or null on failure.
	**/
	static function filter(texture:Star<VulkanBuffer>, width:Int, height:Int, mode:Int, value:Int, stepX:Float, stepY:Float,
		kernelWidth:Int, kernelHeight:Int, x:Int, y:Int, w:Int, h:Int, weights:cpp.RawConstPointer<UInt8>, region:cpp.RawConstPointer<UInt8>, mask:Star<VulkanBuffer>):Star<VulkanBuffer>;
}

/**
	Opaque native buffer containing a packed image raster.
**/
@:include("VulkanDevice.hpp")
@:native("vision_vulkan::Buffer")
extern class VulkanBuffer {}
#end
