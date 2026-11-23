package vision.exceptions;

import haxe.Exception;

/**
	Reports a Gaussian kernel size that is zero, negative, or even.
**/
class InvalidGaussianKernelSize extends VisionException {
	/**
		Records the requested size and why it is invalid.
	**/
	public function new(size:Int) {
		super(buildMessage(size), "Invalid Gaussian Kernel Size");
	}

	/**
		Identifies the first failing size check, or returns an empty message for a positive odd size.
	**/
	static inline function getReason(size:Int) {
		if (size == 0) return "Is the kernel size 0?";
		if (size < 0) return "Is the kernel size a negative value?";
		if (size % 2 == 0) return "Is the kernel size even?";
		return "";
	}

	/**
		Includes the requested size and the matching validation reason.
	**/
	static inline function buildMessage(size:Int):String {
		return 'Creating a gaussian kernel of size $size is not allowed. ${getReason(size)}';
	}
}
