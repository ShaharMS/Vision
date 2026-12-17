package vision.ds;

/**
    A 2D point represented by 2, unsigned, 16-bit integers.

    An abstract over a 32-bit `Int`, with its first 16 bits representing
    the x value, and the other bits representing the y value

    **Attention - this is a pass-by-value type**
**/
@:structInit
abstract UInt16Point2D(Int) {

    /**
		The `x` position of this `UInt16Point2D`
	**/
	public var x(get, set):Int;

	/**
		The `y` position of this `UInt16Point2D`
	**/
	public var y(get, set):Int;

    /** Packs the low 16 bits of each coordinate. Use values from 0 to 65535 to represent them exactly. **/
    public inline function new(x:Int = 0, y:Int = 0) {
        this = (x & 0xFFFF) | ((y & 0xFFFF) << 16);
    }

    inline function get_x() {
        return this & 0xFFFF;   
    }

    inline function set_x(x:Int):Int {
        x &= 0xFFFF;
        this = (this & 0xFFFF0000) | x;
        return x;
    }

    inline function get_y() {
        return this >> 16 & 0xFFFF;   
    }

    inline function set_y(y:Int):Int {
        y &= 0xFFFF;
        this = (this & 0xFFFF) | (y << 16);
        return y;
    }

    /**
        Formats the decoded unsigned coordinates for diagnostics.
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