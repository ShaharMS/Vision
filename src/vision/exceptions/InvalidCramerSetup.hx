package vision.exceptions;

import vision.ds.Matrix2D;

/**
	Reports that coefficient dimensions do not match the right-hand-side vector.
**/
class InvalidCramerSetup extends VisionException {
    /**
        Records the coefficient dimensions and the number of constants supplied.
    **/
    public function new(coefficients:Matrix2D, solutions:Array<Float>) {
        super('Coefficients\' size must match solutions\' length (coefficients: ${coefficients.rows}x${coefficients.columns}, solutions: ${solutions.length})', 'Invalid Cramer Setup');
    }
    
}