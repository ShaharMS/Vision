package vision.exceptions;

import haxe.Exception;

/**
	Base type for errors raised by Vision.
**/
class VisionError extends Exception {
	/**
		Prefixes the exception message with the supplied error category.
	**/
	public function new(message:String, type:String) {
		super('$type: $message');
	}
}
