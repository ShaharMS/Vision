package vision.exceptions;

/**
	Reports an unrecognized channel layout during pixel conversion.
**/
class UnknownPixelFormat extends VisionException {
	/**
		Creates the error for an unsupported packed pixel layout.
	**/
	public function new() {
		super("Unknown Pixel Format", "Pixel Conversion");
	}
}
