package vision.exceptions;

import vision.ds.Image;

/**
	Reports that a Hough edge map has different dimensions from the source raster.
**/
class HoughEdgeImageSizeMismatch extends VisionException {
	/**
		Records the dimensions of the source and the supplied edge map.
	**/
	public function new(source:Image, edgeImage:Image) {
		super(buildMessage(source, edgeImage), 'Hough Feature Extraction Error');
	}

	/**
		Formats the dimensions of the two differently sized rasters.
	**/
	static function buildMessage(source:Image, edgeImage:Image):String {
		return 'Custom edgeImage must match the source image dimensions. Expected ${source.width}x${source.height} but got ${edgeImage.width}x${edgeImage.height}.';
	}
}
