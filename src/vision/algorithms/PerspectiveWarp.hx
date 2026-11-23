package vision.algorithms;

import vision.ds.Matrix2D;
import vision.ds.Point2D;
import vision.exceptions.InvalidWarpPoints;

using vision.tools.MathTools;

/**
	Computes a homography from four matched points. A homography maps one plane
	to another and includes a coordinate-dependent division, which allows a rectangle
	to appear as a tilted quadrilateral. With the final matrix coefficient fixed at
	one, four point pairs supply eight equations for the remaining eight coefficients.
**/
class PerspectiveWarp {

	/**
		Returns a 3 × 3 mapping from destination coordinates back to source coordinates.
		For each output pixel, multiply its homogeneous coordinate (x, y, 1) by the
		matrix and divide the first two components by the third to find the sample point.
		Provide four corresponding points in matching order. Missing arrays or an incorrect
		point count raise InvalidWarpPoints, or return the identity under vision_quiet.
	**/
	public static function generateMatrix(destinationPoints:Array<Point2D>, sourcePoints:Array<Point2D>):Matrix2D {
		if (destinationPoints == null || sourcePoints == null) {
			#if vision_quiet
			return Matrix2D.identity(3);
			#else
			throw new InvalidWarpPoints();
			#end
		}
		if (sourcePoints.length != 4 || destinationPoints.length != 4) {
			#if vision_quiet
			return Matrix2D.identity(3);
			#else
			throw new InvalidWarpPoints();
			#end
		}

		var homography = new Matrix2D(3, 3);
		var coefficients = new Matrix2D(8, 8);
		coefficients.fill(0);
		var sourceCoordinates = [for (_ in 0...8) 0.];

		// Each point pair contributes a horizontal and a vertical constraint.
		for (row in 0...4) {
			coefficients.set(0, row, destinationPoints[row].x);
			coefficients.set(3, row + 4, destinationPoints[row].x);
			coefficients.set(1, row, destinationPoints[row].y);
			coefficients.set(4, row + 4, destinationPoints[row].y);
			coefficients.set(2, row, 1);
			coefficients.set(5, row + 4, 1);
			coefficients.set(6, row, -destinationPoints[row].x * sourcePoints[row].x);
			coefficients.set(7, row, -destinationPoints[row].y * sourcePoints[row].x);
			coefficients.set(6, row + 4, -destinationPoints[row].x * sourcePoints[row].y);
			coefficients.set(7, row + 4, -destinationPoints[row].y * sourcePoints[row].y);
			sourceCoordinates[row] = sourcePoints[row].x;
			sourceCoordinates[row + 4] = sourcePoints[row].y;

		}

		var solution = Cramer.solveVariablesFor(coefficients, sourceCoordinates);
		solution[8] = 1.;

		for (row in 0...3) {
			homography.set(0, row, solution[row * 3]);
			homography.set(1, row, solution[row * 3 + 1]);
			homography.set(2, row, solution[row * 3 + 2]);
		}

		return homography;
	}
}