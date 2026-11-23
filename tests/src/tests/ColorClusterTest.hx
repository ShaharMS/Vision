package tests;

import tests.support.CollectionAssertions;
import tests.support.ColorAssertions;
import utest.Assert;
import vision.ds.Color;
import vision.ds.specifics.ColorCluster;

/**
	Storage of centroid and member colors in a clustering result.
**/
@:access(vision.ds.specifics.ColorCluster)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class ColorClusterTest extends utest.Test {
	/**
		Creates the centroid and member fixture.
	**/
	function createCluster():ColorCluster {
		return new ColorCluster(Color.fromRGBA(51, 102, 153, 255), [Color.RED, Color.GREEN]);
	}

	@:visionTestId("vision.ds.specifics.ColorCluster.new#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_new__default() {
		var result = createCluster();
		ColorAssertions.equalsColor(Color.fromRGBA(51, 102, 153, 255), result.centroid);
		CollectionAssertions.values([Color.RED, Color.GREEN], result.items);
	}

	@:visionTestId("vision.ds.specifics.ColorCluster.centroid#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_centroid__default() {
		ColorAssertions.equalsColor(Color.fromRGBA(51, 102, 153, 255), createCluster().centroid);
	}

	@:visionTestId("vision.ds.specifics.ColorCluster.items#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_items__default() {
		CollectionAssertions.values([Color.RED, Color.GREEN], createCluster().items);
	}
}
