package vision.algorithms;

using vision.tools.ImageTools;

import vision.ds.Color;
import vision.ds.Image;
import vision.tools.MathTools.*;

/**
	Resizes a raster by blending the four source pixels around each fractional
	coordinate. Interpolate left to right within each neighboring row, then blend
	the two row results by vertical distance. This module also provides a separate
	neighborhood-average operation for filling transparent black pixels.
**/
class BilinearInterpolation {
	/**
		Creates an image of the requested dimensions by mapping output coordinates to the source and sampling with bilinear interpolation.
	**/
	public static function interpolate(image:Image, width:Int, height:Int):Image {
		final resized = new Image(width, height);
		final xMultiplier = image.width / width - 1 / width;
		final yMultiplier = image.height / height - 1 / height;
		resized.forEachPixel((x, y, c) -> {
			final color = image.getFloatingPixel(x * xMultiplier, y * yMultiplier);
			resized.setPixel(x, y, color);			
		});

		return resized;
	}

	/**
		Fills exact transparent black pixels at or below and to the right of the
		given starting coordinate. For each hole, averages RGBA channels of nonzero
		pixels within the inclusive horizontal and vertical radii. Border reads clamp
		to the source edges. All neighborhoods come from the original image, so new
		values do not feed later estimates. Two zero radii return the source directly.
	**/
	public static function interpolateMissingPixels(image:Image, kernelRadiusX:Int, kernelRadiusY:Int, minX:Int, minY:Int):Image {
		
		if (kernelRadiusX == 0 && kernelRadiusY == 0) return image;

		var interpolated = image.clone();
		for (x in minX...image.width) {
			for (y in minY...image.height) {

				if (image.getPixel(x, y) !=  0x00000000) continue;

				var neighborArray = [];
				for (columnOffset in -kernelRadiusX...kernelRadiusX + 1) {
					for (rowOffset in -kernelRadiusY...kernelRadiusY + 1) {
						neighborArray.push(image.getSafePixel(x + columnOffset, y + rowOffset));
					}
				}

				neighborArray = neighborArray.filter(c -> c.toInt() != 0); // Remove empty pixels, we dont take them into account
				var redSum = 0, greenSum = 0, blueSum = 0, alphaSum = 0;
				for (color in neighborArray) {
					redSum += color.red;
					greenSum += color.green;
					blueSum += color.blue;
					alphaSum += color.alpha;
				}

				interpolated.setPixel(x, y, Color.fromRGBA(round(redSum / neighborArray.length), round(greenSum / neighborArray.length), round(blueSum / neighborArray.length), round(alphaSum / neighborArray.length)));
			}
		}

		return interpolated;
	}
}
