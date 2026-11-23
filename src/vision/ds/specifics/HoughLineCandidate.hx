package vision.ds.specifics;

import vision.ds.Ray2D;

/**
	A detected line in `(rho, theta)` space before public results are stripped to `Ray2D`.
**/
typedef HoughLineCandidate = {
	/** Supporting line encoded by its normal and signed distance. **/
	var ray:Ray2D;
	/** Accumulated vote weight at this line’s peak. **/
	var votes:Float;
}