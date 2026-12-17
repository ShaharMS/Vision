package vision.ds.specifics;

/**
	Selects how the per-pixel similarities become one image score. The highest mode takes the largest similarity, the average mode takes the mean, and the baseline mode subtracts above-mean deviations from one.
**/
enum abstract SimilarityScoringMechanism(Int) to Int { 
    var HIGHEST_COLOR_DIFFERENCE;
    var AVERAGE_COLOR_DIFFERENCE;
    var SUM_BASELINE_OVERSHOOTS;
}