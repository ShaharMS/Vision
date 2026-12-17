package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import haxe.ds.Vector;

using vision.tools.MathTools;

/**
	Estimates brightness changes with horizontal and vertical 3 × 3 derivative grids. This implementation uses weights 3 and 10, the Scharr-style coefficients. A flat patch sums to zero because positive and negative weights balance.
**/
class Sobel {
	/**
		Returns a grayscale response at the source dimensions. For each pixel,
		combine the two signed derivatives by taking the square root of the sum of
		their squares. Truncate each magnitude to an integer, then scale the largest
		magnitude in the image to 255. If all magnitudes are zero, return the initial
		blank output.
	**/
	public static function convolveWithSobelOperator(image:Image):Image {
		var edgeColors:Image = new Image(image.width, image.height);
		var maxGradient = 0;
		var gradients = new Vector<Int>(image.width * image.height);

		/**
			Reads clamped source intensity, using the configured grayscale weighting and truncation.
		**/
		inline function grayAt(x:Int, y:Int):Int {
			var color = image.getSafePixel(x, y);
			return color.grayscale(#if vision_better_grayscale false #else true #end, true).red;
		}

		for (i in 0...image.width) {
			for (j in 0...image.height) {
				final upperLeft = grayAt(i - 1, j - 1);
				final leftCenter = grayAt(i - 1, j);
				final lowerLeft = grayAt(i - 1, j + 1);
				final upperCenter = grayAt(i, j - 1);
				final center = grayAt(i, j);
				final lowerCenter = grayAt(i, j + 1);
				final upperRight = grayAt(i + 1, j - 1);
				final rightCenter = grayAt(i + 1, j);
				final lowerRight = grayAt(i + 1, j + 1);

				final verticalDifference = ((-3 * upperLeft) + (0 * leftCenter) + (3 * lowerLeft)) + ((-10 * upperCenter) + (0 * center) + (10 * lowerCenter)) + ((-3 * upperRight) + (0 * rightCenter) + (3 * lowerRight));
				final horizontalDifference = ((-3 * upperLeft) + (-10 * leftCenter) + (-3 * lowerLeft)) + ((0 * upperCenter) + (0 * center) + (0 * lowerCenter)) + ((3 * upperRight) + (10 * rightCenter) + (3 * lowerRight));

				final gradientMagnitude = Math.sqrt((verticalDifference * verticalDifference) + (horizontalDifference * horizontalDifference));
				final gradient = Std.int(gradientMagnitude);
				gradients[j * image.width + i] = gradient;
				if (gradient > maxGradient) maxGradient = gradient;
			}
		}

		if (maxGradient <= 0) return edgeColors;

		for (i in 0...image.width) {
			for (j in 0...image.height) {
				final gradient = gradients[j * image.width + i];
				final intensity:Int = Std.int(gradient * (255 / maxGradient));
				edgeColors.setPixel(i, j, 0xff000000 | (intensity << 16) | (intensity << 8) | intensity);
			}
		}

		return edgeColors;
	}

	/**
		Marks a pixel white if either absolute directional derivative exceeds
		threshold in raw filter units. A second pass checks black mask pixels for
		pairs of opposite source pixels with red equal to 255, moves a white response
		to the center, and clears the corresponding neighbors in the output.
	**/
	public static function detectEdges(image:Image, threshold:Float):Image {
		final edges = new Image(image.width, image.height, Color.fromRGBA(0, 0, 0));
		final blackAndWhite = Vision.grayscale(image.clone());
		for (x in 0...blackAndWhite.width) {
			for (y in 0...blackAndWhite.height) {
				final neighbors = [
					blackAndWhite.getSafePixel(x - 1, y - 1),
					blackAndWhite.getSafePixel(x, y - 1),
					blackAndWhite.getSafePixel(x + 1, y - 1),
					blackAndWhite.getSafePixel(x - 1, y),
					blackAndWhite.getSafePixel(x, y),
					blackAndWhite.getSafePixel(x + 1, y),
					blackAndWhite.getSafePixel(x - 1, y + 1),
					blackAndWhite.getSafePixel(x, y + 1),
					blackAndWhite.getSafePixel(x + 1, y + 1)
				];
				final horizontalResponse = neighbors[0].red * -3
					+ neighbors[3].red * -10 + neighbors[6].red * -3 + neighbors[2].red * 3 + neighbors[5].red * 10 + neighbors[8].red * 3;
				if (Math.abs(horizontalResponse) > threshold) {
					edges.setPixel(x, y, Color.fromRGBA(255, 255, 255));
					continue;
				}
				final verticalResponse = neighbors[0].red * -3
					+ neighbors[1].red * -10 + neighbors[2].red * -3 + neighbors[6].red * 3 + neighbors[7].red * 10 + neighbors[8].red * 3;
				if (Math.abs(verticalResponse) > threshold) {
					edges.setPixel(x, y, Color.fromRGBA(255, 255, 255));
					continue;
				}
			}
		}

		var intermediate = edges.clone();

		for (x in 0...intermediate.width) {
			for (y in 0...intermediate.height) {
				if (edges.getSafePixel(x, y).red == 0) {
					var candidate = false, X = false, Y = false;
					if (image.getSafePixel(x + 1, y).red == 255 && image.getSafePixel(x - 1, y).red == 255) {
						candidate = true;
						X = true;
					}
					if (image.getSafePixel(x, y + 1).red == 255 && image.getSafePixel(x, y - 1).red == 255) {
						candidate = true;
						Y = true;
					}

					if (candidate) {
						intermediate.setPixel(x, y, Color.fromRGBA(255, 255, 255));
						if (X) {
							if (intermediate.hasPixel(x + 1, y)) intermediate.setPixel(x + 1, y, Color.fromRGBA(0, 0, 0));
							if (intermediate.hasPixel(x - 1, y)) intermediate.setPixel(x - 1, y, Color.fromRGBA(0, 0, 0));
						}
						if (Y) {
							if (intermediate.hasPixel(x, y + 1)) intermediate.setPixel(x, y + 1, Color.fromRGBA(0, 0, 0));
							if (intermediate.hasPixel(x, y - 1)) intermediate.setPixel(x, y - 1, Color.fromRGBA(0, 0, 0));
						}
					}
				}
			}
		}

		return intermediate;
	}
}
