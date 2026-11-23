package vision.ds.specifics;

import vision.ds.Circle2D;

/**
	A detected circle still carrying accumulator votes for ranking and duplicate suppression.
**/
typedef HoughCircleCandidate = {
	/** Circle geometry in source image coordinates. **/
	var circle:Circle2D;
	/** Center accumulator score used to rank candidates. **/
	var votes:Float;
}