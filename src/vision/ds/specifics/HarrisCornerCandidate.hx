package vision.ds.specifics;

import vision.ds.IntPoint2D;

/**
	A corner peak still carrying its Harris response score for ranking and spacing filters.
**/
typedef HarrisCornerCandidate = {
	/** Location of the response peak. **/
	var point:IntPoint2D;
	/** Response value used to rank this peak. **/
	var score:Float;
}