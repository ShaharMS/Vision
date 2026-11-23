package vision.ds;

import vision.tools.MathTools;
import vision.ds.Point2D;
import haxe.Int64;

#if (((hl_ver >= version("1.12.0") && !hl_legacy32) || cpp || cs) && !vision_disable_point_alloc_optimization)
/** Allocation-free packed representation. **/
private typedef Impl = haxe.Int64;
#else
/** Fallback for targets that store the two coordinate words in a small object. **/
@:structInit
private class Impl {
	public var high:Int;
	public var low:Int;

	/** Stores horizontal and vertical coordinates in the high and low words, respectively. **/
	public inline function new(x:Int, y:Int) {
		high = x;
		low = y;
	}
}
#end

/**
	A point with two signed 32-bit coordinates. Where supported, the representation packs both coordinates into one Int64 to avoid allocating a point object.
**/
abstract IntPoint2D(Impl) {

	/**
		The `x` position of this `IntPoint2D`
	**/
	public var x(get, set):Int;

	/**
		The `y` position of this `IntPoint2D`
	**/
	public var y(get, set):Int;

	/** Creates a point from signed integer coordinates. **/
	public extern inline function new(x:Int, y:Int) {
		#if (((hl_ver >= version("1.12.0") && !hl_legacy32) || cpp || cs) && !vision_disable_point_alloc_optimization)
		this = Int64.make(x, y);
		#else
		this = new Impl(x, y);
		#end
	}

	inline function get_y() {
		return this.low;
	}

	inline function get_x() {
		return this.high;
	}

	inline function set_y(y:Int):Int {
		#if (((hl_ver >= version("1.12.0") && !hl_legacy32) || cpp || cs) && !vision_disable_point_alloc_optimization)
		this = Int64.make(this.high, y);
		#else
		this.low = y;
		#end
		return y;
	}

	inline function set_x(x:Int):Int {
		#if (((hl_ver >= version("1.12.0") && !hl_legacy32) || cpp || cs) && !vision_disable_point_alloc_optimization)
		this = Int64.make(x, this.low);
		#else
		this.high = x;
		#end
		return x;
	}

	/** Copies the decoded coordinates into a floating-point point. **/
	@:to public inline function toPoint2D():Point2D {
		return new Point2D(x, y);
	}

	/** Converts a floating-point point by truncating both coordinates toward zero. **/
	@:from public static inline function fromPoint2D(point:Point2D):IntPoint2D {
		return new IntPoint2D(Std.int(point.x), Std.int(point.y));
	}

	/**
		Returns a `String` representations of this `IntPoint2D`.
	**/
	public inline function toString():String {
		return '($x, $y)';
	}

	/**
		Returns a new `IntPoint2D` instance, similar to this one.
	**/
	public inline function copy():IntPoint2D {
		return new IntPoint2D(x, y);
	}

	/**
		Returns the Euclidean distance to the other point, using the horizontal and vertical displacements.
	**/
	public inline function distanceTo(point:IntPoint2D):Float {
		return Math.sqrt(Math.pow(x - point.x, 2) + Math.pow(y - point.y, 2));
	}

	
	/**
		Returns the bearing to point in degrees, measured from positive x toward positive y.
	**/
	public inline function degreesTo(point:Point2D):Float {
		return MathTools.degreesFromPointToPoint2D(cast(this, IntPoint2D), point);
	}

	/**
		Returns the bearing to point in radians, using atan2 of vertical and horizontal displacement.
	**/
	public inline function radiansTo(point:Point2D):Float {
		return MathTools.radiansFromPointToPoint2D(cast(this, IntPoint2D), point);
	}
}
