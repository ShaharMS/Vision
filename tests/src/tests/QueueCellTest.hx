package tests;

import utest.Assert;
import vision.ds.QueueCell;

/**
	Queue cell value and neighboring links.
**/
@:access(vision.ds.QueueCell)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class QueueCellTest extends utest.Test {
	/**
		Creates the linked cell inspected by the cell tests.
	**/
	function createCell():QueueCell<Int> {
		return new QueueCell<Int>(1, new QueueCell<Int>(2, null, null), new QueueCell<Int>(0, null, null));
	}

	@:visionTestId("vision.ds.QueueCell.previous#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_previous__default() {
		Assert.equals(0, createCell().previous.value);
	}

	@:visionTestId("vision.ds.QueueCell.value#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_value__default() {
		Assert.equals(1, createCell().value);
	}

	@:visionTestId("vision.ds.QueueCell.next#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_next__default() {
		Assert.equals(2, createCell().next.value);
	}

	@:visionTestId("vision.ds.QueueCell.getValue#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getValue__default() {
		Assert.equals(1, createCell().getValue());
	}
}
