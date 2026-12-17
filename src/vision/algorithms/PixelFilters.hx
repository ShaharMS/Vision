package vision.algorithms;

import haxe.Int32;
import vision.ds.Color;
import vision.ds.Point2D;
import vision.ds.specifics.CrtDirection;
import vision.ds.specifics.CrtOptions;
import vision.ds.specifics.GradeOptions;
import vision.ds.specifics.GrainOptions;
import vision.exceptions.VisionError;

/** Validated parameters owned by a recorded command. **/
@:noCompletion
enum PixelFilter {
	Crt(direction:CrtDirection, spacing:Float, strength:Float);
	Grain(amount:Float, size:Float, seed:Int);
	Grade(red:Array<Float>, green:Array<Float>, blue:Array<Float>, saturation:Float, strength:Float);
}

/** Compiles point filters at recording time and evaluates them in image coordinates. **/
@:noCompletion
class PixelFilters {
	public static function crt(options:CrtOptions):PixelFilter {
		if (options == null) options = {};
		if (options.direction == null || !Math.isFinite(options.spacing) || options.spacing < 2)
			throw new VisionError("Expected a direction and spacing of at least two pixels.", "CRT");
		unit(options.strength, "CRT strength");
		return Crt(options.direction, options.spacing, options.strength);
	}

	public static function grain(options:GrainOptions):PixelFilter {
		if (options == null) options = {};
		if (!Math.isFinite(options.size) || options.size < 1)
			throw new VisionError("Grain size must be at least one pixel.", "Grain");
		unit(options.amount, "Grain amount");
		return Grain(options.amount, options.size, options.seed);
	}

	public static function grade(options:GradeOptions):PixelFilter {
		if (options == null || !Math.isFinite(options.saturation) || options.saturation < 0)
			throw new VisionError("Expected grade options with nonnegative saturation.", "Grade");
		unit(options.strength, "Grade strength");
		for (points in [options.curve, options.redCurve, options.greenCurve, options.blueCurve]) {
			if (points == null) continue;
			var last = -1.0;
			if (points.length < 2) throw new VisionError("A curve needs at least two points.", "Grade");
			for (point in points) {
				if (point == null || point.x <= last)
					throw new VisionError("Curve inputs must increase strictly.", "Grade");
				unit(point.x, "Curve input");
				unit(point.y, "Curve output");
				last = point.x;
			}
		}
		final master = [for (i in 0...256) sample(options.curve, i / 255)];
		function table(points:Array<Point2D>) return [for (value in master) sample(points, value)];
		return Grade(table(options.redCurve), table(options.greenCurve), table(options.blueCurve), options.saturation, options.strength);
	}

	static function unit(value:Float, label:String):Void {
		if (!Math.isFinite(value) || value < 0 || value > 1)
			throw new VisionError(label + " must be between zero and one.", "Pixel filter");
	}

	static function sample(points:Array<Point2D>, x:Float):Float {
		if (points == null) return x;
		var left = points[0];
		if (x <= left.x) return left.y;
		for (i in 1...points.length) {
			final right = points[i];
			if (x <= right.x) return mix(left.y, right.y, (x - left.x) / (right.x - left.x));
			left = right;
		}
		return left.y;
	}

	static inline function mix(a:Float, b:Float, t:Float):Float return a + (b - a) * t;

	// Int32 multiplication wraps on every target, including JavaScript.
	static inline function noise(x:Int32, y:Int32, seed:Int32):Float {
		var n:Int32 = (x * 0x1f123bb5) ^ (y * 0x5f356495) ^ (seed * 0x9e3779b9);
		n = (n ^ (n >>> 16)) * 0x7feb352d;
		n = (n ^ (n >>> 15)) * 0x846ca68b;
		return ((n ^ (n >>> 16)) >>> 8) / 8388607.5 - 1;
	}

	static inline function smooth(t:Float):Float return t * t * (3 - 2 * t);

	static function texture(x:Float, y:Float, seed:Int):Float {
		final i = Math.floor(x), j = Math.floor(y);
		final u = smooth(x - i), v = smooth(y - j);
		return mix(mix(noise(i, j, seed), noise(i + 1, j, seed), u),
			mix(noise(i, j + 1, seed), noise(i + 1, j + 1, seed), u), v);
	}

	static inline function line(position:Int, spacing:Float):Float {
		return 0.5 + 0.5 * Math.cos(2 * Math.PI * position / spacing);
	}

	static inline function clamp(value:Float):Float return Math.max(0, Math.min(1, value));
	static inline function byte(value:Float):Int return Math.round(255 * clamp(value));

	/** Evaluates one selected pixel and preserves its original alpha. **/
	public static function apply(filter:PixelFilter, x:Int, y:Int, pixel:Color):Color {
		var r = pixel.redFloat, g = pixel.greenFloat, b = pixel.blueFloat;
		switch filter {
			case Crt(direction, spacing, strength):
				final lines = switch direction {
					case Horizontal: line(y, spacing);
					case Vertical: line(x, spacing);
					case Both: Math.max(line(x, spacing), line(y, spacing));
				};
				final factor = 1 - strength * lines;
				r *= factor;
				g *= factor;
				b *= factor;
			case Grain(amount, size, seed):
				final luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
				final delta = amount * 4 * luma * (1 - luma) * texture(x / size, y / size, seed);
				r += delta;
				g += delta;
				b += delta;
			case Grade(red, green, blue, saturation, strength):
				final rr = red[pixel.red], gg = green[pixel.green], bb = blue[pixel.blue];
				final luma = 0.2126 * rr + 0.7152 * gg + 0.0722 * bb;
				r = mix(r, clamp(mix(luma, rr, saturation)), strength);
				g = mix(g, clamp(mix(luma, gg, saturation)), strength);
				b = mix(b, clamp(mix(luma, bb, saturation)), strength);
		}
		return Color.fromRGBA(byte(r), byte(g), byte(b), pixel.alpha);
	}
}
