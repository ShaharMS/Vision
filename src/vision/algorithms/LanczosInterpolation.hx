package vision.algorithms;

import vision.ds.Image;

/**
	Resizes an image using the radius-three Lanczos kernel. The ideal sinc
	reconstruction extends infinitely, so a second, wider sinc tapers its weights
	over a finite neighborhood. This retains fine detail, with possible ringing
	around sharp transitions from the negative lobes.
**/
class LanczosInterpolation {
	public static inline var RADIUS:Int = 3;

	/**
		Creates an image of the requested dimensions by applying the Lanczos weights independently along both sampling axes.
	**/
	public static function interpolate(image:Image, width:Int, height:Int):Image {
		return KernelResampler.resize(image, width, height, RADIUS, lanczosKernel);
	}

	/**
		Evaluates sin(πx)/(πx), using the limiting value one at or very near zero.
	**/
	static inline function sinc(x:Float):Float {
		if (Math.abs(x) < 1e-7) return 1;
		return Math.sin(Math.PI * x) / (Math.PI * x);
	}

	/**
		Evaluates the windowed sinc weight at a source-pixel distance. Samples at or beyond the radius contribute zero.
	**/
	static inline function lanczosKernel(x:Float):Float {
		final t = Math.abs(x);
		if (t >= RADIUS) return 0;
		if (t < 1e-7) return 1;
		return sinc(t) * sinc(t / RADIUS);
	}
}
