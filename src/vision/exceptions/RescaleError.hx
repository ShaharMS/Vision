package vision.exceptions;

/**
	Reports a failure to create the enlarged pixel-art raster.
**/
class RescaleError extends VisionException {
	/**
		Records the reason the raster could not be enlarged.
	**/
	public function new(message:String) {
		super(message, "Scale2x Error");
	}
}
