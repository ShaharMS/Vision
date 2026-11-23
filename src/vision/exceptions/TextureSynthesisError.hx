package vision.exceptions;

/**
	Reports invalid inputs or output constraints during texture synthesis.
**/
class TextureSynthesisError extends VisionException {
	/**
		Records the reason texture synthesis failed.
	**/
	public function new(message:String) {
		super(message, "Texture Synthesis Error");
	}
}
