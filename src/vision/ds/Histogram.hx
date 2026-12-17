package vision.ds;

import haxe.ds.IntMap;

/**
	Tracks counts indexed by nonnegative integer values. Each index is a bin,
	and incrementing a bin records another occurrence of that value. Summing the
	bin counts gives the total. The median treats positive counts as repeated
	samples in sorted order and selects the upper middle sample.
**/
class Histogram {
	var underlying:Array<Null<Int>>;

	/**
		The amount of items in this `Histogram`
	**/
	public var length(get, null):Int = 0;

	/**
		The upper median of the positive bin counts. For an even sample count, returns the higher of the two middle values.
	**/
	public var median(get, null):Int;

	/**
		Creates a new, empty `Histogram`
	**/
	public function new() {
		underlying = [];
	}

	/**
		Increments the value at `cell`.
	**/
	public function increment(cell:Int):Histogram {
		underlying[cell] != null ? underlying[cell]++ : underlying[cell] = 1;
		return cast this;
	}

	/**
		Decrements the value at `cell`.
	**/
	public function decrement(cell:Int):Histogram {
		underlying[cell] != null ? underlying[cell]-- : underlying[cell] = -1;
		return cast this;
	}

	/**
		Expands occupied bins in ascending order and returns the value at floor(sampleCount / 2). Query after adding at least one sample.
	**/
	function get_median():Int {
		var orderedSamples = [];
		for (binIndex in 0...underlying.length) {
			if (underlying[binIndex] == null) continue
			else {
				for (_ in 0...underlying[binIndex]) orderedSamples.push(binIndex);
			}
		}
		final offset = orderedSamples.length % 2;
		return orderedSamples[Std.int((orderedSamples.length - offset) / 2)];
	}

	/**
		Returns the sum of all assigned bin counts, including negative counts created by decrementing empty bins.
	**/
	function get_length():Int {
		var total = 0;
		for (count in underlying) {
			if (count != null) total += count;
		}
		return total;
	}
}
