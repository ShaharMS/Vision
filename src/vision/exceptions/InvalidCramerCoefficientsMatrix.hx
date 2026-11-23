package vision.exceptions;

import vision.ds.Matrix2D;

/**
	Reports that a linear system was supplied with a nonsquare coefficient matrix.
**/
class InvalidCramerCoefficientsMatrix extends VisionException {
	/**
		Records the dimensions of the offending coefficient matrix.
	**/
	public function new(coefficients:Matrix2D) {
		super('Cramer coefficients matrix must be square (given matrix is ${coefficients.rows}x${coefficients.columns})', "Invalid Cramer Coefficients Matrix");
	}
}