package vision.exceptions;

/**
	Reports an invalid screen state, size, or presentation operation.
**/
class ScreenError extends VisionException {
	/**
		Records the reason the screen operation failed.
	**/
	public function new(message:String) {
		super(message, "Screen");
	}
}
