package vision.ds;

import vision.tools.MathTools;

/**
	A 2D point represented by 2, 16-bit integers.

	An abstract over a 32-bit `Int`, with its first 16 bits representing
	the x value, and the other bits representing the y value

	**Attention - this is a pass-by-value type**
**/
abstract Int16Point2D(Int) {
	/**
		The `x` position of this `Int16Point2D`
	**/
	public var x(get, set):Int;

	/**
		The `y` position of this `Int16Point2D`
	**/
	public var y(get, set):Int;

	/** Packs each coordinate into a signed 16-bit field. **/
	public inline function new(x:Int = 0, y:Int = 0) {
		this = ((x & 0x7FFF) - (x >> 31) * 32767) | (((y & 0x7FFF) - ((y >> 31) * 32767)) << 16);
	}

	inline function get_x() {
		return (this & 0xFFFF) - ((this & 0xFFFF) >> 15) * 65535;
	}
	inline function set_x(x:Int):Int {
		x &= 0xFFFF;
		this = (this & 0xFFFF0000) | x;
		return x;
	}

	inline function get_y() {
		return (this >> 16 & 0xFFFF) - ((this >> 16 & 0xFFFF) >> 15) * 65535;
	}

	inline function set_y(y:Int):Int {
		y &= 0xFFFF;
		this = (this & 0xFFFF) | (y << 16);
		return y;
	}

	/**
	    Returns a string representation of this `Int16Point2D`
	**/
	public inline function toString():String {
		return '($x, $y)';
	}

	/** Copies the decoded coordinates into a floating-point point. **/
	@:to public inline function toPoint2D():Point2D {
		return new Point2D(x, y);
	}

	/** Converts the decoded coordinates through IntPoint2D to the declared Point2D result. **/
	@:to public inline function toIntPoint2D():Point2D {
		return new IntPoint2D(x, y);
	}

	/** Returns the packed 32-bit coordinate bits. **/
	@:to public inline function toInt():Int {
		return this;
	}
}
