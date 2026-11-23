package vision.ds.specifics;

/**
	Selects the edge operator used when estimating changes in image intensity.
**/
enum abstract EdgeFilterType(Int) {
	var SOBEL;
	var PERWITT;
	var ROBERT;
}