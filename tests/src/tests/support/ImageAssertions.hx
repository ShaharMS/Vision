package tests.support;

import utest.Assert;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageView;

/**
	Dimension, pixel, color and selection-bound checks for image tests.
**/
class ImageAssertions {
	/**
		Asserts the image width and height independently.
	**/
	public static function hasDimensions(image:Image, width:Int, height:Int):Void {
		Assert.equals(width, image.width);
		Assert.equals(height, image.height);
	}

	/**
		Checks all four channels of one pixel at the given coordinate.
	**/
	public static function pixelEquals(image:Image, x:Int, y:Int, expected:Color):Void {
		colorEquals(expected, image.getPixel(x, y));
	}

	/**
		Checks each channel of one pixel within the supplied byte tolerance.
	**/
	public static function pixelApproxEquals(image:Image, x:Int, y:Int, expected:Color, tolerance:Int = 1):Void {
		colorApproxEquals(expected, image.getPixel(x, y), tolerance);
	}

	/**
		Checks the dimensions and every corresponding pixel.
	**/
	public static function imagesEqual(expected:Image, actual:Image):Void {
		hasDimensions(actual, expected.width, expected.height);
		for (y in 0...expected.height) {
			for (x in 0...expected.width) {
				pixelEquals(actual, x, y, expected.getPixel(x, y));
			}
		}
	}

	/**
		Asserts equality for red, green, blue and alpha independently.
	**/
	public static function colorEquals(expected:Color, actual:Color):Void {
		Assert.equals(expected.alpha, actual.alpha);
		Assert.equals(expected.red, actual.red);
		Assert.equals(expected.green, actual.green);
		Assert.equals(expected.blue, actual.blue);
	}

	/**
		Allows each channel to differ by at most the given number of byte levels.
	**/
	public static function colorApproxEquals(expected:Color, actual:Color, tolerance:Int = 1):Void {
		channelApproxEquals(expected.alpha, actual.alpha, tolerance);
		channelApproxEquals(expected.red, actual.red, tolerance);
		channelApproxEquals(expected.green, actual.green, tolerance);
		channelApproxEquals(expected.blue, actual.blue, tolerance);
	}

	/**
		Checks null selection state and the four bounds of a pair of views. Shape membership is outside this assertion.
	**/
	public static function viewEquals(expected:Null<ImageView>, actual:Null<ImageView>):Void {
		if (expected == null || actual == null) {
			Assert.equals(expected, actual);
			return;
		}
		Assert.equals(expected.x, actual.x);
		Assert.equals(expected.y, actual.y);
		Assert.equals(expected.width, actual.width);
		Assert.equals(expected.height, actual.height);
	}

	/**
		Checks an image against expected packed-color rows.
	**/
	public static function matrixEquals(expected:Array<Array<Int>>, image:Image):Void {
		hasDimensions(image, expected[0].length, expected.length);
		for (y in 0...expected.length) {
			for (x in 0...expected[y].length) {
				pixelEquals(image, x, y, expected[y][x]);
			}
		}
	}

	/**
		Checks the absolute difference between two channel bytes.
	**/
	static function channelApproxEquals(expected:Int, actual:Int, tolerance:Int):Void {
		Assert.isTrue(Math.abs(expected - actual) <= tolerance);
	}
}