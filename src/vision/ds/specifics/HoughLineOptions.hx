package vision.ds.specifics;

/**
	Controls voting in the line accumulator. Each cell represents a possible line by its angle and signed distance from the origin.
**/
@:structInit
class HoughLineOptions {
	/** Positive spacing between signed distance bins, in image pixels. **/
	public var rhoResolution:Float = 1;
	/** Positive spacing between line-normal angle bins, in radians. **/
	public var thetaResolution:Float = Math.PI / 180;
	/** Minimum accumulated weight required to consider a line peak. **/
	public var voteThreshold:Int = 100;
	/** First line-normal angle sampled, in radians. **/
	public var minTheta:Float = 0;
	/** Exclusive upper bound for line-normal angles, in radians. **/
	public var maxTheta:Float = Math.PI;
	/** Weights edge-image votes by intensity. When false, each edge pixel contributes one vote. **/
	public var useEdgeValueWeights:Bool = false;

	/**
		Creates an options object with the defaults listed on its fields.
	**/
	public function new() {}
}