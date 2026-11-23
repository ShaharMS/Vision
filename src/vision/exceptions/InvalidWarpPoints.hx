package vision.exceptions;

/**
	Reports missing or incorrectly sized point sets for a perspective transformation.
**/
class InvalidWarpPoints extends VisionException {
	/**
		Creates the error for a warp without four source and four destination points.
	**/
	public function new() {
		super("Expected 4 source points and 4 destination points.", "Perspective Warp Error");
	}
}
