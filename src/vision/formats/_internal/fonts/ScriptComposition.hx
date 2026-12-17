package vision.formats._internal.fonts;

/** Unicode composition and decomposition used before OpenType glyph selection. **/
@:noCompletion
class ScriptComposition {
	static inline var LEADING_JAMO = 0x1100;
	static inline var VOWEL_JAMO = 0x1161;
	static inline var TRAILING_JAMO_BASE = 0x11a7;
	static inline var FIRST_SYLLABLE = 0xac00;
	static inline var LEADING_COUNT = 19;
	static inline var VOWEL_COUNT = 21;
	static inline var TRAILING_COUNT = 28;
	static inline var SYLLABLE_COUNT = LEADING_COUNT * VOWEL_COUNT * TRAILING_COUNT;

	/**
		Combines a supported leading consonant and vowel into their precomposed
		Hangul syllable using Unicode’s ordered syllable blocks. A trailing consonant
		can be added to an open syllable. Consumes the combined code points only if
		the font maps the result to a glyph.
	**/
	public static function hangul(codes:Array<Int>, font:FontData):Array<Int> {
		final result = [];
		var sourceIndex = 0;
		while (sourceIndex < codes.length) {
			final original = codes[sourceIndex++];
			var syllable = original;
			var nextIndex = sourceIndex;
			final leading = original - LEADING_JAMO;
			if (leading >= 0 && leading < LEADING_COUNT && nextIndex < codes.length) {
				final vowel = codes[nextIndex] - VOWEL_JAMO;
				if (vowel >= 0 && vowel < VOWEL_COUNT) {
					syllable = FIRST_SYLLABLE + (leading * VOWEL_COUNT + vowel) * TRAILING_COUNT;
					nextIndex++;
				}
			}
			final index = syllable - FIRST_SYLLABLE;
			if (index >= 0 && index < SYLLABLE_COUNT && index % TRAILING_COUNT == 0 && nextIndex < codes.length) {
				final trailing = codes[nextIndex] - TRAILING_JAMO_BASE;
				if (trailing > 0 && trailing < TRAILING_COUNT) {
					syllable += trailing;
					nextIndex++;
				}
			}
			if (nextIndex > sourceIndex && font.glyph(syllable) != 0) {
				result.push(syllable);
				sourceIndex = nextIndex;
			} else result.push(original);
		}
		return result;
	}

	/**
		Splits the Thai and Lao AM vowel into a combining nasal mark and the long
		AA vowel. The nasal mark moves before any tone marks on that syllable,
		so the font can stack the tone mark above it.
	**/
	public static function southeastAsianAm(codes:Array<Int>, font:FontData, lao:Bool):Array<Int> {
		final am = lao ? 0x0eb3 : 0x0e33;
		final nasal = lao ? 0x0ecd : 0x0e4d;
		final longA = lao ? 0x0eb2 : 0x0e32;
		if (font.glyph(nasal) == 0 || font.glyph(longA) == 0) return codes;
		final result = [];
		for (code in codes) {
			if (code != am) {
				result.push(code);
				continue;
			}
			var index = result.length;
			while (index > 0 && precedingTone(result[index - 1], lao)) index--;
			result.insert(index, nasal);
			result.push(longA);
		}
		return result;
	}

	/** Recognizes the four Thai or Lao tone marks preceding an AM vowel. **/
	static inline function precedingTone(code:Int, lao:Bool):Bool {
		return lao ? code >= 0x0ec8 && code <= 0x0ecb : code >= 0x0e48 && code <= 0x0e4b;
	}
}
