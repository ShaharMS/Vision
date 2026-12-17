package vision.algorithms;

using vision.tools.ImageTools;

import vision.ds.specifics.GaussianKernelSize;
import vision.ds.Color;
import vision.ds.Image;

/**
	Measures the second spatial derivative of grayscale intensity. The
	four-neighbor Laplacian compares the center with its immediate neighbors.
	Uniform regions give a zero response. Smoothing first reduces the response
	to isolated noise before thresholding.
**/
class Laplace {
    
    /**
        Computes the signed four-neighbor response, divides by five, and converts it to a grayscale color. Set positive to use a center weight of -4, or clear it to reverse every sign.
    **/
    public static function convolveWithLaplacianOperator(image:Image, positive:Bool):Image {
		var edgeColors:Image = new Image(image.width, image.height);

		/**
			Reads clamped grayscale intensity using the configured grayscale weighting and truncation.
		**/
		inline function grayAt(x:Int, y:Int):Int {
			var color = image.getSafePixel(x, y);
			return color.grayscale(#if vision_better_grayscale false #else true #end, true).red;
		}

		for (i in 0...image.width) {
			for (j in 0...image.height) {
				// get the red value of the grayed pixel
				// we can "trust" .red since the value should be similar across the channels
                var sign = positive ? 1 : -1;
				final leftResponse = grayAt(i - 1, j) * sign;
				final upperResponse = grayAt(i, j - 1) * sign;
				final centerResponse = grayAt(i, j) * -4 * sign;
				final lowerResponse = grayAt(i, j + 1) * sign;
				final rightResponse = grayAt(i + 1, j) * sign;
                final gray = Std.int((leftResponse + upperResponse + centerResponse + lowerResponse + rightResponse) / 5);
				edgeColors.setPixel(i, j, Color.fromRGBA(gray, gray, gray));
			}
		}

		return edgeColors;
	}

    /**
        Blurs the full input, applies the chosen Laplacian sign, and marks pixels white when the encoded red response strictly exceeds the threshold.
    **/
    public static function laplacianOfGaussian(image:Image, kernelSize:GaussianKernelSize, sigma:Float, threshold:Float, positive:Bool):Image {
        var edgeMask = new Image(image.width, image.height);
        var blurred = Vision.gaussianBlur(image.clone().removeView(), sigma, kernelSize);
        var laplacianResponse:Image;
        laplacianResponse = convolveWithLaplacianOperator(blurred, positive);
        laplacianResponse.forEachPixel((x, y, color) -> {
            if (color.red > threshold) {
                edgeMask.setPixel(x, y, 0xFFFFFFFF);
            }
        });
        return edgeMask;
    }

}