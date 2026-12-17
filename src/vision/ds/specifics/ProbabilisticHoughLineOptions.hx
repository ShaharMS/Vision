package vision.ds.specifics;

/**
	Adds segment extraction settings to the line accumulator options. A line peak defines a direction to search, and supported runs along it become segments.
**/
@:structInit
class ProbabilisticHoughLineOptions extends HoughLineOptions {
	/** Minimum vote count for locating candidate lines before tracing segments. A nonpositive value falls back to the inherited vote threshold, with a minimum fallback of one. **/
	public var candidateThreshold:Int = 100;
	/** Minimum length in pixels required to retain an extracted segment. **/
	public var minLineLength:Float = 0;
	/** Largest unsupported distance in pixels permitted between samples on the same segment. **/
	public var maxLineGap:Float = 0;

	/**
		Creates an options object with the defaults listed on its fields.
	**/
	public function new() {
		super();
	}
}