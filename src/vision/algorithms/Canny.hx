package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;

using vision.tools.MathTools;

/**
	Runs the stages of this library's Canny-style edge detector. Convert color
	to intensity, blur to reduce noise, estimate contrast with a gradient filter,
	thin the response, then promote certain weaker responses that touch a strong
	one. The stages expose intermediate images for inspection or independent use.
**/
class Canny {
	
	/**
		Converts the input to grayscale so later stages compare intensity instead of separate color channels.
	**/
	public static function grayscale(image:Image):Image {
		return Vision.grayscale(image);
	}

	/**
		Smooths the input before differentiation. Size is the Gaussian window width in pixels and sigma controls the spread of its weights.
	**/
	public static function applyGaussian(image:Image, size:Int, sigma:Float):Image {
		return Gauss.fastBlur(image, size, sigma);
	}

	/**
		Produces a normalized grayscale map of contrast strength using the library Sobel operator.
	**/
	public static function applySobelFilters(image:Image):Image {
		return Vision.sobelEdgeDiffOperator(image);
	}

	/**
		Compares each response to opposite neighbors in its 3 × 3 window.
		Each directional check overwrites that pixel. In this implementation the final
		top-left to bottom-right comparison therefore determines the returned value.
		A response must strictly exceed both neighbors on that diagonal to survive.
	**/
	public static function nonMaxSuppression(image:Image):Image {
		final filtered = new Image(image.width, image.height);

		for (x in 0...image.width) {
			for (y in 0...image.height) {
				var neighborhood = getNeighbors(3, x, y, image);
				if (neighborhood[1][1] > neighborhood[0][1] && neighborhood[1][1] > neighborhood[2][1])
					filtered.setPixel(x, y, neighborhood[1][1]);
				else
					filtered.setPixel(x, y, 0);

				if (neighborhood[1][1] > neighborhood[0][2] && neighborhood[1][1] > neighborhood[2][0])
					filtered.setPixel(x, y, neighborhood[1][1]);
				else
					filtered.setPixel(x, y, 0);

				if (neighborhood[1][1] > neighborhood[1][0] && neighborhood[1][1] > neighborhood[1][2])
					filtered.setPixel(x, y, neighborhood[1][1]);
				else
					filtered.setPixel(x, y, 0);

				if (neighborhood[1][1] > neighborhood[0][0] && neighborhood[1][1] > neighborhood[2][2])
					filtered.setPixel(x, y, neighborhood[1][1]);
				else
					filtered.setPixel(x, y, 0);
			}
		}

		return filtered;
	}

	/**
		Starts from responses whose normalized red channel exceeds highThreshold.
		Candidates between lowThreshold and highThreshold, inclusive, can be promoted
		to white from a strong pixel. Traversal stops at the image border and inspects
		the upper-left 2 × 2 portion of each 3 × 3 neighborhood. A final pass clears
		every response that does not exceed the high threshold. Use thresholds between
		zero and one with the low threshold no greater than the high threshold.
	**/
	public static function applyHysteresis(image:Image, highThreshold:Float, lowThreshold:Float):Image {
		final copy = image.clone();
		/**
			Tests whether the normalized response exceeds the high cutoff.
		**/
		inline function isStrong(edge:Color) return edge.redFloat > highThreshold;
		/**
			Tests whether the response lies in the inclusive weak-edge interval.
		**/
		inline function isCandidate(edge:Color) return edge.redFloat <= highThreshold && edge.redFloat >= lowThreshold;

		/**
			Promotes neighboring candidates from this strong interior pixel, then recursively follows the promoted pixels.
		**/
		function traverseEdge(x, y) {
			if (x == 0 || y == 0 || x == image.width - 1 || y == image.height - 1)
				return;
			if (isStrong(copy.getPixel(x, y))) {
				final neighbors = getNeighbors(3, x, y, copy);
				for (i in 0...2) {
					for (j in 0...2) {
						if (isCandidate(neighbors[i][j])) {
							copy.setPixel(x - 1 + i, y - 1 + j, Color.WHITE);
							traverseEdge(x - 1 + i, y - 1 + j);
						}
					}
				}
			}
		}

		for (x in 0...image.width) {
			for (y in 0...image.height) {
				traverseEdge(x, y);
			}
		}
		// second iteration, remove weak pixels.
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				if (!isStrong(copy.getPixel(x, y)))
					copy.setPixel(x, y, 0);
			}
		}

		return copy;
	}

	/**
		Collects a clamped neighborhood in column-major order, with the first index selecting the horizontal offset.
	**/
	static function getNeighbors(kernelSize:Int, x:Int, y:Int, image:Image):Array<Array<Color>> {
		var neighbors:Array<Array<Color>> = [];
		for (i in 0...kernelSize + 1)
			neighbors[i] = [];
		final radius = Std.int((kernelSize - 1) / 2);

		for (X in -radius...radius + 1) {
			for (Y in -radius...radius + 1) {
				neighbors[X + radius].push(image.getSafePixel(x + X, y + Y));
			}
		}
		return neighbors;
	}
}
