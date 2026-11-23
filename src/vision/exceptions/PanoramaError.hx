package vision.exceptions;

/**
	Reports an invalid panorama input or a failure to align or blend the images.
**/
class PanoramaError extends VisionException {
	/**
		Records the reason panorama construction failed.
	**/
	public function new(message:String) {
		super(message, "Panorama Error");
	}
}
