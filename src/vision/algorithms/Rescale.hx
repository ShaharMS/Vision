package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import vision.native.portable.CpuImage;
import vision.exceptions.RescaleError;

/**
	Doubles pixel art with the Scale2x rule. Each source pixel becomes four
	output pixels. Opposite neighbors are compared first to identify an edge. At
	an edge, each output corner can take the color shared by its adjacent side
	neighbors. Optional diagonal checks protect junctions of three colors.
**/
class Rescale {
	/**
		Returns a new image with twice the width and height. Set includeCorners to false to use only side neighbors. Raises RescaleError if the result cannot be stored.
	**/
	public static function rescale(image:Image, includeCorners:Bool = true):Image {
		if (!CpuImage.canStorePixels(image.width * 4.0 * image.height)
			|| image.width > 0x3fffffff || image.height > 0x3fffffff)
			throw new RescaleError("The rescaled image is too large.");

		final result = new Image(image.width * 2, image.height * 2);
		for (y in 0...image.height)
			for (x in 0...image.width) {
				final center = image.getUnsafePixel(x, y);
				final above = y == 0 ? center : image.getUnsafePixel(x, y - 1);
				final below = y + 1 == image.height ? center : image.getUnsafePixel(x, y + 1);
				final left = x == 0 ? center : image.getUnsafePixel(x - 1, y);
				final right = x + 1 == image.width ? center : image.getUnsafePixel(x + 1, y);
				final edgesDiffer = above != below && left != right;
				final outputX = x * 2, outputY = y * 2;
				if (edgesDiffer) {
					result.setUnsafePixel(outputX, outputY, choose(center, left, above, includeCorners ? image.getSafePixel(x - 1, y - 1) : center));
					result.setUnsafePixel(outputX + 1, outputY, choose(center, right, above, includeCorners ? image.getSafePixel(x + 1, y - 1) : center));
					result.setUnsafePixel(outputX, outputY + 1, choose(center, left, below, includeCorners ? image.getSafePixel(x - 1, y + 1) : center));
					result.setUnsafePixel(outputX + 1, outputY + 1, choose(center, right, below, includeCorners ? image.getSafePixel(x + 1, y + 1) : center));
				} else {
					result.setUnsafePixel(outputX, outputY, center);
					result.setUnsafePixel(outputX + 1, outputY, center);
					result.setUnsafePixel(outputX, outputY + 1, center);
					result.setUnsafePixel(outputX + 1, outputY + 1, center);
				}
			}
		return result;
	}

	/**
		Picks the matching side color when the diagonal agrees with either the original center or that side color. Otherwise the original center survives.
	**/
	static inline function choose(center:Color, horizontal:Color, vertical:Color, corner:Color):Color {
		if (horizontal != vertical) return center;
		// Keep the center at a three-color junction. The diagonal can veto
		// a proposed change, while the two side neighbors must agree to make it.
		return corner == center || corner == horizontal ? horizontal : center;
	}
}
