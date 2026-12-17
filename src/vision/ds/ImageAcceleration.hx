package vision.ds;

#if (js && !nodejs)
/** Concrete synchronous batch type returned by Image.accelerate() on this target. **/
typedef ImageAcceleration = vision.native.browser.WebGpuAccelerationBackend;
#elseif (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
/** Concrete synchronous batch type returned by Image.accelerate() on this target. **/
typedef ImageAcceleration = vision.native.windows.D3D11AccelerationBackend;
#elseif (cpp && !cppia && mac)
/** Concrete synchronous batch type returned by Image.accelerate() on this target. **/
typedef ImageAcceleration = vision.native.apple.MetalAccelerationBackend;
#elseif (cpp && !cppia && vision_vulkan)
/** Concrete synchronous batch type returned by Image.accelerate() on this target. **/
typedef ImageAcceleration = vision.native.linux.VulkanAccelerationBackend;
#else
/** Concrete synchronous batch type returned by Image.accelerate() on this target. **/
typedef ImageAcceleration = vision.native.portable.CpuAccelerationBackend;
#end
