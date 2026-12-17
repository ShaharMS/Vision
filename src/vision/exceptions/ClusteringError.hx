package vision.exceptions;

/**
	Reports invalid clustering input or failure to converge.
**/
class ClusteringError extends VisionException {
	/**
		Records the clustering failure and the algorithm-specific error label.
	**/
	public function new(message:String, type:String) {
		super(message, type);
	}
}
