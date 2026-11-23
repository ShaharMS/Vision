package vision.algorithms;

using vision.tools.ImageTools;

import haxe.ds.Vector;
import vision.ds.Color;
import vision.ds.Array2D;
import vision.ds.Image;

/**
	Smooths similar colors while preserving strong boundaries. Each neighbor
	gets a spatial Gaussian weight based on distance and a second weight based
	on RGB difference. Multiplying the two weights makes nearby, similar colors
	matter most. The second Gaussian is precomputed as a lookup table.
**/
class BilateralFilter {
	/**
		Filters selected pixels in place and returns the supplied image.
		Distance sigma controls neighborhood size in pixels. Intensity sigma controls
		how much RGB difference reduces a neighbor's weight. Both should be positive.
		The window is clipped at image edges. Previously written pixels can contribute
		to later neighborhoods because reads and writes use the same image.
	**/
	public static function filter(image:Image, distanceSigma:Float, intensitySigma:Float):Image {
		var gaussianKernelMatrix:Array2D<Float>;
		var intensityVector:Vector<Float>;

		// Using 3σ rule for filter radius - basically, a kernel radius larger than 3σ computes unnecessary pixels.
		var kernelSize:Int = cast Math.floor(6 * distanceSigma) + 1;
		if (kernelSize % 2 == 0) kernelSize++;
		gaussianKernelMatrix = Gauss.create2DKernelOfSize(kernelSize, distanceSigma);

		/*
			Precalculate the intensity vector for performance reasons.
			Repeated testing shows this method is consistently about 4x faster

			The intensity vector is used to get the intensity needed to calculate the weight of each pixel. We get the wanted intensity by plugging in the difference as the index.
			We know there can only be 442 values since filter measure intensity difference as:

				sqrt((red2 - red1)^2 + (green2 - green1)^2 + (blue2 - blue1)^2)

			If we try to get the maximum out of that equation, we need each channel of `2` to be maxed out (255), and each channel of `1` to be 0:

				sqrt((255 - 0)^2 + (255 - 0)^2 + (255 - 0)^2)

			Solving that equation and rounding upwards gives as 442, and since the difference is always a positive integer, 
			there are exactly 442 possibilities for the `difference` value.
		 */

		intensityVector = new Vector(442);
		for (i in 0...intensityVector.length) intensityVector[i] = Math.exp(-((i) / (2 * intensitySigma * intensitySigma)));

		/*
			A *way* faster, but slightly imprecise way to compute intensity difference.
		 */
		/**
			Returns the truncated Euclidean RGB distance used to index the intensity weight table.
		**/
		inline function getIntensityDifferenceForVectorPosition(firstColor:Color, secondColor:Color):Int {
			final redDifference = (secondColor.red) - (firstColor.red);
			final greenDifference = (secondColor.green) - (firstColor.green);
			final blueDifference = (secondColor.blue) - (firstColor.blue);

			return Std.int(Math.sqrt(redDifference * redDifference + greenDifference * greenDifference + blueDifference * blueDifference));
		}

		image.forEachPixelInView((x, y, color) -> {
			var weightedRed = 0.,
				weightedGreen = 0.,
				weightedBlue = 0.,
				totalWeight = 0.,
				kernelPositionWeight = 0.;

			// needed to transform the kernelSize into something a for loop can work with
			final halfKernelSize = Math.floor(kernelSize / 2);
			// SAFETY: x and y are within the bounds of the image
			final kernelCenterIntensity = image.getUnsafePixel(x, y);

			for (i in x - halfKernelSize...x + halfKernelSize) {
				for (j in y - halfKernelSize...y + halfKernelSize) {
					if (i >= 0 && j >= 0 && i < image.width && j < image.height) {
						// SAFETY: (i, j) is inside the bounds of the image, as checked above
						final kernelPositionIntensity = image.getUnsafePixel(i, j);

						// calculate weight of current kernel position.
						kernelPositionWeight = gaussianKernelMatrix.get(x - i + halfKernelSize, y - j + halfKernelSize) * intensityVector[
							getIntensityDifferenceForVectorPosition(kernelCenterIntensity, kernelPositionIntensity)
						];

						// process each color component separately.
						weightedRed += kernelPositionWeight * kernelPositionIntensity.red;
						weightedGreen += kernelPositionWeight * kernelPositionIntensity.green;
						weightedBlue += kernelPositionWeight * kernelPositionIntensity.blue;
						totalWeight += kernelPositionWeight;
					}
				}
			}

			// normalization by division and color construction, all inline :p
			image.setPixel(
				x,
				y,
				Color.fromRGBA(
					(Std.int(Math.round(weightedRed / totalWeight)) & 0xFF),
					(Std.int(Math.round(weightedGreen / totalWeight)) & 0xFF),
					(Std.int(Math.round(weightedBlue / totalWeight)) & 0xFF)
				)
			);
		});

		// cleanup
		intensitySigma = distanceSigma = kernelSize = 0;
		intensityVector = null;
		gaussianKernelMatrix = null;

		return image;
	}
}
