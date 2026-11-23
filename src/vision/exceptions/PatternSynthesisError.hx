package vision.exceptions;

/**
	Reports invalid pattern synthesis parameters or an unsatisfied output grid.
**/
class PatternSynthesisError extends VisionException {
	/**
		Records the reason pattern synthesis failed.
	**/
	public function new(message:String) {
		super(message, "Pattern Synthesis Error");
	}
}
