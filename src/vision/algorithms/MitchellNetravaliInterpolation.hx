package vision.algorithms;

import vision.ds.Image;

/**
	Resizes with the Mitchell–Netravali cubic kernel using B = C = 1/3.
	It blends a four-sample neighborhood along each axis. Its shape balances the
	softening of detail against overshoot near a sharp edge.
**/
class MitchellNetravaliInterpolation {
	static inline var B:Float = 1 / 3;
	static inline var C:Float = 1 / 3;

	/**
		Creates an image at the requested width and height with the radius-two Mitchell–Netravali kernel.
	**/
	public static function interpolate(image:Image, width:Int, height:Int):Image {
		return KernelResampler.resize(image, width, height, 2, mitchellKernel);
	}

	/**
		Returns the weight of a source sample at the supplied signed distance on one axis.
	**/
	static inline function mitchellKernel(x:Float):Float {
		return KernelResampler.cubicKernel(x, B, C);
	}
}
