package tests.support;

import utest.Assert;
import vision.ds.ByteArray;

/**
	Order-sensitive comparisons for arrays, nested arrays, and packed bytes.
**/
class CollectionAssertions {
	/**
		Checks array lengths and compares each corresponding element.
	**/
	public static function values<T>(expected:Array<T>, actual:Array<T>):Void {
		Assert.equals(expected.length, actual.length);
		for (index in 0...expected.length) {
			Assert.equals(expected[index], actual[index]);
		}
	}

	/**
		Compares one-dimensional arrays in order.
	**/
	public static function equalsArray<T>(expected:Array<T>, actual:Array<T>):Void {
		values(expected, actual);
	}

	/**
		Checks the row count and compares each corresponding row in order.
	**/
	public static function nestedValues<T>(expected:Array<Array<T>>, actual:Array<Array<T>>):Void {
		Assert.equals(expected.length, actual.length);
		for (index in 0...expected.length) {
			values(expected[index], actual[index]);
		}
	}

	/**
		Compares ordered rows of a two-dimensional array.
	**/
	public static function equalsNestedArray<T>(expected:Array<Array<T>>, actual:Array<Array<T>>):Void {
		nestedValues(expected, actual);
	}

	/**
		Compares the actual bytes against expected unsigned channel values.
	**/
	public static function bytes(expected:Array<Int>, actual:ByteArray):Void {
		values(expected, actual.toArray());
	}

	/**
		Compares a ByteArray with the expected sequence of byte values.
	**/
	public static function equalsByteArray(expected:Array<Int>, actual:ByteArray):Void {
		bytes(expected, actual);
	}
}