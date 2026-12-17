package vision.algorithms;

import vision.ds.Matrix2D;
import vision.exceptions.SingularMatrixError;

/**
	Inverts a square matrix using row operations. Append the identity matrix
	to the input, turn the input half into the identity, and apply every operation
	to both halves. The right half then contains the inverse. Choosing the largest
	available absolute pivot in a column reduces division by tiny values.
**/
class GaussJordan {

	/**
		Returns the inverse of a square matrix. Multiplying the input by the result
		gives the identity up to floating-point error. Raises SingularMatrixError
		when the absolute determinant or a selected pivot is below 1e-12.
	**/
	public static function invert(matrix:Matrix2D):Matrix2D {
		var matrixSize = matrix.height;
		var determinant = matrix.getDeterminant();
		if (Math.abs(determinant) < 1e-12) {
			throw new SingularMatrixError(matrix, 'invert', 'Gauss-Jordan elimination cannot choose a stable pivot from this matrix.');
		}

		// Create the identity matrix
		var identity = Matrix2D.identity(matrixSize);

		// Augment the original matrix with the identity matrix
		var augmentedMatrix = augmentMatrix(matrix, identity);

		// Perform Gauss-Jordan elimination
		for (i in 0...matrixSize) {
			// Find the pivot row
			var pivotRow = i;
			for (j in (i + 1)...matrixSize) {
				if (Math.abs(augmentedMatrix.get(i, j)) > Math.abs(augmentedMatrix.get(i, pivotRow))) {
					pivotRow = j;
				}
			}

			// Check if the matrix is invertible
			if (Math.abs(augmentedMatrix.get(i, pivotRow)) < 1e-12) {
				throw new SingularMatrixError(matrix, 'invert', 'Pivot search produced a near-zero pivot while reducing the matrix.');
			}

			// Swap the pivot row with the current row (if needed)
			if (pivotRow != i) {
				swapRows(augmentedMatrix, i, pivotRow);
			}

			// Scale the pivot row to make the pivot element equal to 1
			var pivot = augmentedMatrix.get(i, i);
			for (j in 0...(2 * matrixSize)) {
				augmentedMatrix.set(j, i, augmentedMatrix.get(j, i) / pivot);
			}

			// Perform row operations to eliminate other elements in the column
			for (j in 0...matrixSize) {
				if (j != i) {
					var factor = augmentedMatrix.get(i, j);
					for (k in 0...(2 * matrixSize)) {
						augmentedMatrix.set(k, j, augmentedMatrix.get(k, j) - factor * augmentedMatrix.get(k, i));
					}
				}
			}
		}

		// Extract the inverted matrix from the augmented matrix
		var invertedMatrix = extractMatrix(augmentedMatrix, matrixSize, [for (l in matrixSize...(2 * matrixSize)) l]);

		return invertedMatrix;
	}

	/**
		Copies two matrices of equal height side by side into an independent matrix.
	**/
	static function augmentMatrix(matrix:Matrix2D, augmentation:Matrix2D):Matrix2D {
		var rows = matrix.height;
		var columnCount = matrix.width + augmentation.width;
		var augmentedMatrix = new Matrix2D(columnCount, rows);

		for (i in 0...rows) {
			for (j in 0...matrix.width) {
				augmentedMatrix.set(j, i, matrix.get(j, i));
			}
			for (j in 0...augmentation.width) {
				augmentedMatrix.set(j + matrix.width, i, augmentation.get(j, i));
			}
		}

		return augmentedMatrix;
	}

	/**
		Exchanges two rows in place, including all columns in both halves of an augmented matrix.
	**/
	static function swapRows(matrix:Matrix2D, row1:Int, row2:Int):Void {
		var columnCount = matrix.width;
		for (j in 0...columnCount) {
			var firstValue = matrix.get(j, row1);
			matrix.set(j, row1, matrix.get(j, row2));
			matrix.set(j, row2, firstValue);
		}
	}

	/**
		Copies the requested columns in their supplied order, using the specified number of leading rows of the matrix.
	**/
	static function extractMatrix(matrix:Matrix2D, rows:Int, columns:Array<Int>):Matrix2D {
		var extractedMatrix = new Matrix2D(columns.length, rows);

		for (i in 0...rows) {
			for (outputColumn in 0...columns.length) {
				var j = columns[outputColumn];
				extractedMatrix.set(outputColumn, i, matrix.get(j, i));
			}
		}

		return extractedMatrix;
	}
}
