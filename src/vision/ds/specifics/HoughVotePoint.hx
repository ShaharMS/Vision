package vision.ds.specifics;

/**
	An edge sample used while voting in the line accumulator.
**/
typedef HoughVotePoint = {
	/** Horizontal coordinate in the source image. **/
	var x:Float;
	/** Vertical coordinate in the source image. **/
	var y:Float;
	/** Weight added to each line bin compatible with this sample. **/
	var vote:Float;
}