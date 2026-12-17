package vision.algorithms;

import vision.tools.MathTools;
import vision.ds.Int16Point2D;
import vision.ds.Line2D;
import vision.ds.Image;
import vision.ds.IntPoint2D;

/**
	Traces candidate lines through bright pixels and combines nearby segments.
	The tracing routine follows local neighbors in a preferred direction from a
	seed point. Coverage uses a discrete line walk and penalizes gaps, and the
	correction routine joins endpoints that are close and similarly oriented.
**/
class SimpleLineDetector {
	public static var image:Image;

	/**
		Follows pixels with red equal to 255 from a nonzero seed. The preferred directions control the signs of the search offsets. Returns null when the seed is invalid or the resulting length does not strictly exceed minLineLength.
	**/
	public static function findLineFromPoint(image:Image, point:Int16Point2D, minLineLength:Float, preferTTB:Bool = false, preferRTL:Bool = false):Line2D {
		final startX = point.x, startY = point.y;
		final verticalOffsets = preferTTB ? [0, 1, 2] : [0, -1, -2];
		final horizontalOffsets = preferRTL ? [0, -1, -2] : [0, 1, 2];
		if (!image.hasPixel(point.x, point.y) || image.getPixel(point.x, point.y) == 0) return null;

		// now, were going to start looking for points around the point to find the entire line.
		var previousPoint:Null<Int16Point2D> = null;
		var earlierPoint:Null<Int16Point2D> = null;
		/**
			Searches the next local offsets and recursively continues from an accepted bright pixel.
		**/
		function expand() {
			for (X in horizontalOffsets) {
				for (Y in verticalOffsets) {
					if (X == 0 && Y == 0 || !image.hasPixel(point.x + X, point.y + Y)) continue;
					if (image.getPixel(point.x + X, point.y + Y).red == 255) {
						point.x = point.x + X;
						point.y = point.y + Y;

						// used to prevent infinite recursion
						if (previousPoint == null) {
							previousPoint = p(point.x, point.y);
						} else {
							earlierPoint = p(previousPoint.x, previousPoint.y);
							previousPoint = p(point.x, point.y);
						}
						if ((if (preferTTB) Y else X) == 0) {
							if ((point.x == previousPoint.x && point.y == previousPoint.y) || (point.x == earlierPoint.x && point.y == earlierPoint.y)) {
								return;
							}
						}
						expand();
					}
				}
			}
		}
		expand();
		var line = new Line2D({x: startX, y: startY}, point);

		if (line.length > minLineLength) {
			return line;
		}
		return null;
	}

	/**
		Walks the rasterized line and counts pixels with red equal to 255. Subtracts the gap penalty before dividing by the total sample count and multiplying by 100. A null line returns zero.
	**/
	public static function lineCoveragePercentage(image:Image, line:Line2D):Float {
		var coveredPixels = 0, totalPixels = 0;
		if (line == null) return 0;
		final startPoint = IntPoint2D.fromPoint2D(line.start);
		final endPoint = IntPoint2D.fromPoint2D(line.end);
		var x1 = startPoint.x, y1 = startPoint.y, x2 = endPoint.x, y2 = endPoint.y;
		var horizontalDistance = Math.abs(x2 - x1);
		var verticalDistance = Math.abs(y2 - y1);
		var horizontalStep = (x1 < x2) ? 1 : -1;
		var verticalStep = (y1 < y2) ? 1 : -1;
		var lineError = horizontalDistance - verticalDistance;
		// were going to check for the longest gap using an array of integers
		// each time a gap is getting longer, we'll set the array at the index of the
		// current length of the gap to 1
		// then, the max length should be the length of the array
		var gapChecker:Array<Int> = [];
		var currentGap = 1;
		while (true) {
			if (image.hasPixel(x1, y1)) {
				if (image.getPixel(Std.int(x1), Std.int(y1)).red == 255) {
					coveredPixels++;
					currentGap = 0;
				} else {
					gapChecker[currentGap] = 1;
					currentGap++;
				}
			}
			totalPixels++;
			if (x1 == x2 && y1 == y2) break;
			var doubledError = 2 * lineError;
			if (doubledError > -verticalDistance) {
				lineError -= verticalDistance;
				x1 += horizontalStep;
			}
			if (doubledError < horizontalDistance) {
				lineError += horizontalDistance;
				y1 += verticalStep;
			}
		}
		return (coveredPixels /*The biggest gap */ - gapChecker.length) / totalPixels * 100;
	}

	/**
		Removes shorter intersecting segments with similar angles, then joins similar segments at close endpoints. Distance is in pixels and degError is in degrees. The initial elimination pass can modify the supplied array.
	**/
	public static function correctLines(lines:Array<Line2D>, distanceThreshold:Float = 3, degError:Float = 7):Array<Line2D> {
		var filteredLines:Array<Line2D> = [];

		// Were going to use a series of filters:

		// First: intersection + degrees: if A intersects B, is only `degError` degrees acuter/obtuser, and is shorter than B, its removed.

		for (i in 0...lines.length) {
			var longer = lines[i];
			if (longer == null) continue;

			for (j in 0...lines.length) {
				if (i == j) continue;
				var candidate = lines[j];
				if (candidate == null) continue;
				if (candidate.intersect(longer) == null) continue;
				if (Math.abs(candidate.degrees - longer.degrees) > degError) continue;
				if (candidate.length <= longer.length) { 
					lines[j] = null;
				} else {
					lines[i] = new Line2D(candidate.start.copy(), candidate.end.copy());
					lines[j] = null;
				}
			}
		}

		lines = lines.filter(l -> l != null);


		// Second: folowing lines: if A's end/start is close to B's start/end, and A is only `degError` degrees acuter/obtuser than B, A and B should be combined.
		for (i in 0...lines.length) {
			var base = lines[i];
			if (base == null) continue;

			for (j in 0...lines.length) {
				if (i == j) continue;
				var candidate = lines[j];
				if (candidate == null) continue;
				if (Math.abs(candidate.degrees - base.degrees) > degError) continue;
				if (MathTools.distanceBetweenLines2D(base, candidate) > distanceThreshold) continue;
				var baseRight, baseLeft;
				if (base.start.x >= base.end.x) {
					baseRight = base.start;
					baseLeft = base.end;
				} else {
					baseLeft = base.start;
					baseRight = base.end;
				}
				var candidateRight, candidateLeft;
				if (candidate.start.x >= candidate.end.x) {
					candidateRight = candidate.start;
					candidateLeft = candidate.end;
				} else {
					candidateLeft = candidate.start;
					candidateRight = candidate.end;
				}

				if (baseLeft.distanceTo(candidateRight) <= distanceThreshold) {
					lines[i] = new Line2D(baseRight, candidateLeft);
					lines[j] = null;
					continue;
				}
				if (baseRight.distanceTo(candidateLeft) <= distanceThreshold) {
					lines[i] = new Line2D(baseLeft, candidateRight);
					lines[j] = null;
					continue;
				}
			}
		}
		lines = lines.filter(l -> l != null);
		return lines;
	}

	/**
		Constructs a compact integer point for the local trace.
	**/
	static extern inline function p(x:Int = 0, y:Int = 0):Int16Point2D {
		return new Int16Point2D(x, y);
	}

	/**
		Creates the compatibility helper instance. Detection methods are static.
	**/
	public function new(image:Image) {}
}
