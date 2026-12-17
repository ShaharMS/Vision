package vision.ds.specifics;


/**
	One group produced by color clustering, with the representative color and the member colors.
**/
class ColorCluster {
	/** Representative color of the group. **/
	public var centroid:Color;
	/** Color values assigned to this group. **/
	public var items:Array<Color>;

	/**
		Stores the representative color and member array. The array is kept by reference.
	**/
	public function new(centroid:Color, items:Array<Color>) {
        this.centroid = centroid;
        this.items = items;
    }
}
