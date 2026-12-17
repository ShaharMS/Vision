package vision.formats._internal.fonts.unicode;

import vision.formats._internal.fonts.unicode.UnicodeProperties.BidiClass;

/**
	Resolves the embedding level of each code point in a Unicode paragraph
	using UAX #9. Odd levels run right to left. The resolved levels can be used
	to reorder shaped runs while leaving the characters in logical order for
	OpenType substitution and positioning.
**/
@:noCompletion
class BidiParagraph {
	public final levels:Array<Int>;
	final codes:Array<Int>;
	final original:Array<BidiClass>;
	final types:Array<BidiClass>;
	final base:Int;
	final partners:Array<Int>;

	/**
		Resolves explicit embeddings and isolates, then weak classes, paired
		brackets, neutral runs and implicit level changes.
		Pass null to infer the paragraph direction from its first strong character.
	**/
	public function new(codes:Array<Int>, ?rightToLeft:Bool) {
		this.codes = codes;
		original = [for (code in codes) UnicodeProperties.bidi(code)];
		types = original.copy();
		partners = [for (_ in codes) -1];
		final openings:Array<Int> = [];
		for (index in 0...types.length) {
			final kind = types[index];
			if (isolate(kind)) openings.push(index);
			else if (kind == PDI && openings.length > 0) {
				final opening = openings.pop();
				partners[opening] = index;
			}
		}
		base = rightToLeft == null ? paragraphLevel(0, codes.length) : rightToLeft ? 1 : 0;
		levels = [for (_ in codes) base];
		explicitLevels();
		resolveSequences();
		resetWhitespace();
	}

	/** Finds the first strong character outside nested isolate contents. **/
	function paragraphLevel(start:Int, end:Int):Int {
		var index = start;
		while (index < end) {
			final kind = original[index];
			if (isolate(kind)) {
				final finish = partners[index];
				if (finish < 0) break;
				index = finish + 1;
				continue;
			}
			if (kind == L) return 0;
			if (kind == R || kind == AL) return 1;
			index++;
		}
		return 0;
	}

	/**
		Runs the explicit embedding stack. Overflow counters keep a deeply nested
		input from allocating unbounded stack entries or popping a valid level.
		A level of −1 denotes a character removed by rule X9.
	**/
	function explicitLevels():Void {
		final stack = [{level: base, overrideClass: ON, insideIsolate: false}];
		var overflowIsolates = 0, overflowEmbeddings = 0, validIsolates = 0;
		for (index in 0...types.length) {
			final kind = original[index];
			final current = stack[stack.length - 1];
			levels[index] = current.level;
			switch kind {
				case LRE, RLE, LRO, RLO, LRI, RLI, FSI:
					final opening = isolate(kind);
					final right = kind == RLE || kind == RLO || kind == RLI
						|| (kind == FSI && paragraphLevel(index + 1, partners[index] < 0 ? codes.length : partners[index]) == 1);
					final next = (current.level + (right ? 1 : 2)) & ~1 | (right ? 1 : 0);
					if (opening && current.overrideClass != ON) types[index] = current.overrideClass;
					if (next <= 125 && overflowIsolates == 0 && overflowEmbeddings == 0) {
						stack.push({level: next, overrideClass: kind == LRO ? L : kind == RLO ? R : ON, insideIsolate: opening});
						if (opening) validIsolates++;
					} else if (opening) overflowIsolates++;
					else if (overflowIsolates == 0) overflowEmbeddings++;
				case PDI:
					if (overflowIsolates > 0) overflowIsolates--;
					else if (validIsolates > 0) {
						overflowEmbeddings = 0;
						while (!stack.pop().insideIsolate) {}
						validIsolates--;
					}
					final restored = stack[stack.length - 1];
					levels[index] = restored.level;
					if (restored.overrideClass != ON) types[index] = restored.overrideClass;
				case PDF:
					if (overflowIsolates == 0) {
						if (overflowEmbeddings > 0) overflowEmbeddings--;
						else if (stack.length > 1 && !current.insideIsolate) stack.pop();
					}
				case B: levels[index] = base;
				case BN:
				default:
					if (current.overrideClass != ON) types[index] = current.overrideClass;
			}
			if (removed(kind)) levels[index] = -1;
		}
	}

	/**
		Builds same-level runs and connects an isolate initiator’s run to the run
		containing its matching PDI. This keeps the isolate’s content from
		changing the surrounding text’s weak and neutral directions.
	**/
	function resolveSequences():Void {
		final active = [for (index in 0...levels.length) if (levels[index] >= 0) index];
		final runs:Array<{start:Int, end:Int, next:Int, continued:Bool}> = [];
		final runAt = [for (_ in codes) -1];
		var start = 0;
		while (start < active.length) {
			var end = start + 1;
			while (end < active.length && levels[active[end]] == levels[active[start]]) end++;
			for (index in start...end) runAt[active[index]] = runs.length;
			runs.push({start: start, end: end, next: -1, continued: false});
			start = end;
		}
		for (run in runs) {
			final last = active[run.end - 1];
			if (isolate(original[last]) && partners[last] >= 0) {
				final next = runAt[partners[last]];
				if (next >= 0 && levels[last] == levels[partners[last]]) {
					run.next = next;
					runs[next].continued = true;
				}
			}
		}
		final explicit = levels.copy();
		for (runIndex in 0...runs.length) {
			final run = runs[runIndex];
			if (run.continued) continue;
			var part = run;
			final sequence = [];
			while (true) {
				for (index in part.start...part.end) sequence.push(active[index]);
				if (part.next < 0) break;
				part = runs[part.next];
			}
			final level = explicit[sequence[0]];
			final before = run.start == 0 ? base : explicit[active[run.start - 1]];
			final after = part.end == active.length || isolate(original[sequence[sequence.length - 1]]) ? base : explicit[active[part.end]];
			final startType = levelType(level > before ? level : before);
			final endType = levelType(level > after ? level : after);
			resolveWeak(sequence, startType);
			resolveBrackets(sequence, levelType(level), startType);
			resolveNeutrals(sequence, levelType(level), startType, endType);
			for (index in sequence) {
				final kind = types[index];
				levels[index] = level + ((level & 1) == 0 ? (kind == R ? 1 : kind == EN || kind == AN ? 2 : 0) : kind == R ? 0 : 1);
			}
		}
	}

	/** Applies rules W1–W7 for marks, numbers, signs, and separators. **/
	function resolveWeak(sequence:Array<Int>, startType:BidiClass):Void {
		var previous = startType;
		var strong = startType;
		for (index in sequence) {
			var kind = types[index];
			if (kind == NSM) kind = isolate(previous) || previous == PDI ? ON : previous;
			if (kind == L || kind == R || kind == AL) strong = kind;
			if (kind == EN && strong == AL) kind = AN;
			types[index] = kind;
			previous = kind;
		}
		for (index in sequence) if (types[index] == AL) types[index] = R;
		for (position in 1...sequence.length - 1) {
			final index = sequence[position];
			final kind = types[index];
			final left = types[sequence[position - 1]], right = types[sequence[position + 1]];
			if (left == right && ((kind == ES && left == EN) || (kind == CS && (left == EN || left == AN))))
				types[index] = left;
		}
		var position = 0;
		while (position < sequence.length) {
			if (types[sequence[position]] != ET) {
				position++;
				continue;
			}
			final start = position;
			while (position < sequence.length && types[sequence[position]] == ET) position++;
			if ((start > 0 && types[sequence[start - 1]] == EN) || (position < sequence.length && types[sequence[position]] == EN))
				for (entry in start...position) types[sequence[entry]] = EN;
		}
		strong = startType;
		for (index in sequence) {
			switch types[index] {
				case ES, ET, CS: types[index] = ON;
				case L, R: strong = types[index];
				case EN: if (strong == L) types[index] = L;
				default:
			}
		}
	}

	/** Matches paired brackets and resolves their direction from enclosed and preceding strong characters. **/
	function resolveBrackets(sequence:Array<Int>, direction:BidiClass, startType:BidiClass):Void {
		final open:Array<{position:Int, pair:Int}> = [];
		final pairs:Array<{start:Int, end:Int}> = [];
		for (position in 0...sequence.length) {
			final index = sequence[position];
			if (types[index] != ON) continue;
			final bracket = UnicodeProperties.bracket(codes[index]);
			if (bracket == null) continue;
			if (bracket.opening) {
				if (open.length == 63) break;
				open.push({position: position, pair: canonicalBracket(bracket.pair)});
			} else {
				final code = canonicalBracket(codes[index]);
				var match = open.length - 1;
				while (match >= 0 && open[match].pair != code) match--;
				if (match >= 0) {
					pairs.push({start: open[match].position, end: position});
					open.resize(match);
				}
			}
		}
		pairs.sort((first, second) -> first.start - second.start);
		final opposite = direction == L ? R : L;
		for (pair in pairs) {
			var resolved = ON;
			for (position in pair.start + 1...pair.end) {
				final enclosed = forNeutrals(types[sequence[position]]);
				if (enclosed == direction) {
					resolved = direction;
					break;
				}
				if (enclosed == opposite) resolved = opposite;
			}
			if (resolved == ON) continue;
			if (resolved == opposite) {
				var previous = pair.start - 1;
				while (previous >= 0 && neutral(types[sequence[previous]])) previous--;
				resolved = (previous < 0 ? startType : forNeutrals(types[sequence[previous]])) == opposite ? opposite : direction;
			}
			for (position in [pair.start, pair.end]) {
				types[sequence[position]] = resolved;
				var next = position + 1;
				while (next < sequence.length && original[sequence[next]] == NSM) types[sequence[next++]] = resolved;
			}
		}
	}

	/** Resolves consecutive neutrals from matching sides, or from the embedding direction when they differ. **/
	function resolveNeutrals(sequence:Array<Int>, direction:BidiClass, startType:BidiClass, endType:BidiClass):Void {
		var previous = startType;
		var position = 0;
		while (position < sequence.length) {
			final kind = types[sequence[position]];
			if (!neutral(kind)) {
				previous = forNeutrals(kind);
				position++;
				continue;
			}
			final start = position;
			while (position < sequence.length && neutral(types[sequence[position]])) position++;
			final next = position == sequence.length ? endType : forNeutrals(types[sequence[position]]);
			final resolved = previous == next ? previous : direction;
			for (entry in start...position) types[sequence[entry]] = resolved;
		}
	}

	/** Restores the paragraph level for separators and the whitespace next to them or at the end. **/
	function resetWhitespace():Void {
		var nextIsSeparator = true;
		var index = original.length;
		while (index > 0) {
			final kind = original[--index];
			if (removed(kind)) continue;
			if (kind == B || kind == S) {
				levels[index] = base;
				nextIsSeparator = true;
			} else if (nextIsSeparator && (kind == WS || kind == PDI || isolate(kind))) levels[index] = base;
			else nextIsSeparator = false;
		}
	}

	/** Reorders items by level without reversing the contents of each item. **/
	public static function reorder<T>(items:Array<T>, levels:Array<Int>):Void {
		var maximum = 0;
		var minimumOdd = 126;
		for (level in levels) {
			if (level > maximum) maximum = level;
			if ((level & 1) != 0 && level < minimumOdd) minimumOdd = level;
		}
		while (maximum >= minimumOdd) {
			var start = 0;
			while (start < items.length) {
				if (levels[start] < maximum) {
					start++;
					continue;
				}
				var end = start + 1;
				while (end < items.length && levels[end] >= maximum) end++;
				var left = start, right = end - 1;
				while (left < right) {
					final item = items[left], level = levels[left];
					items[left] = items[right];
					levels[left++] = levels[right];
					items[right] = item;
					levels[right--] = level;
				}
				start = end;
			}
			maximum--;
		}
	}

	/** Identifies directional controls that shape ordering but have no glyph. Join controls are preserved separately. **/
	public static function formatting(code:Int):Bool {
		return switch code {
			case 0x061c, 0x200e, 0x200f, 0x202a, 0x202b, 0x202c, 0x202d, 0x202e, 0x2066, 0x2067, 0x2068, 0x2069: true;
			default: false;
		};
	}

	static inline function isolate(kind:BidiClass):Bool return kind == LRI || kind == RLI || kind == FSI;
	static inline function removed(kind:BidiClass):Bool return kind == BN || kind == LRE || kind == RLE || kind == LRO || kind == RLO || kind == PDF;
	static inline function levelType(level:Int):BidiClass return (level & 1) == 0 ? L : R;
	static inline function forNeutrals(kind:BidiClass):BidiClass return kind == EN || kind == AN ? R : kind;
	static inline function neutral(kind:BidiClass):Bool return kind == WS || kind == ON || kind == S || kind == B || kind == PDI || isolate(kind);
	static inline function canonicalBracket(code:Int):Int return code == 0x232a ? 0x3009 : code;
}
