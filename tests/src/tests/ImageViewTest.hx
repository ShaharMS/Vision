package tests;

import tests.support.ManualFixtures;
import utest.Assert;
import vision.ds.ImageView;

/**
	Bounds and diagnostic text for an elliptical view.
**/
@:access(vision.ds.ImageView)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class ImageViewTest extends utest.Test {
	/**
		Creates an ellipse whose bounding box has distinct position and extent values.
	**/
	function createView():ImageView {
		return ImageView.ellipse(2, 3, 4, 5);
	}

	/** Reads the horizontal origin of the ellipse’s bounding box. **/
	@:visionTestId("vision.ds.ImageView.x#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_x__default() {
		Assert.equals(2, createView().x);
	}

	/** Reads the vertical origin of the ellipse’s bounding box. **/
	@:visionTestId("vision.ds.ImageView.y#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_y__default() {
		Assert.equals(3, createView().y);
	}

	/** Reads the full horizontal extent of the ellipse. **/
	@:visionTestId("vision.ds.ImageView.width#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_width__default() {
		Assert.equals(4, createView().width);
	}

	/** Reads the full vertical extent of the ellipse. **/
	@:visionTestId("vision.ds.ImageView.height#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_height__default() {
		Assert.equals(5, createView().height);
	}

	/** Checks that the diagnostic string lists origin followed by width and height. **/
	@:visionTestId("vision.ds.ImageView.toString#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_toString__default() {
		var instance = createView();
		Assert.equals('ImageView(2, 3, 4, 5)', instance.toString());
	}

}
