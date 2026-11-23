package vision.algorithms;

import vision.ds.Image;
import vision.ds.Color;
import vision.exceptions.InvalidCarveSize;

/**
	Content-aware shrinking using Avidan and Shamir's minimum-energy seams (2007).
	Recomputes RGB gradient energy after each removal, finds a globally cheapest
	8-connected seam by dynamic programming, then copies the surviving pixels.
	Horizontal removal uses the same algorithm on a transposed image.
**/
class SeamCarving {
	/**
		Returns a new image reduced to the requested width and height. Removes
		vertical seams first. Then transposes the intermediate image to remove horizontal
		seams with the same routine. Requested dimensions must be positive and cannot
		exceed the source dimensions.
	**/
	public static function compute(image:Image, width:Int, height:Int):Image {
		if (width < 1 || height < 1 || width > image.width || height > image.height) {
			throw new InvalidCarveSize();
		}
		var result = image.clone();
		while (result.width > width) result = removeVertical(result);
		if (result.height > height) {
			result = transpose(result);
			while (result.width > height) result = removeVertical(result);
			result = transpose(result);
		}
		return result;
	}

	/**
		Swaps the pixel axes so the vertical seam solver can also remove horizontal seams.
	**/
	static function transpose(image:Image):Image {
		var result = new Image(image.height, image.width);
		for (y in 0...image.height) for (x in 0...image.width) result.setPixel(y, x, image.getPixel(x, y));
		return result;
	}

	// RGB L1 central differences, clamped at the image borders. Alpha is preserved
	// verbatim when copying survivors but does not influence seam energy.
	/**
		Measures RGB contrast as the sum of absolute channel differences. Alpha is copied with surviving pixels and does not affect energy.
	**/
	static inline function difference(a:Color, b:Color):Float {
		return Math.abs(a.red - b.red) + Math.abs(a.green - b.green) + Math.abs(a.blue - b.blue);
	}

	/**
		Removes one low-energy path from top to bottom. Each pixel stores the
		cheapest accumulated predecessorCost through one of its three predecessors. After finding
		the least costly endpoint, follow predecessor columns back to the top and
		copy each row while skipping its seam pixel. Ties favor the leftmost path.
	**/
	static function removeVertical(image:Image):Image {
		var width = image.width;
		var height = image.height;
		var predecessorColumns = new Array<Int>();
		var previousRowCosts = new Array<Float>();
		for (y in 0...height) {
			var currentRowCosts = new Array<Float>();
			for (x in 0...width) {
				var energy = difference(image.getPixel(x > 0 ? x - 1 : x, y), image.getPixel(x + 1 < width ? x + 1 : x, y))
					+ difference(image.getPixel(x, y > 0 ? y - 1 : y), image.getPixel(x, y + 1 < height ? y + 1 : y));
				var predecessorColumn = x;
				var predecessorCost = 0.;
				if (y > 0) {
					// Equal costs select the leftmost predecessor and endpoint.
					predecessorColumn = x > 0 ? x - 1 : x;
					predecessorCost = previousRowCosts[predecessorColumn];
					var lastCandidateColumn = x + 1 < width ? x + 1 : x;
					for (candidate in (predecessorColumn + 1)...(lastCandidateColumn + 1)) {
						if (previousRowCosts[candidate] < predecessorCost) {
							predecessorColumn = candidate;
							predecessorCost = previousRowCosts[candidate];
						}
					}
				}
				predecessorColumns.push(predecessorColumn);
				currentRowCosts.push(energy + predecessorCost);
			}
			previousRowCosts = currentRowCosts;
		}
		var seam = new Array<Int>();
		var endpoint = 0;
		for (x in 1...width) if (previousRowCosts[x] < previousRowCosts[endpoint]) endpoint = x;
		var row = height;
		while (row > 0) {
			row--;
			seam[row] = endpoint;
			endpoint = predecessorColumns[row * width + endpoint];
		}
		var result = new Image(width - 1, height);
		for (y in 0...height) for (x in 0...(width - 1)) {
			result.setPixel(x, y, image.getPixel(x < seam[y] ? x : x + 1, y));
		}
		return result;
	}
}
