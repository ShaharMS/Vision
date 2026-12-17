package vision.algorithms;

import vision.tools.ArrayTools;
import haxe.extern.EitherType;
import haxe.Int64;

/**
	An implementation of radix sort in Haxe, by [Shahar Marcus](https://www.github.com/ShaharMS).

	Radix vs. ArraySort.sort:

	|Radix                                 | ArraySort.sort                |
	|:------------------------------------:|:-----------------------------:|
	|length: 38, time: 0.000s              | length: 38, time: 0.000s      |
	|length: 74, time: 0.000s              | length: 74, time: 0.000s      |
	|length: 146, time: 0.001s             | length: 146, time: 0.001s     |
	|length: 290, time: 0.001s             | length: 290, time: 0.002s     |
	|length: 578, time: 0.003s             | length: 578, time: 0.003s     |
	|length: 1154, time: 0.005s            | length: 1154, time: 0.006s    |
	|length: 2306, time: 0.01s             | length: 2306, time: 0.012s    |
	|length: 4610, time: 0.02s             | length: 4610, time: 0.022s    |
	|length: 9218, time: 0.0591s           | length: 9218, time: 0.048s    |
	|length: 18434, time: 0.0701s          | length: 18434, time: 0.0961s  |
	|length: 36866, time: 0.1614s          | length: 36866, time: 0.1882s  |
	|length: 73730, time: 0.3123s          | length: 73730, time: 0.3856s  |
	|length: 147458, time: 0.5837s         | length: 147458, time: 0.7417s |
	|length: 294914, time: 1.1621s         | length: 294914, time: 1.6143s |
	|length: 589826, time: 2.3471s         | length: 589826, time: 3.0588s |
	|length: 1179650, time: 4.7839s        | length: 1179650, time: 6.1441s|
**/
class Radix {
	/**
		Returns the largest element in the prefix ending before endIndex, or searches the whole array if no end is given.
	**/
	static function getMax<T:EitherType<Int, Int64>>(array:Array<T>, ?endIndex:Int) {
		final limit:Int = endIndex == null ? array.length : endIndex;
		return ArrayTools.max(array.slice(0, limit));
	}

	/**
		Stable counting pass over one decimal digit. The place value is one for units, ten for tens, and so on. Sorts only the prefix before endIndex when supplied.
	**/
	static function countingSort<T:EitherType<Int, Int64>>(array:Array<T>, placeValue:Int, ?endIndex:Int) {
		final limit:Int = endIndex == null ? array.length : endIndex;

		var output:Array<T> = [];
		var i:Int = -1;
		var count = [for (i in 0...10) 0];

		// Store count of occurrences in `count`
		while (++i < limit)
			count[Std.int(array[i] / placeValue) % 10]++;

		i = 0;

		// Change `count[i]` so that `count[i]` now contains
		// actual position of this digit in `output`
		while (++i < 10)
			count[i] += count[i - 1];

		i = limit;
		
		// Build the output array
		while (--i >= 0) {
			output[count[Std.int(array[i] / placeValue) % 10] - 1] = array[i];
			count[Std.int(array[i] / placeValue) % 10]--;
		}

		i = -1;
		// Copy `output` to `array`, so that `array` now
		// contains sorted numbers according to current digit
		while (++i < limit)
			array[i] = output[i];

		return output;
	}

	/**
		Sorts an array of `Int`s / `UInt`s / `Int64` using **Radix Sort**.
	**/
	overload extern public static inline function sort(main:Array<Int>):Array<Int> {

		var negatives = [], positives = [];
		for (i in 0...main.length) {
			if (main[i] < 0)
				negatives.push(-main[i]);
			else
				positives.push(main[i]);
		}

		for (array in [negatives, positives]) {
			// Find the maximum number to know the number of digits
			final max = getMax(array, array.length);
			var placeValue = 1;
	
			// Do counting sort for every digit. Note that
			// instead of passing digit number, placeValue is passed.
			// placeValue is 10^i where i is current digit number
			while (max / placeValue > 0) {
				array = countingSort(array, placeValue, array.length);
				placeValue *= 10;
			}
		}

		negatives.reverse();
		negatives = negatives.map(x -> -x);
		return main = negatives.concat(positives);
	}

	/** Sorts unsigned values by stable decimal counting passes, from units toward higher digits. **/
	overload extern public static inline function sort(main:Array<UInt>):Array<UInt> {
		// Find the maximum number to know the number of digits
		final max = getMax(main, main.length);
		var placeValue = 1;
	
		// Do counting sort for every digit. Note that
		// instead of passing digit number, placeValue is passed.
		// placeValue is 10^i where i is current digit number
		while (max / placeValue > 0) {
			main = countingSort(main, placeValue, main.length);
			placeValue *= 10;
		}

		return main;
	}

	/** Separates signed 64-bit values by sign, sorts their magnitudes by digit, then reverses and restores the negative group. **/
	overload extern public static inline function sort(main:Array<Int64>):Array<Int64> {
		
		var negatives = [], positives = [];
		for (i in 0...main.length) {
			if (main[i] < 0)
				negatives.push(-main[i]);
			else
				positives.push(main[i]);
		}

		for (array in [negatives, positives]) {
			// Find the maximum number to know the number of digits
			final max = getMax(array, array.length);
			var placeValue = 1;
	
			// Do counting sort for every digit. Note that
			// instead of passing digit number, placeValue is passed.
			// placeValue is 10^i where i is current digit number
			while (max / placeValue > 0) {
				array = countingSort(array, placeValue, array.length);
				placeValue *= 10;
			}
		}

		negatives.reverse();
		negatives = negatives.map(x -> -x);
		return main = negatives.concat(positives);
	}
}
