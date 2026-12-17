package vision.ds.specifics;

import vision.ds.Point2D;

/**
	Tone curves in normalized sRGB. Each point maps input x to output y, both in [0, 1].
	Supply at least two points in strictly increasing x order. Values between points
	interpolate linearly and values beyond the endpoints use the nearest endpoint.
	Omitted curves pass their input through.
**/
@:structInit
class GradeOptions {
	/** Master curve applied to all three channels first. **/
	public var curve:Null<Array<Point2D>> = null;
	/** Red channel curve applied after the master curve. **/
	public var redCurve:Null<Array<Point2D>> = null;
	/** Green channel curve applied after the master curve. **/
	public var greenCurve:Null<Array<Point2D>> = null;
	/** Blue channel curve applied after the master curve. **/
	public var blueCurve:Null<Array<Point2D>> = null;
	/** Nonnegative saturation multiplier. Zero gives grayscale, 1 keeps the graded colors. Default 1. **/
	public var saturation:Float = 1;
	/** Blend from the original (0) to the graded result (1). Default 1. **/
	public var strength:Float = 1;
}
