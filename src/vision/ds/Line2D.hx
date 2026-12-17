package vision.ds;

import vision.tools.MathTools;

/**
	A finite line segment between two points. Length is the Euclidean
	distance between the endpoints, and the midpoint averages their coordinates.
	Slope and angles are cached. Assigning endpoint properties invokes their setters,
	while changing a coordinate on an endpoint object bypasses those setters.
**/
class Line2D {

	/**
		The distance between `start` and `end`
	**/
	public var length(get, null):Float;

	/**
		The slope of the line stretched from `start` to `end`
	**/
	public var slope(default, null):Float;

	/**
		The degrees of the line stretched from `start` to `end`
	**/
	public var degrees(default, null):Float;

	/**
		The radians of the line stretched from `start` to `end`
	**/
	public var radians(default, null):Float;

	/**
		The starting point of this `Line2D`.
	**/
	public var start(default, set):Point2D = {x: 0, y: 0};

	/**
		The ending point of this `Line2D`.
	**/
	public var end(default, set):Point2D = {x: 0, y: 0};

	/**
		The middle point of this `Line2D`
	**/
	public var middle(get, set):Point2D;

	/**
		Copies both supplied endpoint coordinates and initializes slope and angles from their direction.
	**/
	public inline function new(start:Point2D, end:Point2D) {
		this.start.x = start.x;
		this.start.y = start.y;
		this.end.x = end.x;
		this.end.y = end.y;
		radians = MathTools.radiansFromPointToPoint2D(start, end);
		slope = MathTools.radiansToSlope(radians);
		degrees = MathTools.radiansToDegrees(radians);
	}

	/**
		Computes Euclidean length from the current endpoint coordinates.
	**/
	inline function get_length():Float {
		return Math.sqrt(Math.pow(this.end.x - this.start.x, 2) + Math.pow(this.end.y - this.start.y, 2));
	}

	/**
		Returns the intersection lying on both finite segments, with coordinates truncated toward zero. Parallel, collinear and degenerate segments return null.
	**/
	public function intersect(line:Line2D):Point2D {
		return MathTools.intersectionBetweenLine2Ds(this, line);		
	}

	/**
		Returns zero for intersecting segments, otherwise the minimum absolute distance from an endpoint of either segment to the supporting line of the other.
	**/
	public function distanceTo(line:Line2D):Float {
		return MathTools.distanceBetweenLines2D(this, line);
	}

	/**
		Returns a `String` representation of this `Line2D`.
	**/
	@:keep
	public inline function toString():String {
		return '\n (${start.x}, ${start.y}) --> (${end.x}, ${end.y})';
	}

	/**
		Creates a segment starting at the ray reference point. Steps one unit along the ray direction and truncates the resulting endpoint coordinates toward zero.
	**/
	public static inline function fromRay2D(ray:Ray2D):Line2D {
		var x:Float = ray.point.x;
		var y:Float = ray.point.y;
		var length:Float = 1;
		var end:Point2D = new Point2D(Std.int(x + length * Math.cos(ray.radians)), Std.int(y + length * Math.sin(ray.radians)));
		return new Line2D(ray.point, end);
	}

	/**
		Constructs a new `Ray2D` using this `Line2D`'s start point and slope.
	**/
	public inline function toRay2D():Ray2D {
		return new Ray2D(this.start, this.slope);
	}

	inline function set_start(value:Point2D):Point2D {
		radians = MathTools.radiansFromPointToPoint2D(value, end);
		slope = MathTools.radiansToSlope(radians);
		degrees = MathTools.radiansToDegrees(radians);
		return start = value;
	}

	inline function set_end(value:Point2D):Point2D {
		radians = MathTools.radiansFromPointToPoint2D(value, end);
		slope = MathTools.radiansToSlope(radians);
		degrees = MathTools.radiansToDegrees(radians);
		return end = value;
	}

	/**
		Returns a new point averaging the endpoint coordinates.
	**/
	inline function get_middle():Point2D {
		return {x: (start.x + end.x) / 2, y: (start.y + end.y) / 2};
	}

	/**
		Translates both endpoints by the displacement from the current midpoint to the requested midpoint.
	**/
	inline function set_middle(value:Point2D):Point2D {
		final previousMiddle = get_middle();
		final horizontalOffset = value.x - previousMiddle.x;
		final verticalOffset = value.y - previousMiddle.y;

		start.y += verticalOffset;
		end.y += verticalOffset;
		start.x += horizontalOffset;
		end.x += horizontalOffset;

		return get_middle();
	}
}
