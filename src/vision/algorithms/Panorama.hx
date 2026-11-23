package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import vision.ds.IntPoint2D;
import vision.ds.Matrix2D;
import vision.ds.Point2D;
import vision.ds.specifics.HarrisCornerOptions;
import vision.exceptions.PanoramaError;

/**
	A detected image point and its normalized neighborhood used for feature matching.
**/
private typedef Feature = {
	final point:IntPoint2D;
	final patch:Array<Float>;
}

/**
	Corresponding feature points in two adjacent images.
**/
private typedef Match = {
	final source:IntPoint2D;
	final target:IntPoint2D;
}

/**
	Joins images supplied in overlap order. Detect corners, compare normalized
	brightness patches, and keep mutually consistent matches between neighbors.
	Random four-point fits estimate a perspective transform while rejecting
	outliers. Compose the transforms into the first image's coordinate space,
	then weight overlapping pixels by opacity and distance from image edges.
**/
class Panorama {
	static inline var PATCH_RADIUS = 4;

	/**
		Returns a panorama from nonempty, ordered overlapping images. A single input is cloned. Raises PanoramaError if a neighboring pair cannot be aligned or output bounds cannot be rendered.
	**/
	public static function stitch(images:Array<Image>):Image {
		if (images.length == 0) throw new PanoramaError("Provide at least one panorama image.");
		for (image in images)
			if (image.width == 0 || image.height == 0)
				throw new PanoramaError("Panorama images must have positive dimensions.");
		if (images.length == 1) return images[0].clone();

		final transforms:Array<Matrix2D> = [Matrix2D.identity(3)];
		var previous = describe(images[0]);
		for (i in 1...images.length) {
			final current = describe(images[i]);
			final transform = estimate(match(current, previous));
			if (transform == null)
				throw new PanoramaError('Could not align images ${i - 1} and ${i}.');
			transforms.push(Matrix2D.multiplyMatrices(transforms[i - 1], transform));
			previous = current;
		}
		return blend(images, transforms);
	}

	/**
		Detects corners and builds normalized local intensity patches for comparison.
	**/
	static function describe(image:Image):Array<Feature> {
		final options = new HarrisCornerOptions();
		options.borderMargin = PATCH_RADIUS;
		options.minimumDistance = 4;
		options.relativeThreshold = 0.0005;
		options.maxCorners = 450;
		final features = [];
		for (point in Harris.detectCorners(image, options)) {
			final patch = [];
			var total = 0.0;
			for (verticalError in -PATCH_RADIUS...PATCH_RADIUS + 1)
				for (horizontalError in -PATCH_RADIUS...PATCH_RADIUS + 1) {
					final color = image.getUnsafePixel(point.x + horizontalError, point.y + verticalError);
					final value = 0.299 * color.red + 0.587 * color.green + 0.114 * color.blue;
					patch.push(value);
					total += value;
				}
			final mean = total / patch.length;
			var energy = 0.0;
			for (i in 0...patch.length) {
				patch[i] -= mean;
				energy += patch[i] * patch[i];
			}
			if (energy < 1e-6) continue;
			final norm = Math.sqrt(energy);
			for (i in 0...patch.length) patch[i] /= norm;
			features.push({point: point, patch: patch});
		}
		return features;
	}

	/**
		Compares a feature against candidate patches by squaredError distance. Returns the best index only when its score is sufficiently below the second-best score.
	**/
	static function nearest(feature:Feature, choices:Array<Feature>):Int {
		var best = -1;
		var first = Math.POSITIVE_INFINITY;
		var second = Math.POSITIVE_INFINITY;
		for (i in 0...choices.length) {
			final patch = choices[i].patch;
			var distance = 0.0;
			for (j in 0...patch.length) {
				final difference = feature.patch[j] - patch[j];
				distance += difference * difference;
			}
			if (distance < first) {
				second = first;
				first = distance;
				best = i;
			} else if (distance < second) {
				second = distance;
			}
		}
		return first < 0.64 * second ? best : -1;
	}

	/**
		Keeps feature pairs only when the best unambiguous match agrees in both directions.
	**/
	static function match(source:Array<Feature>, target:Array<Feature>):Array<Match> {
		final reverse = [for (feature in target) nearest(feature, source)];
		final matches = [];
		for (i in 0...source.length) {
			final j = nearest(source[i], target);
			if (j >= 0 && reverse[j] == i) matches.push({source: source[i].point, target: target[j].point});
		}
		return matches;
	}

	/**
		Tries random four-pair fits and scores them by the number of points mapped within three pixels. Refits the strongest supported model, or returns null if too few matches agree.
	**/
	static function estimate(matches:Array<Match>):Null<Matrix2D> {
		if (matches.length < 6) return null;
		var best:Array<Match> = [];
		var bestError = Math.POSITIVE_INFINITY;
		for (_ in 0...384) {
			final sample = [];
			final chosen = [];
			while (sample.length < 4) {
				final index = Std.random(matches.length);
				if (chosen.contains(index)) continue;
				chosen.push(index);
				sample.push(matches[index]);
			}
			final candidate = fit(sample);
			if (candidate == null) continue;
			final inliers = [];
			var error = 0.0;
			for (pair in matches) {
				final mapped = project(candidate, pair.source.x, pair.source.y);
				final horizontalError = mapped.x - pair.target.x;
				final verticalError = mapped.y - pair.target.y;
				final squaredError = horizontalError * horizontalError + verticalError * verticalError;
				if (!(squaredError <= 9)) continue;
				error += squaredError;
				inliers.push(pair);
			}
			if (inliers.length > best.length || (inliers.length == best.length && error < bestError)) {
				best = inliers;
				bestError = error;
				if (best.length == matches.length && error < 1e-6) break;
			}
		}
		return best.length >= 6 && best.length >= matches.length * 0.25 ? fit(best) : null;
	}

	/**
		Solves the eight free coefficients of a homography using the supplied point pairs. Returns null when elimination finds an unstable pivot.
	**/
	static function fit(matches:Array<Match>):Null<Matrix2D> {
		// Solve the eight projective coefficients with the last coefficient fixed to one.
		final system = [for (_ in 0...8) [for (_ in 0...9) 0.0]];
		for (pair in matches) {
			final sourceX:Float = pair.source.x;
			final sourceY:Float = pair.source.y;
			final targetX:Float = pair.target.x;
			final targetY:Float = pair.target.y;
			final horizontal = [sourceX, sourceY, 1.0, 0.0, 0.0, 0.0, -sourceX * targetX, -sourceY * targetX, targetX];
			final vertical = [0.0, 0.0, 0.0, sourceX, sourceY, 1.0, -sourceX * targetY, -sourceY * targetY, targetY];
			for (row in 0...8)
				for (column in 0...9)
					system[row][column] += horizontal[row] * horizontal[column] + vertical[row] * vertical[column];
		}
		for (column in 0...8) {
			var pivot = column;
			for (row in column + 1...8)
				if (Math.abs(system[row][column]) > Math.abs(system[pivot][column])) pivot = row;
			final divisor = system[pivot][column];
			if (Math.abs(divisor) < 1e-9) return null;
			final current = system[pivot];
			system[pivot] = system[column];
			system[column] = current;
			for (i in column...9) current[i] /= divisor;
			for (row in 0...8) {
				if (row == column) continue;
				final factor = system[row][column];
				for (i in column...9) system[row][i] -= factor * current[i];
			}
		}
		final matrix = new Matrix2D(3, 3, 1);
		for (i in 0...8) matrix.set(i % 3, Std.int(i / 3), system[i][8]);
		return Math.abs(matrix.getDeterminant()) < 1e-9 ? null : matrix;
	}

	/**
		Computes the homogeneous denominator used by the perspective mapping.
	**/
	static inline function depth(matrix:Matrix2D, x:Float, y:Float):Float {
		return matrix.get(0, 2) * x + matrix.get(1, 2) * y + matrix.get(2, 2);
	}

	/**
		Maps a Cartesian point through the homography and divides by its homogeneous denominator.
	**/
	static inline function project(matrix:Matrix2D, x:Float, y:Float):Point2D {
		final denominator = depth(matrix, x, y);
		return new Point2D((matrix.get(0, 0) * x + matrix.get(1, 0) * y + matrix.get(2, 0)) / denominator,
			(matrix.get(0, 1) * x + matrix.get(1, 1) * y + matrix.get(2, 1)) / denominator);
	}

	/**
		Builds a canvas around the projected image corners. Samples each source through its inverse transform and averages contributions with opacity and edge-distance weights.
	**/
	static function blend(images:Array<Image>, transforms:Array<Matrix2D>):Image {
		var left = 0.0;
		var top = 0.0;
		var right = 0.0;
		var bottom = 0.0;
		final inverse = [];
		for (i in 0...images.length) {
			final image = images[i];
			var transform = transforms[i];
			final origin = depth(transform, 0, 0);
			for (y in [0, image.height - 1])
				for (x in [0, image.width - 1]) {
					if (origin * depth(transform, x, y) <= 0)
						throw new PanoramaError("A panorama image crosses the projection horizon.");
					final projectedCorner = project(transform, x, y);
					left = Math.min(left, projectedCorner.x);
					top = Math.min(top, projectedCorner.y);
					right = Math.max(right, projectedCorner.x);
					bottom = Math.max(bottom, projectedCorner.y);
				}
			inverse.push(transform.invert());
		}
		final width = Math.ceil(right - 1e-6) - Math.floor(left + 1e-6) + 1;
		final height = Math.ceil(bottom - 1e-6) - Math.floor(top + 1e-6) + 1;
		if (width <= 0 || height <= 0 || width * 1.0 * height > 64000000)
			throw new PanoramaError("The panorama bounds are too large.");
		final result = new Image(width, height);
		final startX = Math.floor(left + 1e-6);
		final startY = Math.floor(top + 1e-6);
		for (y in 0...height)
			for (x in 0...width) {
				var red = 0.0, green = 0.0, blue = 0.0, alpha = 0.0, coverage = 0.0;
				for (i in 0...images.length) {
					final image = images[i];
					final point = project(inverse[i], x + startX, y + startY);
					final projectedX = point.x, projectedY = point.y;
					if (!(projectedX >= -1e-6 && projectedY >= -1e-6 && projectedX <= image.width - 1 + 1e-6 && projectedY <= image.height - 1 + 1e-6)) continue;
					final sampleX = Math.max(0, Math.min(projectedX, image.width - 1));
					final sampleY = Math.max(0, Math.min(projectedY, image.height - 1));
					final color = image.getFloatingPixel(sampleX, sampleY);
					final weight = 1 + Math.min(24, Math.min(Math.min(sampleX, image.width - 1 - sampleX), Math.min(sampleY, image.height - 1 - sampleY)));
					final opacity = weight * color.alphaFloat;
					red += color.red * opacity;
					green += color.green * opacity;
					blue += color.blue * opacity;
					alpha += opacity;
					coverage += weight;
				}
				if (alpha > 0)
					result.setUnsafePixel(x, y, Color.fromRGBA(Math.round(red / alpha), Math.round(green / alpha), Math.round(blue / alpha),
						Math.round(alpha * 255 / coverage)));
			}
		return result;
	}
}
