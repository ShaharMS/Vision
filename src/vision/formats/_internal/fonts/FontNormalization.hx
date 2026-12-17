package vision.formats._internal.fonts;

import haxe.io.Bytes;
import vision.formats._internal.fonts.unicode.NormalizationData;
import vision.formats._internal.fonts.unicode.UseSyllables;

/**
	Normalizes script runs using the glyphs that the selected font actually has.
	First splits canonical equivalents when the font can render their parts,
	then orders combining marks by their Unicode class. Recombines pairs when
	the font provides the composite. A leading combining mark stays separate
	so that split vowels can still be reordered during shaping.
**/
@:noCompletion
class FontNormalization {
	/** Produces font-compatible code points in canonical combining order. **/
	public static function normalize(codes:Array<Int>, font:FontData):Array<Int> {
		final decomposed = [];
		for (code in codes) if (!decompose(code, font, decomposed)) decomposed.push(code);

		// Canonical ordering is stable for marks with the same class.
		var start = 0;
		while (start < decomposed.length) {
			if (combiningClass(decomposed[start]) == 0) {
				start++;
				continue;
			}
			var end = start + 1;
			var previous = combiningClass(decomposed[start]);
			var sorted = true;
			while (end < decomposed.length) {
				final current = combiningClass(decomposed[end]);
				if (current == 0) break;
				if (current < previous) sorted = false;
				previous = current;
				end++;
			}
			if (!sorted) {
				final marks = [for (index in start...end) {index: index, rank: combiningClass(decomposed[index])}];
				marks.sort((first, second) -> first.rank == second.rank ? first.index - second.index : first.rank - second.rank);
				final ordered = [for (mark in marks) decomposed[mark.index]];
				for (index in 0...ordered.length) decomposed[start + index] = ordered[index];
			}
			start = end;
		}

		final result:Array<Int> = [];
		var starter = -1;
		var lastClass = 0;
		for (code in decomposed) {
			final rank = combiningClass(code);
			final combined = starter >= 0 && (lastClass == 0 || lastClass < rank) && !UseSyllables.isMark(result[starter])
				? compose(result[starter], code) : 0;
			if (combined != 0 && font.glyph(combined) != 0) {
				result[starter] = combined;
				continue;
			}
			if (rank == 0) starter = result.length;
			lastClass = rank;
			result.push(code);
		}
		return result;
	}

	/** Appends the available canonical decomposition or leaves the destination unchanged. **/
	static function decompose(code:Int, font:FontData, target:Array<Int>):Bool {
		final data = NormalizationData.decompositions;
		final row = search(data, code, false);
		if (row >= 0) {
			final initialLength = target.length;
			final first = scalar(data, row + 3), second = scalar(data, row + 6);
			if (decompose(first, font, target) && (second == 0 || decompose(second, font, target))) return true;
			target.resize(initialLength);
		}
		if (font.glyph(code) == 0) return false;
		target.push(code);
		return true;
	}

	/** Finds a canonical composite by the two source scalars in order. **/
	static function compose(first:Int, second:Int):Int {
		final data = NormalizationData.compositions;
		var lower = 0;
		var upper = Std.int(data.length / 9);
		while (lower < upper) {
			final middle = (lower + upper) >>> 1;
			final row = middle * 9;
			final firstKey = scalar(data, row), secondKey = scalar(data, row + 3);
			if (first < firstKey || (first == firstKey && second < secondKey)) upper = middle;
			else if (first > firstKey || second > secondKey) lower = middle + 1;
			else return scalar(data, row + 6);
		}
		return 0;
	}

	/** Unlisted characters have combining class zero and can start a cluster. **/
	static function combiningClass(code:Int):Int {
		final row = search(NormalizationData.combining, code, true);
		return row < 0 ? 0 : scalar(NormalizationData.combining, row + 6);
	}

	/** Binary searches either sorted scalar records or inclusive ranges. **/
	static function search(data:Bytes, code:Int, ranges:Bool):Int {
		var lower = 0;
		var upper = Std.int(data.length / 9);
		while (lower < upper) {
			final middle = (lower + upper) >>> 1;
			final row = middle * 9;
			if (code < scalar(data, row)) upper = middle;
			else if (code > scalar(data, row + (ranges ? 3 : 0))) lower = middle + 1;
			else return row;
		}
		return -1;
	}

	/** Reads a little-endian 24-bit value from a generated Unicode record. **/
	static inline function scalar(data:Bytes, offset:Int):Int return data.get(offset) | (data.get(offset + 1) << 8) | (data.get(offset + 2) << 16);
}
