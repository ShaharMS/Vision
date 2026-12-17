package vision.exceptions;

/**
	Reports requested seam-carving dimensions outside the positive range of the source raster.
**/
class InvalidCarveSize extends VisionException {
	/**
		Creates the error for an invalid seam-carving size.
	**/
	public function new() {
		super("Carve dimensions must be positive and no larger than the source.", "Invalid Carve Size");
	}
}
