package vision.exceptions;

/**
	Reports an invalid matrix shape for the requested operation.
**/
class MatrixShapeError extends VisionException {
	/**
		Records the shape error and its operation-specific label.
	**/
	public function new(message:String, type:String) {
		super(message, type);
	}
}
