package vision.exceptions;

/**
	Reports invalid text drawing options or a failure to draw or allocate text.
**/
class TextDrawingError extends VisionException {
	/**
		Records the reason the text operation failed.
	**/
	public function new(message:String) {
		super(message, "Text Drawing Error");
	}
}
