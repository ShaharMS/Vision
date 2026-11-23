package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import haxe.ds.Vector;

using vision.tools.MathTools;

/**
	Measures changes across opposite sides of a 3 × 3 neighborhood. The thresholded Prewitt variant weights each sample on a side equally. The magnitude variant in this library uses weights 1, 2, 1 for the side samples.
**/
class Perwitt {
	/**
		Returns a grayscale response at the source dimensions. For each pixel,
		combine the two signed derivatives by taking the square root of the sum of
		their squares. Truncate each magnitude to an integer, then scale the largest
		magnitude in the image to 255. If all magnitudes are zero, return the initial
		blank output.
	**/
	public static function convolveWithPerwittOperator(image:Image):Image {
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

				final verticalDifference = ((-1 * upperLeft) + (0 * leftCenter) + (1 * lowerLeft)) + ((-2 * upperCenter) + (0 * center) + (2 * lowerCenter)) + ((-1 * upperRight) + (0 * rightCenter) + (1 * lowerRight));
				final horizontalDifference = ((-1 * upperLeft) + (-2 * leftCenter) + (-1 * lowerLeft)) + ((0 * upperCenter) + (0 * center) + (0 * lowerCenter)) + ((1 * upperRight) + (2 * rightCenter) + (1 * lowerRight));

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
		Reads a clamped square neighborhood in column-major order.
	**/
	static function getNeighbors(kernelSize:Int, x:Int, y:Int, image:Image):Array<Array<Color>> {
		var neighbors:Array<Array<Color>> = [];
		for (i in 0...kernelSize + 1)
			neighbors[i] = [];
		final roundedDown = Std.int((kernelSize - 1) / 2);

		for (X in -roundedDown...roundedDown + 1) {
			for (Y in -roundedDown...roundedDown + 1) {
				neighbors[X + roundedDown].push(image.getSafePixel(x + X, y + Y));
			}
		}
		return neighbors;
	}

	// If you came here for the explanation of the algorithm, Congrats! learning is fun :D

	/**
		Marks a pixel white when either absolute directional derivative strictly exceeds the threshold in raw filter units. Uses equal weights along each side of the 3 × 3 window.
	**/
	public static function detectEdges(image:Image, threshold:Float):Image {
		var edges = new Image(image.width, image.height, Color.fromRGBA(0, 0, 0));
		var blackAndWhite = Vision.grayscale(image.clone());
		for (x in 0...blackAndWhite.width) {
			for (y in 0...blackAndWhite.height) {
				var neighbors = [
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
				final horizontalResponse = neighbors[0].red * -1
					+ neighbors[3].red * -1 + neighbors[6].red * -1 + neighbors[2].red * 1 + neighbors[5].red * 1 + neighbors[8].red * 1;
				if (Math.abs(horizontalResponse) > threshold) {
					edges.setPixel(x, y, Color.fromRGBA(255, 255, 255));
					continue;
				}
				final verticalResponse = neighbors[0].red * -1
					+ neighbors[1].red * -1 + neighbors[2].red * -1 + neighbors[6].red * 1 + neighbors[7].red * 1 + neighbors[8].red * 1;
				if (Math.abs(verticalResponse) > threshold) {
					edges.setPixel(x, y, Color.fromRGBA(255, 255, 255));
					continue;
				}
			}
		}
		return edges;
	}
}
