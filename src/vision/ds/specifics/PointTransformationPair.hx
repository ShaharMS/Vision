package vision.ds.specifics;

/**
	Pairs a source point with its corresponding destination point for fitting a coordinate transformation.
**/
@:structInit
class PointTransformationPair {
    
    /** Source coordinate before transformation. **/
    public var from:Point2D;
    /** Destination coordinate after transformation. **/
    public var to:Point2D;

    /**
        Creates a correspondence and retains both point references.
    **/
    public function new(from:Point2D, to:Point2D) {
        this.from = from;
        this.to = to;
    }
}