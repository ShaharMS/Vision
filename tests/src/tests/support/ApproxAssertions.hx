package tests.support;

import utest.Assert;

/**
	Floating-point comparisons with explicit absolute error tolerances.
**/
class ApproxAssertions {
	/**
		Checks that the absolute difference between expected and actual values does not exceed tolerance.
	**/
	public static function equalsFloat(expected:Float, actual:Float, tolerance:Float = 0.0001):Void {
		var delta = Math.abs(expected - actual);
		Assert.isTrue(delta <= tolerance);
	}
}