package vision.ds.specifics;

import vision.ds.Line2D;

/**
	An extracted line segment plus the accumulator metadata used to merge colinear fragments.
**/
typedef ProbabilisticSegment = {
	/** Bounded run along a candidate line. **/
	var line:Line2D;
	/** Edge weight observed along the extracted run. **/
	var supportVotes:Float;
	/** Total accumulator votes for the supporting candidate line. **/
	var candidateVotes:Float;
	/** Signed candidate distance from the image origin. **/
	var candidateRho:Float;
	/** Candidate normal angle in radians. **/
	var candidateTheta:Float;
}