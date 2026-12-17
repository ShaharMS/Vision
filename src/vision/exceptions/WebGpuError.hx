package vision.exceptions;

/**
	Reports an error from a WebGPU operation.
**/
class WebGpuError extends VisionException {
	/**
		Records the reason the WebGPU operation failed.
	**/
	public function new(message:String) {
		super(message, "WebGPU invert");
	}
}
