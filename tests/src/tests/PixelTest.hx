package tests;

import utest.Assert;
import tests.support.ColorAssertions;
import vision.ds.Color;
import vision.ds.Pixel;

/**
	Pixel column, row and packed color fields.
**/
@:access(vision.ds.Pixel)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class PixelTest extends utest.Test {
	/**
		Creates the coordinate and packed-color fixture.
	**/
	function createPixel():Pixel {
		return new Pixel(1, 2, 0xFF336699);
	}

	@:visionTestId("vision.ds.Pixel.x#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_x__default() {
		Assert.equals(1, createPixel().x);
	}

	@:visionTestId("vision.ds.Pixel.y#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_y__default() {
		Assert.equals(2, createPixel().y);
	}

	@:visionTestId("vision.ds.Pixel.color#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_color__default() {
		ColorAssertions.equalsColor(0xFF336699, createPixel().color);
	}
}
