package vision.algorithms;

import vision.ds.Image;

/**
	Resizes an image using a cubic kernel with B = 0 and C = 0.5.
	The kernel spans two pixels on either side of each sample position and combines
	neighboring values smoothly along each axis. The negative outer weights can
	preserve sharp transitions and can also create halos near high contrast edges.
**/
class CatmullRomInterpolation {
	static inline var B:Float = 0;
	static inline var C:Float = 0.5;

	/**
		Creates an image at the requested width and height with the radius-two Catmull–Rom kernel.
	**/
	public static function interpolate(image:Image, width:Int, height:Int):Image {
		return KernelResampler.resize(image, width, height, 2, catmullRomKernel);
	}

	/**
		Returns the reconstruction weight for a signed one-axis distance in source pixels.
	**/
	static inline function catmullRomKernel(x:Float):Float {
		return KernelResampler.cubicKernel(x, B, C);
	}
}
