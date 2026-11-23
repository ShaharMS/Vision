package vision.exceptions;

/**
	Base exception for Vision operation failures.
**/
class VisionException extends VisionError {
	/**
		Passes the category and detail through to VisionError.
	**/
	public function new(message:String, type:String) {
		super(message, type);
	}
}
