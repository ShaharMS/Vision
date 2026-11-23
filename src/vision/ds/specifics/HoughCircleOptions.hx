package vision.ds.specifics;

/**
	Controls edge extraction, circle-center voting and duplicate removal. Radius and distance settings refer to the original image.
**/
@:structInit
class HoughCircleOptions {
	/** Image pixels per accumulator cell. Values below one are treated as one. Larger values reduce accumulator size and center precision. **/
	public var dp:Float = 1;
	/** Minimum separation between retained centers, in image pixels. Stronger candidates are considered first. **/
	public var minimumDistance:Float = 20;
	/** Lower edge threshold. Values greater than one are interpreted on the 0–255 scale. **/
	public var cannyLowThreshold:Float = 50;
	/** Upper edge threshold. Values greater than one are interpreted on the 0–255 scale. **/
	public var cannyHighThreshold:Float = 100;
	/** Minimum center vote count. Also contributes to the required number of supported perimeter samples. **/
	public var centerThreshold:Float = 30;
	/** Smallest tested radius, inclusive, in pixels. A nonpositive value starts at one pixel. **/
	public var minimumRadius:Int = 0;
	/** Largest tested radius, inclusive, in pixels. A nonpositive value uses half of the shorter image dimension, rounded down. **/
	public var maximumRadius:Int = 0;
	/** Median preprocessing radius in pixels. A positive radius uses a window of diameter 2 × radius + 1. Zero disables this blur. **/
	public var blurRadius:Int = 1;

	/**
		Creates an options object with the defaults listed on its fields.
	**/
	public function new() {}
}