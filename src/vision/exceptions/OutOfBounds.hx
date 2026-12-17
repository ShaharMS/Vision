package vision.exceptions;

import vision.ds.Point2D;
import vision.ds.Image;
/**
	Reports pixel coordinates outside an image raster.
**/
class OutOfBounds extends VisionException {
	/**
		Records the requested position and the dimensions of the image.
	**/
	public function new(image:Image, position:Point2D) {
		super(buildMessage(image, position), "Pixel Coordinates Out Of Bounds");
	}

	/**
		Formats the attempted pixel coordinate with the image dimensions.
	**/
	static function buildMessage(image:Image, position:Point2D):String {
		return 'pixel ' + position + ' is outside the bounds of the image (size: ' + image.width + 'x' + image.height + ')';
	}
}
