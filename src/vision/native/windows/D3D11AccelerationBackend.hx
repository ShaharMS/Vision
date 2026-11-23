package vision.native.windows;

#if (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
import vision.ds.Image;
import vision.ds.specifics.ImageCommitMode;
import vision.native.desktop.DesktopImageStorage;
import vision.native.portable.CpuAccelerationBackend;

/**
	Runs clear, in-bounds rectangle fills, channel transforms, nearest/bilinear
	canvas resize, and convolution with up to 81 weights on Direct3D 11.
	Views restrict dispatch to their bounds. Complex views upload a cached mask.
	Convolution samples the surrounding image while preserving unselected pixels.
	Pointwise operations reuse batch-owned storage after one device copy. Filtering
	requires a separate output and copies untouched pixels on the device.

	CPU FALLBACK. Pixel writes, lines, outlines, ellipses, crop, blit, other resize
	modes and larger filters send the entire batch to the CPU. Exposed mutable pixel
	bytes or an unavailable device also require CPU execution. Procedural views are
	rasterized in Haxe before their masks are uploaded. Shader floating-point rounding
	can differ at quantization boundaries. Commit blocks and keeps its result on the GPU.
**/
class D3D11AccelerationBackend extends CpuAccelerationBackend {
	/**
		Attempts the shared D3D11 desktop batch path. The portable implementation handles queues that cannot complete on the device.
	**/
	override function execute(mode:ImageCommitMode):Image {
		final result = DesktopImageStorage.execute(source, commands, mode, initialView);
		return result == null ? super.execute(mode) : result;
	}
}
#end
