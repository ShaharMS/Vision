package vision.formats._internal.fonts.unicode;

/** USE classes needed for segmentation and glyph reordering. **/
enum abstract UseCategory(Int) from Int to Int {
	var Other = 0;
	var Base = 1;
	var GenericBase = 5;
	var GraphemeJoiner = 6;
	var Halant = 12;
	var NonJoiner = 14;
	var Repha = 18;
	var PreBaseVowel = 22;
	var PreBaseVowelModifier = 23;
	var FinalAbove = 24;
	var MedialPre = 30;
	var VowelAbove = 33;
	var PostBaseVowel = 35;
	var VowelModifierAbove = 37;
	var VowelModifierPost = 39;
	var InvisibleStacker = 44;
	var FinalModifierAbove = 45;
	var FinalModifierPost = 47;
	var HalantVowelModifier = 53;
}

/** Orthographic cluster types emitted by the USE grammar. **/
enum abstract UseSyllableKind(Int) from Int to Int {
	var ViramaTerminated = 0;
	var SakotTerminated = 1;
	var Standard = 2;
	var NumberJoinerTerminated = 3;
	var Numeral = 4;
	var Symbol = 5;
	var Hieroglyph = 6;
	var Broken = 7;
	var NonCluster = 8;
}

/** A range in the original code-point array, with an exclusive end. **/
typedef UseSyllable = {
	final start:Int;
	final end:Int;
	final kind:UseSyllableKind;
}

/**
	Scans orthographic syllables with HarfBuzz 14.0.0's generated USE grammar.
	The table matches character classes. When it recognizes a syllable, it
	may return the last character to the scanner to start a new syllable.
	Ignored characters stay in the original range for OpenType lookups.
	See HARFBUZZ-LICENSE for attribution.
**/
@:noCompletion
class UseSyllables {
	/** Obtains the class of a Unicode scalar used by the USE grammar. **/
	public static function category(code:Int):UseCategory {
		final index = find(UseData.categories, 3, code);
		return index < 0 ? Other : UseData.categories[index + 2];
	}

	/** Identifies Unicode general-category marks, including marks whose combining class is zero. **/
	public static inline function isMark(code:Int):Bool return find(UseData.marks, 2, code) >= 0;

	/**
		Inserts a dotted circle before the last character of a prohibited vowel
		sequence. The circle keeps two adjacent vowels from looking like a single
		different letter. Matching happens before canonical normalization.
	**/
	public static function separateInvalidVowels(codes:Array<Int>):Array<Int> {
		final sequences = UseData.invalidSequences;
		var result:Array<Int> = null;
		var cursor = 0;
		while (cursor + 1 < codes.length) {
			final first = codes[cursor];
			var lower = 0;
			var upper = Std.int(sequences.length / 3);
			while (lower < upper) {
				final middle = (lower + upper) >>> 1;
				if (sequences[middle * 3] < first) lower = middle + 1;
				else upper = middle;
			}
			var row = lower * 3;
			var length = 0;
			while (row < sequences.length && sequences[row] == first) {
				final third = sequences[row + 2];
				if (sequences[row + 1] == codes[cursor + 1]
					&& (third == 0 || (cursor + 2 < codes.length && third == codes[cursor + 2]))) {
					length = third == 0 ? 2 : 3;
					break;
				}
				row += 3;
			}
			if (length == 0) {
				if (result != null) result.push(first);
				cursor++;
				continue;
			}
			if (result == null) result = codes.slice(0, cursor);
			for (index in cursor...cursor + length - 1) result.push(codes[index]);
			result.push(0x25cc);
			result.push(codes[cursor + length - 1]);
			cursor += length;
		}
		if (result == null) return codes;
		if (cursor < codes.length) result.push(codes[cursor]);
		return result;
	}

	/** Returns the complete orthographic partition of a single script run. **/
	public static function scan(codes:Array<Int>):Array<UseSyllable> {
		final clusters:Array<UseSyllable> = [];
		final categories = [for (code in codes) category(code)];
		final active:Array<Int> = [];
		var next = -1;
		var index = codes.length;
		while (index > 0) {
			final current = categories[--index];
			if (current == GraphemeJoiner) continue;
			if (current != NonJoiner || next < 0 || !isMark(codes[next])) active.push(index);
			next = index;
		}
		active.reverse();
		final limit = active.length;
		final stride = 1 + (UseData.ALPHABET + 1) * 2;
		var state = UseData.START;
		var cursor = 0;
		var start = 0;
		var savedEnd = 0;
		var savedKind:UseSyllableKind = NonCluster;
		while (cursor <= limit) {
			final row = state * stride;
			final atEnd = cursor == limit;
			if (!atEnd && UseData.scanner.get(row) != 0) start = cursor;
			final key = atEnd ? UseData.ALPHABET : (categories[active[cursor]] : Int);
			final transition = row + 1 + key * 2;
			state = UseData.scanner.get(transition);
			if (state == 255) break;
			final action = UseData.scanner.get(transition + 1);
			var end = cursor + 1;
			final kind:Null<UseSyllableKind> = switch action {
				case 1:
					end = savedEnd;
					Symbol;
				case 4: NonCluster;
				case 5: Broken;
				case 6, 7, 8:
					savedEnd = end;
					if (action != 7) savedKind = action == 6 ? NonCluster : Broken;
					null;
				case 9, 11, 13, 15, 17, 19, 21, 23, 24:
					end = cursor;
					switch action {
						case 9: Symbol;
						case 11: Standard;
						case 13: SakotTerminated;
						case 15: ViramaTerminated;
						case 17: Numeral;
						case 19: NumberJoinerTerminated;
						case 21: Broken;
						case 23: NonCluster;
						default: Hieroglyph;
					};
				case 10: Symbol;
				case 12: Standard;
				case 14: SakotTerminated;
				case 16: ViramaTerminated;
				case 18: Numeral;
				case 20: NumberJoinerTerminated;
				case 22:
					end = savedEnd;
					savedKind;
				case 25: Hieroglyph;
				default: null;
			};
			if (kind != null && end > start && end <= limit) {
				final from = clusters.length == 0 ? 0 : active[start];
				final to = end < limit ? active[end] : codes.length;
				clusters.push({start: from, end: to, kind: kind});
			}
			cursor = end;
		}
		final covered = clusters.length == 0 ? 0 : clusters[clusters.length - 1].end;
		if (covered < codes.length) clusters.push({start: covered, end: codes.length, kind: NonCluster});
		return clusters;
	}

	/** Binary searches a sorted table of inclusive Unicode ranges. **/
	static function find(ranges:Array<Int>, stride:Int, code:Int):Int {
		var lower = 0;
		var upper = Std.int(ranges.length / stride);
		while (lower < upper) {
			final middle = (lower + upper) >>> 1;
			final offset = middle * stride;
			if (code < ranges[offset]) upper = middle;
			else if (code > ranges[offset + 1]) lower = middle + 1;
			else return offset;
		}
		return -1;
	}
}
