package vision.exceptions;

/**
	Reports a failure to render through a browser canvas.
**/
class CanvasRenderingError extends VisionException {
	/**
		Records the reason the canvas operation failed.
	**/
	public function new(message:String) {
		super(message, "CanvasRenderer");
	}
}
