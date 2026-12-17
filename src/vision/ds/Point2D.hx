package vision.ds;

import vision.tools.MathTools;

/**
	A mutable two-dimensional point with floating-point coordinates. In image space x is the column and y is the row.
**/
@:structInit
class Point2D {
	/**
		The x-coordinate of the point.
	**/
	public var x:Float;

	/**
		The y-coordinate of the point.
	**/
	public var y:Float;

	/**
		Initializes a new instance of the Point2D class with the specified x and y coordinates.

		you can construct a Point2D object by using the following syntax too:
		```haxe
		var point:Point2D = {x: 10, y: 20};
		```    
	**/
	public inline function new(x:Float = 0, y:Float = 0) {
		this.x = x;
		this.y = y;
	}

	/**
		Returns a `String` representations of this `Point2D`.
	**/
	public inline function toString():String {
		return '($x, $y)';
	}

	/**
		Returns a new `Point2D` instance, similar to this one.
	**/
	public inline function copy():Point2D {
		return {x: x, y: y};
	}

	/**
		Returns the straight-line distance to point, computed as the square root of the sum of squared coordinate differences.
	**/
	public inline function distanceTo(point:Point2D):Float {
		return MathTools.distanceBetweenPoints(this, point);
	}

	/**
		Returns the bearing from this point to point in degrees, measured from the positive x axis toward the positive y axis.
	**/
	public inline function degreesTo(point:Point2D):Float {
		return MathTools.degreesFromPointToPoint2D(this, point);
	}

	/**
		Returns the bearing from this point to point in radians, using atan2 of vertical and horizontal displacement.
	**/
	public inline function radiansTo(point:Point2D):Float {
		return MathTools.radiansFromPointToPoint2D(this, point);
	}
}
