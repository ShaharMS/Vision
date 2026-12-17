package vision.algorithms;

import vision.ds.Image;
import haxe.ds.Vector;

/**
	Estimates local contrast by subtracting opposite diagonal samples around a center pixel. The two diagonal differences measure changes along perpendicular directions. This implementation uses the four corners of a centered 3 × 3 neighborhood.
**/
class RobertsCross {

    /**
        Returns a grayscale response at the source dimensions. For each pixel,
        combine the two signed derivatives by taking the square root of the sum of
        their squares. Truncate each magnitude to an integer, then scale the largest
        magnitude in the image to 255. If all magnitudes are zero, return the initial
        blank output.
    **/
    public static function convolveWithRobertsCross(image:Image):Image {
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
				final lowerLeft = grayAt(i - 1, j + 1);
				final upperRight = grayAt(i + 1, j - 1);
				final lowerRight = grayAt(i + 1, j + 1);

				final descendingDiagonalDifference = ((1 * upperLeft) + (0 * lowerLeft)) + ((0 * upperRight) + (-1 * lowerRight));
				final ascendingDiagonalDifference = ((0 * upperLeft) + (1 * lowerLeft)) + ((-1 * upperRight) + (0 * lowerRight));

				final gradientMagnitude = Math.sqrt((descendingDiagonalDifference * descendingDiagonalDifference) + (ascendingDiagonalDifference * ascendingDiagonalDifference));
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
}
