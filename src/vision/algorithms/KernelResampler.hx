package vision.algorithms;

using vision.tools.ImageTools;

import vision.ds.Color;
import vision.ds.Image;
using vision.tools.MathTools;

/**
	Shared resize implementation for filters whose weights separate into two axes.
	A one-dimensional kernel maps distance to a weight. Multiply the horizontal and
	vertical weights at each neighbor, sum the weighted channels, then divide by the
	sum of weights to preserve constant colors.
**/
class KernelResampler {
	/**
		Creates a new raster at the requested dimensions. Kernel radius determines how many source samples are considered on each side, and kernel evaluates their weights by distance.
	**/
	public static function resize(image:Image, width:Int, height:Int, kernelRadius:Int, kernel:Float->Float):Image {
		final resized = new Image(width, height);
		final xMultiplier = image.width / width - 1 / width;
		final yMultiplier = image.height / height - 1 / height;
		resized.forEachPixel((x, y, c) -> {
			final color = sample(image, x * xMultiplier, y * yMultiplier, kernelRadius, kernel);
			resized.setPixel(x, y, color);
		});
		return resized;
	}

	/**
		Evaluates the Mitchell–Netravali family of cubic reconstruction kernels.
		The two shape parameters B and C tune the blur and sharpness tradeoff. One
		polynomial applies within one pixel, another from one to two pixels, and
		the weight is zero at distances of two pixels or more.
	**/
	public static function cubicKernel(t:Float, b:Float, c:Float):Float {
		var x = Math.abs(t);
		if (x < 1) {
			return ((12 - 9 * b - 6 * c) * x * x * x + (-18 + 12 * b + 6 * c) * x * x + (6 - 2 * b)) / 6;
		} else if (x < 2) {
			return ((-b - 6 * c) * x * x * x + (6 * b + 30 * c) * x * x + (-12 * b - 48 * c) * x + (8 * b + 24 * c)) / 6;
		}
		return 0;
	}

	/**
		Reconstructs the source color at a fractional coordinate. Reads beyond the
		image repeat edge pixels, and a zero total weight falls back to the base pixel.
		For wider kernels, an exact in-bounds pixel location uses that pixel directly.
	**/
	static function sample(image:Image, x:Float, y:Float, kernelRadius:Int, kernel:Float->Float):Color {
		if (kernelRadius > 1) {
			final roundedX = Math.round(x);
			final roundedY = Math.round(y);
			if (Math.abs(x - roundedX) < 1e-9 && Math.abs(y - roundedY) < 1e-9 && image.hasPixel(roundedX, roundedY)) {
				return image.getPixel(roundedX, roundedY);
			}
		}

		if (!image.hasPixel(Math.ceil(x), Math.ceil(y)) || !image.hasPixel(Math.floor(x), Math.floor(y))) {
			x = x.boundFloat(0, image.width - 1);
			y = y.boundFloat(0, image.height - 1);
		}
		final baseX = Std.int(Math.floor(x));
		final baseY = Std.int(Math.floor(y));

		final startX = baseX - kernelRadius + 1;
		final endX = baseX + kernelRadius;
		final startY = baseY - kernelRadius + 1;
		final endY = baseY + kernelRadius;

		var weightedRed = 0.0;
		var weightedGreen = 0.0;
		var weightedBlue = 0.0;
		var weightedAlpha = 0.0;
		var totalWeight = 0.0;

		for (sampleX in startX...endX + 1) {
			final horizontalWeight = kernel(x - sampleX);
			if (horizontalWeight == 0) continue;
			for (sampleY in startY...endY + 1) {
				final verticalWeight = kernel(y - sampleY);
				if (verticalWeight == 0) continue;
				final weight = horizontalWeight * verticalWeight;
				if (weight == 0) continue;
				final color = image.getSafePixel(sampleX, sampleY);
				weightedRed += color.red * weight;
				weightedGreen += color.green * weight;
				weightedBlue += color.blue * weight;
				weightedAlpha += color.alpha * weight;
				totalWeight += weight;
			}
		}

		if (totalWeight == 0) {
			return image.getSafePixel(baseX, baseY);
		}

		return Color.fromRGBA(
			Std.int((weightedRed / totalWeight).boundFloat(0, 255)),
			Std.int((weightedGreen / totalWeight).boundFloat(0, 255)),
			Std.int((weightedBlue / totalWeight).boundFloat(0, 255)),
			Std.int((weightedAlpha / totalWeight).boundFloat(0, 255))
		);
	}
}
