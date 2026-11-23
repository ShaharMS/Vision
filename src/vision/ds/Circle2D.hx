package vision.ds;

/**
	A circle in a two-dimensional coordinate space, defined by a center and a radius.
**/
class Circle2D {
	/** Center point, in the same coordinate space as the surrounding geometry. Its coordinates can be edited through the point reference. **/
	public var center(default, null):Point2D;
	/** Distance from the center to the circumference in coordinate units. **/
	public var radius(default, null):Float;

	/**
		Stores the supplied center by reference and uses the supplied radius as-is. Supply a nonnegative radius when using the circle for geometry.
	**/
	public inline function new(center:Point2D, radius:Float) {
		this.center = center;
		this.radius = radius;
	}

	/**
		Creates a circle with the same radius and an independent copy of its center.
	**/
	public inline function copy():Circle2D {
		return new Circle2D(center.copy(), radius);
	}

	/**
		Returns the center coordinates and radius in diagnostic text.
	**/
	@:keep
	public inline function toString():String {
		return 'Circle2D(center=${center.toString()}, radius=$radius)';
	}
}