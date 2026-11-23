package vision.exceptions;

/**
	Reports an error from the WebGL renderer.
**/
class WebGlError extends VisionException {
	/**
		Records the WebGL error category and detail.
	**/
	public function new(message:String, type:String) {
		super(message, type);
	}
}
