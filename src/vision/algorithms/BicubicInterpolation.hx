package vision.algorithms;

using vision.tools.ImageTools;

import vision.ds.Color;
import vision.ds.Image;
using vision.tools.MathTools;

/**
	Resizes an image with a cubic curve on each axis. Each output pixel samples
	a 4 × 4 source neighborhood. First interpolate across four rows, then interpolate
	those row results vertically. The wider neighborhood produces smoother gradients
	than four-pixel blending and can overshoot at sharp edges.
**/
class BicubicInterpolation {
	/**
		Creates a new image at the requested width and height. Each output coordinate is mapped to a fractional source position and sampled independently.
	**/
	public static function interpolate(image:Image, width:Int, height:Int):Image {
		final resized = new Image(width, height);
		final xMultiplier = image.width / width - 1 / width;
		final yMultiplier = image.height / height - 1 / height;
		resized.forEachPixel((x, y, c) -> {
			final color = sample(image, x * xMultiplier, y * yMultiplier);
			resized.setPixel(x, y, color);
		});
		return resized;
	}

	/**
		Evaluates the two-axis cubic blend for each RGBA channel. Border reads repeat edge pixels, and final channel values are clamped to the byte range.
	**/
	static inline function sample(image:Image, x:Float, y:Float):Color {
		if (!image.hasPixel(Math.ceil(x), Math.ceil(y)) || !image.hasPixel(Math.floor(x), Math.floor(y))) {
			x = x.boundFloat(0, image.width - 1);
			y = y.boundFloat(0, image.height - 1);
		}
		final baseX = Std.int(Math.floor(x));
		final baseY = Std.int(Math.floor(y));
		final horizontalFraction = x - baseX;
		final verticalFraction = y - baseY;

		/**
			Evaluates the Catmull–Rom cubic between the two middle samples. The outer samples determine the slopes, and fraction measures progress from the second sample to the third.
		**/
		inline function cubic(previousSample:Float, startSample:Float, endSample:Float, nextSample:Float, fraction:Float):Float {
			var cubicCoefficient = -0.5 * previousSample + 1.5 * startSample - 1.5 * endSample + 0.5 * nextSample;
			var quadraticCoefficient = previousSample - 2.5 * startSample + 2 * endSample - 0.5 * nextSample;
			var linearCoefficient = -0.5 * previousSample + 0.5 * endSample;
			var constantCoefficient = startSample;
			return ((cubicCoefficient * fraction + quadraticCoefficient) * fraction + linearCoefficient) * fraction + constantCoefficient;
		}

		/**
			Reads one channel from a clamped source pixel at the given offset from the base sample.
		**/
		inline function channelAt(columnOffset:Int, rowOffset:Int, getter:Color->Int):Float {
			return getter(image.getSafePixel(baseX + columnOffset, baseY + rowOffset));
		}

		/**
			Blends four horizontal results vertically, then clamps and truncates the result to an eight-bit channel.
		**/
		inline function sampleChannel(getter:Color->Int):Int {
			var row0 = cubic(
				channelAt(-1, -1, getter),
				channelAt(0, -1, getter),
				channelAt(1, -1, getter),
				channelAt(2, -1, getter),
				horizontalFraction
			);
			var row1 = cubic(
				channelAt(-1, 0, getter),
				channelAt(0, 0, getter),
				channelAt(1, 0, getter),
				channelAt(2, 0, getter),
				horizontalFraction
			);
			var row2 = cubic(
				channelAt(-1, 1, getter),
				channelAt(0, 1, getter),
				channelAt(1, 1, getter),
				channelAt(2, 1, getter),
				horizontalFraction
			);
			var row3 = cubic(
				channelAt(-1, 2, getter),
				channelAt(0, 2, getter),
				channelAt(1, 2, getter),
				channelAt(2, 2, getter),
				horizontalFraction
			);
			var value = cubic(row0, row1, row2, row3, verticalFraction);
			return Std.int(value.boundFloat(0, 255));
		}

		return Color.fromRGBA(
			sampleChannel(c -> c.red),
			sampleChannel(c -> c.green),
			sampleChannel(c -> c.blue),
			sampleChannel(c -> c.alpha)
		);
	}
}
