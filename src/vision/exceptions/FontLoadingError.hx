package vision.exceptions;

/**
	Reports a failure to decode or load a font.
**/
class FontLoadingError extends VisionException {
	/**
		Identifies the font family and the reason loading failed.
	**/
	public function new(family:String, reason:String) {
		super('Could not load font "$family": $reason', "Font Loading Error");
	}
}
