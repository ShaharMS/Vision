package vision.formats._internal.fonts;

import haxe.ds.IntMap;
import vision.formats._internal.fonts.OpenTypeSubstitutions.SubstitutionGlyph;
import vision.formats._internal.fonts.unicode.IndicProperties;

/**
	Shapes Brahmi-derived horizontal text in syllables. Consonants joined by
	a virama share a cluster. Pre-base vowel signs move before the cluster,
	and font features select conjuncts, half forms and presentation glyphs.
	Khmer uses its own feature order for coeng subscript forms.
**/
@:noCompletion
class IndicShaping {
	/** Chooses scripts using the Indic or Khmer feature order. **/
	public static function supports(script:String):Bool {
		return switch script {
			case "dev2", "bng2", "gjr2", "gur2", "knd2", "mlm2", "ory2", "tml2", "tel2", "khmr", "mym2": true;
			default: false;
		};
	}

	/** Expands left-and-right dependent vowels when both component glyphs are available. **/
	public static function normalize(codes:Array<Int>, font:FontData):Array<Int> {
		final result = [];
		for (code in codes) {
			final pieces = switch code {
				case 0x17be, 0x17bf, 0x17c0, 0x17c4, 0x17c5: [0x17c1, code];
				default: IndicProperties.splitVowel(code);
			};
			if (pieces != null && font.glyph(pieces[0]) != 0 && font.glyph(pieces[1]) != 0) {
				result.push(pieces[0]);
				result.push(pieces[1]);
			} else result.push(code);
		}
		return result;
	}

	/** Shapes each cluster while keeping explicit join controls in the source index. **/
	public static function shape(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, engine:OpenTypeSubstitutions, script:String):Array<SubstitutionGlyph> {
		final clusters = [for (_ in codes) 0];
		var begin = 0;
		while (begin < codes.length) {
			var end = begin + 1;
			var linked = false;
			while (end < codes.length) {
				final code = codes[end];
				final kind = IndicProperties.clusterClass(code);
				if (kind == IndicProperties.LINK) linked = true;
				else if (code == 0x200c || code == 0x200d) {
					if (code == 0x200c) linked = false;
				} else if (kind == IndicProperties.BASE && linked) linked = false;
				else if (kind != IndicProperties.MARK) break;
				end++;
			}
			for (index in begin...end) clusters[index] = begin;
			begin = end;
		}
		final result = [];
		var position = 0;
		while (position < glyphs.length) {
			final begin = clusters[glyphs[position].source];
			var finish = position + 1;
			while (finish < glyphs.length && clusters[glyphs[finish].source] == begin) finish++;
			final cluster = glyphs.slice(position, finish);
			shapeCluster(codes, cluster, engine, script, begin);
			for (glyph in cluster) result.push(glyph);
			position = finish;
		}
		return result;
	}

	/** Reorders pre-base vowels and applies the basic then presentation features in script order. **/
	static function shapeCluster(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, engine:OpenTypeSubstitutions, script:String, begin:Int):Void {
		final prebase = [];
		final rest = [];
		for (glyph in glyphs) {
			final code = codes[glyph.source];
			final medialRa = script == "mym2" && (code == 0x103c || code == 0x105f);
			if (medialRa || IndicProperties.leftVowel(code)) prebase.push(glyph);
			else rest.push(glyph);
		}
		glyphs.resize(0);
		for (glyph in prebase) glyphs.push(glyph);
		for (glyph in rest) glyphs.push(glyph);
		if (script == "khmr") reorderKhmerRo(codes, glyphs, prebase.length);
		if (script == "mym2") reorderMyanmarKinzi(codes, glyphs, begin);

		if (script == "khmr" || script == "mym2") {
			final features = script == "khmr" ? ["pref", "blwf", "abvf", "pstf"] : ["rphf", "pref", "blwf", "pstf"];
			for (feature in features) engine.apply(feature, glyphs);
		} else {
			for (feature in ["nukt", "akhn"]) engine.apply(feature, glyphs);
			final reph = ra(codes[begin], script) && begin + 1 < codes.length && IndicProperties.clusterClass(codes[begin + 1]) == IndicProperties.LINK;
			final form = new IntMap<String>();
			if (reph) {
				form.set(begin, "rphf");
				engine.apply("rphf", glyphs, form.get);
			}
			for (feature in ["rkrf", "pref", "blwf", "abvf"]) engine.apply(feature, glyphs);
			for (glyph in glyphs) {
				final index = glyph.source;
				if (index + 2 < codes.length && IndicProperties.clusterClass(codes[index]) == IndicProperties.BASE
					&& IndicProperties.clusterClass(codes[index + 1]) == IndicProperties.LINK
					&& IndicProperties.clusterClass(codes[index + 2]) == IndicProperties.BASE)
					form.set(index, "half");
			}
			engine.apply("half", glyphs, form.get);
			for (feature in ["pstf", "vatu", "cjct"]) engine.apply(feature, glyphs);
			if (reph) {
				final index = Lambda.findIndex(glyphs, glyph -> glyph.source == begin && glyph.id >= 0 && glyph.substituted);
				final halant = Lambda.find(glyphs, glyph -> glyph.source == begin + 1 && glyph.id >= 0);
				if (index >= 0 && halant == null) {
					final moved = glyphs.splice(index, 1)[0];
					var afterBase = glyphs.length;
					while (afterBase > 0 && IndicProperties.clusterClass(codes[glyphs[afterBase - 1].source]) == IndicProperties.MARK) afterBase--;
					glyphs.insert(afterBase, moved);
				}
			}
			if (begin == 0 || IndicProperties.clusterClass(codes[begin - 1]) == 0) {
				for (glyph in prebase) form.set(glyph.source, "init");
				engine.apply("init", glyphs, form.get);
			}
		}
		for (feature in ["pres", "abvs", "blws", "psts", "haln"]) engine.apply(feature, glyphs);
	}

	/** Moves the coeng–RO pair before the Khmer base so the pref lookup can form the pre-base glyph. **/
	static function reorderKhmerRo(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, limit:Int):Void {
		for (index in limit...glyphs.length - 1) {
			final first = glyphs[index];
			final second = glyphs[index + 1];
			if (codes[first.source] != 0x17d2 || codes[second.source] != 0x179a) continue;
			glyphs.splice(index, 2);
			glyphs.insert(limit, second);
			glyphs.insert(limit, first);
			return;
		}
	}

	/** Moves Myanmar’s initial kinzi sequence after the base while preserving the sequence for rphf. **/
	static function reorderMyanmarKinzi(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, begin:Int):Void {
		if (begin + 3 >= codes.length || (codes[begin] != 0x1004 && codes[begin] != 0x101b && codes[begin] != 0x105a)
			|| codes[begin + 1] != 0x103a || codes[begin + 2] != 0x1039) return;
		final base = Lambda.find(glyphs, glyph -> glyph.source == begin + 3);
		if (base == null) return;
		final kinzi = [for (glyph in glyphs) if (glyph.source >= begin && glyph.source < begin + 3) glyph];
		for (glyph in kinzi) glyphs.remove(glyph);
		final afterBase = glyphs.indexOf(base) + 1;
		for (index in 0...kinzi.length) glyphs.insert(afterBase + index, kinzi[index]);
	}

	/** Unicode Ra characters that can form a syllable-initial reph. **/
	static function ra(code:Int, script:String):Bool {
		return code == switch script {
			case "dev2": 0x0930;
			case "bng2": 0x09b0;
			case "gjr2": 0x0ab0;
			case "gur2": 0x0a30;
			case "knd2": 0x0cb0;
			case "mlm2": 0x0d30;
			case "ory2": 0x0b30;
			case "tml2": 0x0bb0;
			case "tel2": 0x0c30;
			default: -1;
		};
	}
}
