package vision.tools;

import vision.ds.Point3D;
import vision.ds.IntPoint2D;
import haxe.Int64;
import vision.ds.Rectangle;
import vision.ds.Ray2D;
import vision.ds.Line2D;
import vision.ds.Point2D;

/**
	Numeric, geometric, and scalar-array helpers for Vision. Methods include
	distances and intersections, angle conversions, range operations, and wrappers
	around Haxe Math. Angle parameters are in radians unless the name or parameter
	explicitly says degrees.
**/
class MathTools {
	//-----------------------------------------------------------------------------------------
	// Constants
	//-----------------------------------------------------------------------------------------
	public static var PI(get, null):Float;
	public static var PI_OVER_2(get, never):Float;
	public static var NEGATIVE_INFINITY(get, null):Float;
	public static var POSITIVE_INFINITY(get, null):Float;
	public static var NaN(get, null):Float;

	public static var SQRT2(get, null):Float;

	@:noCompletion static inline function get_SQRT2()
		return 1.4142135623730951;

	public static var SQRT3(get, null):Float;

	@:noCompletion static inline function get_SQRT3()
		return 1.7320508075688772;

	//-----------------------------------------------------------------------------------------
	// Ray2D Extensions
	//-----------------------------------------------------------------------------------------

	/**
		Returns the distance from the point to the supporting line of the ray.
	**/
	public static inline function distanceFromRayToPoint2D(ray:Ray2D, point:Point2D):Float {
		return distanceFromPointToRay2D(point, ray);
	}

	/**
		Solves the intersection of the infinite lines through the two rays. Each
		line is written as an origin plus a scaled direction. Solving for the scale
		on the first line gives the intersection. Parallel directions produce a zero
		denominator and return null.
	**/
	public static inline function intersectionBetweenRay2Ds(ray:Ray2D, ray2:Ray2D):Point2D {
		final line1StartX = ray.point.x;
		final line1StartY = ray.point.y;
		final line1EndX = ray.point.x + cos(ray.radians) * 1000;
		final line1EndY = ray.point.y + sin(ray.radians) * 1000;
		final line2StartX = ray2.point.x;
		final line2StartY = ray2.point.y;
		final line2EndX = ray2.point.x + cos(ray2.radians) * 1000;
		final line2EndY = ray2.point.y + sin(ray2.radians) * 1000;
		// if the lines intersect, the result contains the x and y of the intersection (treating the lines as infinite) and booleans for whether line segment 1 or line segment 2 contain the point
		var denominator, a, b, numerator1, numerator2, result:Point2D = null;
		denominator = ((line2EndY - line2StartY) * (line1EndX - line1StartX)) - ((line2EndX - line2StartX) * (line1EndY - line1StartY));
		if (denominator == 0) {
			return result;
		}
		a = line1StartY - line2StartY;
		b = line1StartX - line2StartX;
		numerator1 = ((line2EndX - line2StartX) * a) - ((line2EndY - line2StartY) * b);
		numerator2 = ((line1EndX - line1StartX) * a) - ((line1EndY - line1StartY) * b);
		a = numerator1 / denominator;
		b = numerator2 / denominator;

		// if we cast these lines infinitely in both directions, they intersect here:
		result = new Point2D();
		result.x = line1StartX + (a * (line1EndX - line1StartX));
		result.y = line1StartY + (a * (line1EndY - line1StartY));
		return result;
	}

	/**
		For rays with equal stored angles, constructs a perpendicular and measures the distance between the supporting lines. Different stored angles return zero.
	**/
	public static inline function distanceBetweenRays2D(ray:Ray2D, ray2:Ray2D):Float {
		if (ray.radians != ray2.radians) return 0;
		final point = ray.point; // some point on the ray
		final intersectionOfPerpendicularWithRay2 = intersectionBetweenRay2Ds(ray2,
			new Ray2D(point, null, ray.degrees + 90)); // basically, calculates the intersection between ray2 and the perpendicular to ray.
		return distanceBetweenPoints(point,
			intersectionOfPerpendicularWithRay2); // this would be the shortest distance, since the perpendicular between two parallel lines is always the shortest line between them.
	}

	/**
		Gets the point on `ray` , which is `distance` points away
		from `startXPos`.

		In order to avoid returning two points (since
		any point on the ray has 2 points with the exact same distance from it),
		you have the `goPositive` value.


		@param startXPos The `x` position to start from.
		@param distance The distance from `start` to the resulting point.
		@param goPositive Whether or not the resulting point is in front/behind `start`. `true` means in front, `false` means behind.
	**/
	public static inline function findPointAtDistanceUsingX(ray:Ray2D, startXPos:Float, distance:Float, goPositive:Bool = true):Point2D {
		// Were going to step one point to the right, and check how much distance was covered.
		// After checking, were going to divide distance with the distance between start to start(y + 1)
		// Make sure to not surpass `distance`
		distance = MathTools.abs(distance);
		final start = ray.getPointAtX(startXPos);
		final step = MathTools.distanceBetweenPoints(ray.getPointAtX(start.y + 1), start);
		var axisDistance = distance / step;
		return ray.getPointAtY(start.y + (if (goPositive) axisDistance else -axisDistance));
	}

	/**
		Gets the point on `ray` , which is `distance` points away
		from `startYPos`.

		In order to avoid returning two points (since
		any point on the ray has 2 points with the exact same distance from it),
		you have the `goPositive` value.


		@param startYPos The `y` position to start from.
		@param distance The distance from `start` to the resulting point.
		@param goPositive Whether or not the resulting point is in front/behind `start`. `true` means in front, `false` means behind.
	**/
	public static inline function findPointAtDistanceUsingY(ray:Ray2D, startYPos:Float, distance:Float, goPositive:Bool = true):Point2D {
		// Were going to step one point to the right, and check how much distance was covered.
		// After checking, were going to divide distance with the distance between start to start(y + 1)
		// Make sure to not surpass `distance`
		distance = MathTools.abs(distance);
		final start = ray.getPointAtY(startYPos);
		final step = MathTools.distanceBetweenPoints(ray.getPointAtY(start.x + 1), start);
		var axisDistance = distance / step;
		return ray.getPointAtX(start.x + (if (goPositive) axisDistance else -axisDistance));
	}

	//-----------------------------------------------------------------------------------------
	// Line2D Extensions
	//-----------------------------------------------------------------------------------------

	/**
		Returns signed perpendicular distance to the infinite line through the
		segment endpoints. Divides the implicit line equation evaluated at the point
		by the segment length, making the result a distance in coordinate units.
		Use the absolute value when the side of the line does not matter.
	**/
	public static inline function distanceFromLineToPoint2D(line:Line2D, point:Point2D):Float {
		final lineEquationValue = (line.start.y
			- line.end.y) * point.x
			+ (line.end.x - line.start.x) * point.y
			+ (line.start.x * line.end.y - line.end.x * line.start.y);
		final lineLength = sqrt(pow(line.end.x - line.start.x, 2) + pow(line.end.y - line.start.y, 2));
		final signedDistance = lineEquationValue / lineLength;
		return signedDistance;
	}

	/**
		Returns zero when the segments intersect. Otherwise returns the smallest absolute distance from an endpoint of either segment to the other segment’s supporting line.
	**/
	public static inline function distanceBetweenLines2D(line1:Line2D, line2:Line2D):Float {
		if (intersectionBetweenLine2Ds(line1, line2) != null) {
			return 0;
		}
		final distance1:Float = abs(distanceFromLineToPoint2D(line1, line2.start));
		final distance2:Float = abs(distanceFromLineToPoint2D(line1, line2.end));
		final distance3:Float = abs(distanceFromLineToPoint2D(line2, line1.start));
		final distance4:Float = abs(distanceFromLineToPoint2D(line2, line1.end));

		final distance:Float = min(distance1, distance2, distance3, distance4);
		return distance;
	}

	/**
		Delegates to radiansFromPointToLine2D to measure the point relative to the segment start.
	**/
	public static inline function radiansFromLineToPoint2D(line:Line2D, point:Point2D):Float {
		return radiansFromPointToLine2D(point, line);
	}

	/**
		Solves the two segment equations for their interpolation fractions.
		Each fraction must lie in the inclusive interval zero to one for the lines
		to meet on both segments. Returns null for parallel or zero-length segments
		or intersections beyond either endpoint. Returned coordinates are truncated
		toward zero.
	**/
	public static inline function intersectionBetweenLine2Ds(line1:Line2D, line2:Line2D):Point2D {
		final x1 = line1.start.x, y1 = line1.start.y;
		final x2 = line1.end.x, y2 = line1.end.y;
		final x3 = line2.start.x, y3 = line2.start.y;
		final x4 = line2.end.x, y4 = line2.end.y;
		final denominator = ((y4 - y3) * (x2 - x1) - (x4 - x3) * (y2 - y1));

		if ((x1 == x2 && y1 == y2) || (x3 == x4 && y3 == y4)) return null;
		if (denominator == 0) return null; // if the denominator is 0, the lines are parallel

		final firstFraction = ((x4 - x3) * (y1 - y3) - (y4 - y3) * (x1 - x3)) / denominator;
		final secondFraction = ((x2 - x1) * (y1 - y3) - (y2 - y1) * (x1 - x3)) / denominator;

		// is the intersection along the segments?
		if (firstFraction < 0 || firstFraction > 1 || secondFraction < 0 || secondFraction > 1) return null;

		// Return an object with the x and y coordinates of the intersection
		final x = x1 + firstFraction * (x2 - x1);
		final y = y1 + firstFraction * (y2 - y1);

		return {x: Std.int(x), y: Std.int(y)};
	}

	/**
		Reflects both endpoints horizontally about the rectangle center and returns the mutated segment.
	**/
	public static inline function mirrorInsideRectangle(line:Line2D, rect:Rectangle):Line2D {
		final startOffsetX = line.start.x - rect.x;
		final endOffsetX = line.end.x - rect.x;

		line.start.x = rect.x + rect.width - startOffsetX;
		line.end.x = rect.x + rect.width - endOffsetX;
		return line;
	}

	/**
		Changes both endpoint y coordinates by reflection about rect.y + rect.width / 2. The current formula uses the rectangle width for the vertical reflection.
	**/
	public static inline function flipInsideRectangle(line:Line2D, rect:Rectangle):Line2D {
		final startOffsetY = line.start.y - rect.y;
		final endOffsetY = line.end.y - rect.y;

		line.start.y = rect.y + rect.width - startOffsetY;
		line.end.y = rect.y + rect.width - endOffsetY;
		return line;
	}

	/**
		Reflects both coordinates about the middle of the square described by rect.x, rect.y, and rect.width. Adjusts the segment in place.
	**/
	public static inline function invertInsideRectangle(line:Line2D, rect:Rectangle):Line2D {
		final startOffsetY = line.start.y - rect.y;
		final endOffsetY = line.end.y - rect.y;
		final startOffsetX = line.start.x - rect.x;
		final endOffsetX = line.end.x - rect.x;

		line.start.x = rect.x + rect.width - startOffsetX;
		line.end.x = rect.x + rect.width - endOffsetX;
		line.start.y = rect.y + rect.width - startOffsetY;
		line.end.y = rect.y + rect.width - endOffsetY;
		return line;
	}

	//-----------------------------------------------------------------------------------------
	// Point2D Extensions
	//-----------------------------------------------------------------------------------------

	/** Returns the Euclidean distance from the point to its projection on the supporting line of the ray. **/
	overload extern public static inline function distanceFromPointToRay2D(point:Point2D, ray:Ray2D):Float {
		// Get the closest point on the ray to the given point
		final closestPoint:Point2D = getClosestPointOnRay2D(point, ray);

		// Calculate the distance between the closest point and the given point
		final horizontalDistance:Float = closestPoint.x - point.x;
		final verticalDistance:Float = closestPoint.y - point.y;
		final distance:Float = Math.sqrt(Math.pow(horizontalDistance, 2) + Math.pow(verticalDistance, 2));

		return distance;
	}

	/** Projects the point onto the segment direction and clamps the interpolation fraction to [0, 1]. Returns the distance to that point on the segment. **/
	overload extern public static inline function distanceFromPointToLine2D(point:Point2D, line:Line2D):Float {
		final middle = new Point2D(line.end.x - line.start.x, line.end.y - line.start.y);
		final denominator = middle.x * middle.x + middle.y * middle.y;
		var ratio = ((point.x - line.start.x) * middle.x + (point.y - line.start.y) * middle.y) / denominator;

		if (ratio > 1) ratio = 1;
		else if (ratio < 0) ratio = 0;

		final x = line.start.x + ratio * middle.x;
		final y = line.start.y + ratio * middle.y;

		final horizontalDistance = x - point.x;
		final verticalDistance = y - point.y;

		return sqrt(horizontalDistance * horizontalDistance + verticalDistance * verticalDistance);
	}

	/** Subtracts the segment angle from the bearing from its start to the point, without normalizing the difference. **/
	overload extern public static inline function radiansFromPointToLine2D(point:Point2D, line:Line2D):Float {
		final angle:Float = atan2(line.end.y - line.start.y, line.end.x - line.start.x);
		final angle2:Float = atan2(point.y - line.start.y, point.x - line.start.x);
		return angle2 - angle;
	}

	/** Returns the bearing in radians by passing vertical and horizontal displacement to atan2. **/
	overload extern public static inline function radiansFromPointToPoint2D(point1:Point2D, point2:Point2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return atan2(y, x);
	}

	/** Returns the bearing in degrees from the positive x axis toward the positive y axis. **/
	overload extern public static inline function degreesFromPointToPoint2D(point1:Point2D, point2:Point2D):Float {
		return radiansToDegrees(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the tangent of the bearing from the first point to the second. **/
	overload extern public static inline function slopeFromPointToPoint2D(point1:Point2D, point2:Point2D):Float {
		return radiansToSlope(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the square root of the sum of squared coordinate differences. **/
	overload extern public static inline function distanceBetweenPoints(point1:Point2D, point2:Point2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return sqrt(x * x + y * y);
	}

	/** Returns the bearing in radians by passing vertical and horizontal displacement to atan2. **/
	overload extern public static inline function radiansFromPointToPoint2D(point1:Point2D, point2:IntPoint2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return atan2(y, x);
	}

	/** Returns the bearing in degrees from the positive x axis toward the positive y axis. **/
	overload extern public static inline function degreesFromPointToPoint2D(point1:Point2D, point2:IntPoint2D):Float {
		return radiansToDegrees(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the tangent of the bearing from the first point to the second. **/
	overload extern public static inline function slopeFromPointToPoint2D(point1:Point2D, point2:IntPoint2D):Float {
		return radiansToSlope(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the square root of the sum of squared coordinate differences. **/
	overload extern public static inline function distanceBetweenPoints(point1:Point2D, point2:IntPoint2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return sqrt(x * x + y * y);
	}

	/** Projects the point onto the ray’s slope vector on the supporting line. The scale is the dot product divided by the squared vector length. **/
	overload extern public static inline function getClosestPointOnRay2D(point:Point2D, ray:Ray2D):Point2D {
		// Vector from the origin of the ray to the given point
		var horizontalDisplacement:Float = point.x - ray.point.x;
		var verticalDisplacement:Float = point.y - ray.point.y;

		// Projection of v onto the direction vector of the ray
		var projection:Float = (horizontalDisplacement * 1 + verticalDisplacement * ray.slope) / (1 + pow(ray.slope, 2));

		// Coordinates of the closest point on the ray
		var x:Float = ray.point.x + projection * 1;
		var y:Float = ray.point.y + projection * ray.slope;

		return new Point2D(x, y);
	}

	//-----------------------------------------------------------------------------------------
	// IntPoint2D Extensions
	//-----------------------------------------------------------------------------------------

	/** Returns the Euclidean distance from the point to its projection on the supporting line of the ray. **/
	overload extern public static inline function distanceFromPointToRay2D(point:IntPoint2D, ray:Ray2D):Float {
		// Get the closest point on the ray to the given point
		final closestPoint:Point2D = getClosestPointOnRay2D(point, ray);

		// Calculate the distance between the closest point and the given point
		final horizontalDistance:Float = closestPoint.x - point.x;
		final verticalDistance:Float = closestPoint.y - point.y;
		final distance:Float = Math.sqrt(Math.pow(horizontalDistance, 2) + Math.pow(verticalDistance, 2));

		return distance;
	}

	/** Projects the point onto the segment direction and clamps the interpolation fraction to [0, 1]. Returns the distance to that point on the segment. **/
	overload extern public static inline function distanceFromPointToLine2D(point:IntPoint2D, line:Line2D):Float {
		final middle = new Point2D(line.end.x - line.start.x, line.end.y - line.start.y);
		final denominator = middle.x * middle.x + middle.y * middle.y;
		var ratio = ((point.x - line.start.x) * middle.x + (point.y - line.start.y) * middle.y) / denominator;

		if (ratio > 1) ratio = 1;
		else if (ratio < 0) ratio = 0;

		final x = line.start.x + ratio * middle.x;
		final y = line.start.y + ratio * middle.y;

		final horizontalDistance = x - point.x;
		final verticalDistance = y - point.y;

		return sqrt(horizontalDistance * horizontalDistance + verticalDistance * verticalDistance);
	}

	/** Subtracts the segment angle from the bearing from its start to the point, without normalizing the difference. **/
	overload extern public static inline function radiansFromPointToLine2D(point:IntPoint2D, line:Line2D):Float {
		final angle:Float = atan2(line.end.y - line.start.y, line.end.x - line.start.x);
		final angle2:Float = atan2(point.y - line.start.y, point.x - line.start.x);
		return angle2 - angle;
	}

	/** Returns the bearing in radians by passing vertical and horizontal displacement to atan2. **/
	overload extern public static inline function radiansFromPointToPoint2D(point1:IntPoint2D, point2:IntPoint2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return atan2(y, x);
	}

	/** Returns the bearing in degrees from the positive x axis toward the positive y axis. **/
	overload extern public static inline function degreesFromPointToPoint2D(point1:IntPoint2D, point2:IntPoint2D):Float {
		return radiansToDegrees(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the tangent of the bearing from the first point to the second. **/
	overload extern public static inline function slopeFromPointToPoint2D(point1:IntPoint2D, point2:IntPoint2D):Float {
		return radiansToSlope(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the square root of the sum of squared coordinate differences. **/
	overload extern public static inline function distanceBetweenPoints(point1:IntPoint2D, point2:IntPoint2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return sqrt(x * x + y * y);
	}

	/** Returns the bearing in radians by passing vertical and horizontal displacement to atan2. **/
	overload extern public static inline function radiansFromPointToPoint2D(point1:IntPoint2D, point2:Point2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return atan2(y, x);
	}

	/** Returns the bearing in degrees from the positive x axis toward the positive y axis. **/
	overload extern public static inline function degreesFromPointToPoint2D(point1:IntPoint2D, point2:Point2D):Float {
		return radiansToDegrees(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the tangent of the bearing from the first point to the second. **/
	overload extern public static inline function slopeFromPointToPoint2D(point1:IntPoint2D, point2:Point2D):Float {
		return radiansToSlope(radiansFromPointToPoint2D(point1, point2));
	}

	/** Returns the square root of the sum of squared coordinate differences. **/
	overload extern public static inline function distanceBetweenPoints(point1:IntPoint2D, point2:Point2D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		return sqrt(x * x + y * y);
	}

	/** Projects the point onto the ray’s slope vector on the supporting line. The scale is the dot product divided by the squared vector length. **/
	overload extern public static inline function getClosestPointOnRay2D(point:IntPoint2D, ray:Ray2D):Point2D {
		// Vector from the origin of the ray to the given point
		var horizontalDisplacement:Float = point.x - ray.point.x;
		var verticalDisplacement:Float = point.y - ray.point.y;

		// Projection of v onto the direction vector of the ray
		var projection:Float = (horizontalDisplacement * 1 + verticalDisplacement * ray.slope) / (1 + pow(ray.slope, 2));

		// Coordinates of the closest point on the ray
		var x:Float = ray.point.x + projection * 1;
		var y:Float = ray.point.y + projection * ray.slope;

		return new Point2D(x, y);
	}

	//-----------------------------------------------------------------------------
	// Point3D
	//-----------------------------------------------------------------------------

	/** Returns the square root of the sum of squared coordinate differences. **/
	overload extern public static inline function distanceBetweenPoints(point1:Point3D, point2:Point3D):Float {
		final x:Float = point2.x - point1.x;
		final y:Float = point2.y - point1.y;
		final z:Float = point2.z - point1.z;
		return sqrt(x * x + y * y + z * z);
	}

	//-----------------------------------------------------------------------------------------
	// General
	//-----------------------------------------------------------------------------------------

	/**
		Limits an integer to the inclusive minimum and maximum. Supply the bounds in ascending order.
	**/
	public static inline function clamp(value:Int, minimum:Int, maximum:Int):Int {
		return inline min(inline max(value, minimum), maximum);
	}

	/**
		Returns true if the value belongs to at least one supplied inclusive range.
	**/
	public static function isBetweenRanges(value:Float, ...ranges:{start:Float, end:Float}):Bool {
		for (range in ranges) {
			if (isBetweenRange(value, range.start, range.end)) return true;
		}
		return false;
	}

	/**
		Checks inclusive numeric bounds. Reversed endpoints are accepted.
	**/
	public static inline function isBetweenRange(value:Float, min:Float, max:Float):Bool {
		var rangeStart = min;
		var rangeEnd = max;
		if (rangeEnd < rangeStart) {
			var temp = rangeStart;
			rangeStart = rangeEnd;
			rangeEnd = temp;
		}
		return value >= rangeStart && value <= rangeEnd;
	}

	/**
		Ensures that the value is between min and max, by wrapping the value around
		when it is outside of the range.
	**/
	public static inline function wrapInt(value:Int, min:Int, max:Int):Int {
		var range = max - min + 1;

		if (value < min) value += range * Std.int((min - value) / range + 1);

		return min + (value - min) % range;
	}

	/**
		Ensures that the value is between min and max, by wrapping the value around
		when it is outside of the range.
	**/
	public static inline function wrapFloat(value:Float, min:Float, max:Float):Float {
		var range = max - min;

		if (value < min) value += range * (min - value) / range + 1;

		return min + (value - min) % range;
	}

	/**
		Ensures that the value is between min and max, by bounding the value when it is outside of the range.
	**/
	public static function boundInt(value:Int, min:Int, max:Int):Int {
		if (value < min) return min;
		if (value > max) return max;
		return value;
	}

	/**
		Limits a floating-point value to the supplied minimum and maximum.
	**/
	public static function boundFloat(value:Float, min:Float, max:Float):Float {
		var lowerBoundedValue = value < min ? min : value;
		return lowerBoundedValue > max ? max : lowerBoundedValue;
	}

	/**
		Returns `true` if `number` is positive, `false` if negative
	**/
	@:generic public static inline function isPositive<T:Number>(number:T):Bool {
		return (abs(cast number) / cast number) > 0;
	}

	/**
		Approximates the gamma function with the Lanczos series. Gamma extends
		factorials through gamma(n + 1) = n!. For inputs below one half, the reflection
		identity expresses the answer in terms of gamma(1 - x). Otherwise, accumulate
		the fitted rational terms and combine them with the power and exponential
		factors. The real gamma function has poles at nonpositive integers.
	**/
	public static function gamma(x:Float):Float {
		var lanczosShift = 7.0, coefficients = [
			 0.99999999999980993,     676.5203681218851, -1259.1392167224028,
			  771.32342877765313,   -176.61502916214059,  12.507343278686905,
			-0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7
		];

		if (x < 0.5) return Math.PI / (Math.sin(Math.PI * x) * gamma(1 - x));
		else {
			x--;
			var seriesSum = coefficients[0];
			var shiftedArgument = x + lanczosShift + 0.5;
			for (coefficientIndex in 1...coefficients.length) {
				seriesSum += coefficients[coefficientIndex] / (x + coefficientIndex);
			}
			return Math.sqrt(Math.PI * 2) * Math.pow(shiftedArgument, x + 0.5) * Math.exp(-shiftedArgument) * seriesSum;
		}
	}

	/**
		Returns gamma(value + 1), the usual factorial for nonnegative integers and its continuous extension where gamma is defined.
	**/
	public static function factorial(value:Float):Float {
		var val = gamma(value + 1);
		return val;
	}

	//-----------------------------------------------------------------------------------------
	// Conversions
	//-----------------------------------------------------------------------------------------

	/**
		Converts rise over run to the principal angle in degrees using the inverse tangent.
	**/
	public static inline function slopeToDegrees(slope:Float):Float {
		return atan(slope) * 180 / PI;
	}

	/**
		Converts rise over run to the principal angle in radians using the inverse tangent.
	**/
	public static inline function slopeToRadians(slope:Float):Float {
		return atan(slope);
	}

	/**
		Converts degrees to rise over run by taking the tangent of the corresponding radian angle.
	**/
	public static inline function degreesToSlope(degrees:Float):Float {
		return tan(degrees * PI / 180);
	}

	/**
		Converts an angle from degrees to radians by multiplying by π / 180.
	**/
	public static inline function degreesToRadians(degrees:Float):Float {
		return degrees * PI / 180;
	}

	/**
		Converts an angle from radians to degrees by multiplying by 180 / π.
	**/
	public static inline function radiansToDegrees(radians:Float):Float {
		return radians * 180 / PI;
	}

	/**
		Returns the slope of a line with the given radian angle using tangent.
	**/
	public static inline function radiansToSlope(radians:Float):Float {
		return tan(radians);
	}

	//-----------------------------------------------------------------------------------------
	// Trigonometric
	//-----------------------------------------------------------------------------------------

	/**
		Returns the reciprocal tangent of the angle in radians.
	**/
	public static inline function cotan(radians:Float):Float {
		return 1 / tan(radians);
	}

	/**
		Returns the reciprocal sine of the angle in radians.
	**/
	public static inline function cosec(radians:Float):Float {
		return 1 / sin(radians);
	}

	/**
		Returns the reciprocal cosine of the angle in radians.
	**/
	public static inline function sec(radians:Float):Float {
		return 1 / cos(radians);
	}

	/**
		Returns the sine of an angle expressed in degrees.
	**/
	public static inline function sind(degrees:Float):Float {
		return sin(inline degreesToRadians(degrees));
	}

	/**
		Returns the cosine of an angle expressed in degrees.
	**/
	public static inline function cosd(degrees:Float):Float {
		return cos(inline degreesToRadians(degrees));
	}

	/**
		Returns the tangent of an angle expressed in degrees.
	**/
	public static inline function tand(degrees:Float):Float {
		return tan(inline degreesToRadians(degrees));
	}

	/**
		Returns the cotangent of an angle expressed in degrees.
	**/
	public static inline function cotand(degrees:Float):Float {
		return cotan(inline degreesToRadians(degrees));
	}

	/**
		Returns the cosecant of an angle expressed in degrees.
	**/
	public static inline function cosecd(degrees:Float):Float {
		return cosec(inline degreesToRadians(degrees));
	}

	/**
		Returns the secant of an angle expressed in degrees.
	**/
	public static inline function secd(degrees:Float):Float {
		return sec(inline degreesToRadians(degrees));
	}

	//-----------------------------------------------------------------------------------------
	// Convenience
	//-----------------------------------------------------------------------------------------

	/**
		Rounds to the requested decimal position by scaling, rounding to an integer and scaling back.
	**/
	public static inline function truncate(num:Float, numbersAfterDecimal:Int):Float {
		var multiplier:Float = pow(10, numbersAfterDecimal);
		return round(num * multiplier) / multiplier;
	}

	/**
		Drops the fractional part by rounding toward zero.
	**/
	public static inline function cropDecimal(number:Float):Int {
		if (number < 0) return Math.ceil(number);
		return Math.floor(number);
	}

	//-----------------------------------------------------------------------------------------
	// Utilities For Number Arrays
	//-----------------------------------------------------------------------------------------

	/** Returns the largest supplied value. **/
	overload extern public static inline function max(value:Int, ...values:Int):Int return ArrayTools.max(values.toArray().concat([value]));
	/** Returns the largest supplied value. **/
	overload extern public static inline function max(value:Float, ...values:Float):Float return ArrayTools.max(values.toArray().concat([value]));
	/** Returns the largest supplied value. **/
	overload extern public static inline function max(value:Int64, ...values:Int64):Int64 return ArrayTools.max(values.toArray().concat([value]));

	/** Returns the smallest supplied value. **/
	overload extern public static inline function min(value:Int, ...values:Int):Int return ArrayTools.min(values.toArray().concat([value]));
	/** Returns the smallest supplied value. **/
	overload extern public static inline function min(value:Float, ...values:Float):Float return ArrayTools.min(values.toArray().concat([value]));
	/** Returns the smallest supplied value. **/
	overload extern public static inline function min(value:Int64, ...values:Int64):Int64 return ArrayTools.min(values.toArray().concat([value]));

	/** Returns the arithmetic mean of the supplied values. **/
	overload extern public static inline function average(value:Int, ...values:Int):Float return ArrayTools.average(values.toArray().concat([value]));
	/** Returns the arithmetic mean of the supplied values. **/
	overload extern public static inline function average(value:Float, ...values:Float):Float return ArrayTools.average(values.toArray().concat([value]));
	/** Returns the arithmetic mean of the supplied values. **/
	overload extern public static inline function average(value:Int64, ...values:Int64):Float return ArrayTools.average(values.toArray().concat([value]));

	/** Returns the result of ArrayTools.median for the supplied values. **/
	overload extern public static inline function median(value:Int, ...values:Int):Int return ArrayTools.median(values.toArray().concat([value]));
	/** Returns the result of ArrayTools.median for the supplied values. **/
	overload extern public static inline function median(value:Float, ...values:Float):Float return ArrayTools.median(values.toArray().concat([value]));
	/** Returns the result of ArrayTools.median for the supplied values. **/
	overload extern public static inline function median(value:Int64, ...values:Int64):Int64 return ArrayTools.median(values.toArray().concat([value]));


	// ----------------------------------------------------------------------------------------
	// Utilities For Number Types
	// ----------------------------------------------------------------------------------------

	/**
		Tests whether the floating-point value equals its integer conversion.
	**/
	public static inline function isInt(value:Float):Bool {
		return value == Std.int(value);
	}

	/**
		Int64 to Float, from `thx.core`, by Elliot Stoneham
	**/
	public static function toFloat(value:Int64):Float {
		var isNegative = false;
		if (value < 0) {
			if (value < Int64.make(0, 0)) return -9223372036854775808; // most -ve value can't be made +ve
			isNegative = true;
			value = -value;
		}
		var multiplier = 1.0, ret = 0.0;
		for (_ in 0...64) {
			if (Int64.and(value, Int64.make(0, 1)) != Int64.make(0, 0)) ret += multiplier;
			multiplier *= 2.0;
			value = Int64.shr(value, 1);
		}
		return (isNegative ? -1 : 1) * ret;
	}

	//-----------------------------------------------------------------------------------------
	// Math.hx compatibility
	//-----------------------------------------------------------------------------------------

	@:noCompletion static inline function get_NEGATIVE_INFINITY():Float
		return Math.NEGATIVE_INFINITY;

	@:noCompletion static inline function get_POSITIVE_INFINITY():Float
		return Math.POSITIVE_INFINITY;

	@:noCompletion static inline function get_NaN():Float
		return Math.NaN;

	@:noCompletion static inline function get_PI_OVER_2():Float
		return PI / 2;

	@:noCompletion static inline function get_PI():Float
		return Math.PI;

	/**
		Returns the nonnegative magnitude of a value.
	**/
	public static inline function abs(v:Float):Float
		return Math.abs(v);

	/**
		Returns the principal inverse cosine in radians.
	**/
	public static inline function acos(v:Float):Float
		return Math.acos(v);

	/**
		Returns the principal inverse sine in radians.
	**/
	public static inline function asin(v:Float):Float
		return Math.asin(v);

	/**
		Returns the principal inverse tangent in radians.
	**/
	public static inline function atan(v:Float):Float
		return Math.atan(v);

	/**
		Returns the angle of vector (x, y) in radians, including its quadrant.
	**/
	public static inline function atan2(y:Float, x:Float):Float
		return Math.atan2(y, x);

	/**
		Rounds upward toward positive infinity and returns an integer.
	**/
	public static inline function ceil(v:Float):Int
		return Math.ceil(v);

	/**
		Returns the cosine of the angle in radians.
	**/
	public static inline function cos(radians:Float):Float
		return Math.cos(radians);

	/**
		Raises the base of the natural logarithm to the supplied power.
	**/
	public static inline function exp(v:Float):Float
		return Math.exp(v);

	/**
		Rounds downward toward negative infinity and returns an integer.
	**/
	public static inline function floor(v:Float):Int
		return Math.floor(v);

	/**
		Returns the natural logarithm of the input.
	**/
	public static inline function log(v:Float):Float
		return Math.log(v);

	/**
		Raises the base to the specified exponent.
	**/
	public static inline function pow(v:Float, exp:Float):Float
		return Math.pow(v, exp);

	/**
		Returns a pseudorandom unit value from Haxe Math.
	**/
	public static inline function random():Float
		return Math.random();

	/**
		Rounds to the nearest integer using Haxe Math rounding.
	**/
	public static inline function round(v:Float):Int
		return Math.round(v);

	/**
		Returns the sine of the angle in radians.
	**/
	public static inline function sin(radians:Float):Float
		return Math.sin(radians);

	/**
		Returns the nonnegative square root.
	**/
	public static inline function sqrt(v:Float):Float
		return Math.sqrt(v);

	/**
		Returns the tangent of an angle in radians.
	**/
	public static inline function tan(radians:Float):Float
		return Math.tan(radians);

	/**
		Rounds downward toward negative infinity, retaining a floating-point result.
	**/
	public static inline function ffloor(v:Float):Float
		return floor(v);

	/**
		Rounds upward toward positive infinity, retaining a floating-point result.
	**/
	public static inline function fceil(v:Float):Float
		return ceil(v);

	/**
		Rounds to the nearest integral value, retaining a floating-point result.
	**/
	public static inline function fround(v:Float):Float
		return round(v);

	/**
		Returns true for a numeric value other than NaN or positive or negative infinity.
	**/
	public static inline function isFinite(f:Float):Bool
		return Math.isFinite(f);

	/**
		Tests whether the floating-point input is NaN.
	**/
	public static inline function isNaN(f:Float):Bool
		return Math.isNaN(f);

	//-----------------------------------------------------------------------------------------
	// Std.hx compatibility, extensions for boolean
	//-----------------------------------------------------------------------------------------

	/**
		Parses a numeric prefix using Std.parseFloat. If unavailable, returns NaN.
	**/
	public static function parseFloat(s:String):Float
		return Std.parseFloat(s);

	/**
		Parses an integer prefix using Std.parseInt and exposes the result as a Float.
	**/
	public static function parseInt(s:String):Float
		return Std.parseInt(s);

	/**
		Trims and lowercases the string. Returns true for true and false for false. Unrecognized strings return false on static targets and null on dynamic targets.
	**/
	public static function parseBool(s:String):Bool {
		s = StringTools.trim(s).toLowerCase();
		if (s == "true") return true;
		#if static
		return false;
		#else
		if (s == "false") return false;
		return null; // Also works when "null" is given :)
		#end
	}
}

/**
	Numeric conversion type accepting Int, UInt, and Float values.
**/
abstract Number(Dynamic) from Float from Int from UInt to Float to Int to UInt {}
