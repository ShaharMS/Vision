package vision.formats._internal.fonts;

/** Unicode Hangul composition for fonts that supply the composed syllable. **/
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
}
