package vision.algorithms;

using vision.tools.ImageTools;

import vision.ds.specifics.GaussianKernelSize;
import vision.ds.Color;
import vision.ds.Image;

class Laplace {
    
    public static function convolveWithLaplacianOperator(image:Image, positive:Bool):Image {
		var edgeColors:Image = new Image(image.width, image.height);

		inline function grayAt(x:Int, y:Int):Int {
			var color = image.getSafePixel(x, y);
			return color.grayscale(#if vision_better_grayscale false #else true #end, true).red;
		}

		for (i in 0...image.width) {
			for (j in 0...image.height) {
				// get the red value of the grayed pixel
				// we can "trust" .red since the value should be similar across the channels
                var sign = positive ? 1 : -1;
				final pos01 = grayAt(i - 1, j) * sign;
				final pos10 = grayAt(i, j - 1) * sign;
				final pos11 = grayAt(i, j) * -4 * sign;
				final pos12 = grayAt(i, j + 1) * sign;
				final pos21 = grayAt(i + 1, j) * sign;
                final gray = Std.int((pos01 + pos10 + pos11 + pos12 + pos21) / 5);
				edgeColors.setPixel(i, j, Color.fromRGBA(gray, gray, gray));
			}
		}

		return edgeColors;
	}

    public static function laplacianOfGaussian(image:Image, kernelSize:GaussianKernelSize, sigma:Float, threshold:Float, positive:Bool):Image {
        var returned = new Image(image.width, image.height);
        var blurred = Vision.gaussianBlur(image.clone().removeView(), sigma, kernelSize);
        var imageToProcess:Image;
        imageToProcess = convolveWithLaplacianOperator(blurred, positive);
        imageToProcess.forEachPixel((x, y, color) -> {
            if (color.red > threshold) {
                returned.setPixel(x, y, 0xFFFFFFFF);
            }
        });
        return returned;
    }

}