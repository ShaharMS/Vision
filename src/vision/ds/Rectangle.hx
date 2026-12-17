package vision.ds;

/**
	Mutable integer bounds with an origin and extents. In image space x moves right and y moves down. When used as a pixel region, the right and bottom edges are exclusive.
**/
@:structInit
class Rectangle {
	/**
		Horizontal origin, in pixels for image bounds.
	**/
	public var x:Int;
	/**
		Vertical origin, in pixels for image bounds.
	**/
	public var y:Int;
	/**
		Horizontal extent. The exclusive right edge is x + width.
	**/
	public var width:Int;
	/**
		Vertical extent. The exclusive bottom edge is y + height.
	**/
	public var height:Int;
}
