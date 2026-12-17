package vision.formats._internal.fonts;

import haxe.ds.IntMap;
import vision.formats._internal.fonts.OpenTypeSubstitutions.SubstitutionGlyph;
import vision.formats._internal.fonts.unicode.UseSyllables;
import vision.formats._internal.fonts.unicode.UseSyllables.UseCategory;
import vision.formats._internal.fonts.unicode.UseSyllables.UseSyllable;
import vision.formats._internal.fonts.unicode.UseSyllables.UseSyllableKind;

/**
	Applies the Universal Shaping Engine's OpenType stages. First, substitutions
	work inside orthographic syllables in logical order. The font can identify
	a repha or medial through rphf or pref. Those substitutions and Unicode
	pre-base vowels move before the presentation features refine the glyphs.
	See unicode/HARFBUZZ-LICENSE for the grammar and shaping references.
**/
@:noCompletion
class UniversalShaping {
	/** Reports whether this OpenType script uses the Universal Shaping model. **/
	public static function supports(script:String):Bool {
		return switch script {
			case "tibt", "sinh", "buhd", "hano", "tglg", "tagb", "limb", "tale", "bugi", "khar", "sylo", "tfng",
				"bali", "phag", "cham", "kali", "lepc", "rjng", "saur", "sund", "egyp", "java", "kthi",
				"mtei", "lana", "tavt", "batk", "brah", "cakm", "plrd", "shrd", "takr", "dupl", "gran",
				"khoj", "sind", "mahj", "modi", "hmng", "sidd", "tirh", "ahom", "mult", "bhks", "marc",
				"newa", "gonm", "soyo", "zanb", "dogr", "gong", "maka", "medf", "sogo", "elym", "nand", "hmnp",
				"wcho", "chrs", "diak", "kits", "yezi", "cpmn", "tnsa", "toto", "vith", "kawi", "nagm", "gara",
				"gukh", "krai", "onao", "sunu", "todr", "tutg", "berf", "sidt", "tayo", "tols": true;
			default: false;
		};
	}

	/** Shapes a complete run, preserving source slots for contextual and joining features. **/
	public static function shape(codes:Array<Int>, font:FontData, engine:OpenTypeSubstitutions, useLigatures:Bool):Array<SubstitutionGlyph> {
		final syllables = UseSyllables.scan(codes);
		final forms = new IntMap<String>();
		var last:UseSyllable = null;
		final glyphs:Array<SubstitutionGlyph> = [];
		for (syllable in syllables) {
			final cluster = [for (index in syllable.start...syllable.end) new SubstitutionGlyph(glyphFor(codes[index], font), index)];
			engine.apply("rvrn", cluster);
			processCluster(codes, cluster, syllable, font, engine);
			final join = syllable.kind != NonCluster && syllable.kind != Hieroglyph;
			if (join) {
				if (last != null) {
					final prior = forms.get(last.start) == "fina" ? "medi" : "init";
					for (source in last.start...last.end) forms.set(source, prior);
				}
				for (source in syllable.start...syllable.end) forms.set(source, last == null ? "isol" : "fina");
			}
			last = join ? syllable : null;
			for (glyph in cluster) glyphs.push(glyph);
		}
		for (feature in ["isol", "init", "medi", "fina"]) engine.apply(feature, glyphs, forms.get);
		engine.apply("rlig", glyphs);
		engine.applyGroup(["abvs", "blws", "haln", "pres", "psts"], glyphs);
		engine.applyContext(glyphs);
		if (useLigatures) engine.apply("liga", glyphs);
		engine.apply("clig", glyphs);
		return [for (glyph in glyphs) if (!invisible(codes[glyph.source]) || glyph.substituted) glyph];
	}

	/** Selects per-syllable features and records which glyphs need reordering. **/
	static function processCluster(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, syllable:UseSyllable, font:FontData,
		engine:OpenTypeSubstitutions):Void {
		engine.applyGroup(["locl", "ccmp", "nukt", "akhn"], glyphs);
		for (glyph in glyphs) glyph.substituted = false;
		final initialCategory = UseSyllables.category(codes[syllable.start]);
		final prefixEnd = syllable.start + (initialCategory == Repha ? 1 : 3);
		engine.apply("rphf", glyphs, index -> index < prefixEnd ? "rphf" : "");
		final repha = Lambda.find(glyphs, glyph -> glyph.id >= 0 && (glyph.substituted || UseSyllables.category(codes[glyph.source]) == Repha));
		for (glyph in glyphs) glyph.substituted = false;
		engine.apply("pref", glyphs);
		final prebase = Lambda.find(glyphs, glyph -> glyph.id >= 0 && glyph.substituted);
		engine.applyGroup(["rkrf", "abvf", "blwf", "half", "pstf", "vatu", "cjct"], glyphs);

		if (syllable.kind == Broken) {
			final dotted = font.glyph(0x25cc);
			if (dotted != 0) {
				final inserted = new SubstitutionGlyph(dotted, syllable.start);
				inserted.substituted = true;
				glyphs.insert(repha == null ? 0 : 1, inserted);
			}
		}
		if (syllable.kind == Standard || syllable.kind == Broken || syllable.kind == ViramaTerminated
			|| syllable.kind == SakotTerminated || syllable.kind == Symbol)
			reorder(codes, glyphs, repha, prebase);
	}

	/** Moves a repha past the base and pre-base glyphs toward the nearest eligible base. **/
	static function reorder(codes:Array<Int>, glyphs:Array<SubstitutionGlyph>, repha:Null<SubstitutionGlyph>,
		prebase:Null<SubstitutionGlyph>):Void {
		// At this stage deleted slots have served their contextual purpose.
		var index = glyphs.length;
		while (index > 0) if (glyphs[--index].id == -1) glyphs.splice(index, 1);
		if (repha != null && glyphs.length > 1 && glyphs[0] == repha) {
			var afterBase = 1;
			while (afterBase < glyphs.length) {
				final glyph = glyphs[afterBase];
				final category = UseSyllables.category(codes[glyph.source]);
				if (halant(category, glyph) || postBase(category) || glyph == prebase) break;
				afterBase++;
			}
			glyphs.shift();
			glyphs.insert(afterBase - 1, repha);
		}
		var target = 0;
		for (position in 0...glyphs.length) {
			final glyph = glyphs[position];
			final category = UseSyllables.category(codes[glyph.source]);
			if (halant(category, glyph)) target = position + 1;
			else if (position > target && (glyph == prebase || category == PreBaseVowel || category == PreBaseVowelModifier)
				&& !glyph.extraOutput) {
				glyphs.splice(position, 1);
				glyphs.insert(target, glyph);
			}
		}
	}

	/** Reads join controls from the font when available without displaying an unmapped control. **/
	static function glyphFor(code:Int, font:FontData):Int {
		final id = font.glyph(code);
		return invisible(code) && id == 0 ? -1 : id;
	}

	static inline function invisible(code:Int):Bool return code == 0x200c || code == 0x200d || code == 0x034f || code == 0x2060;
	static inline function halant(category:UseCategory, glyph:SubstitutionGlyph):Bool {
		return !glyph.ligated && (category == Halant || category == InvisibleStacker || category == HalantVowelModifier);
	}
	static inline function postBase(category:UseCategory):Bool {
		final value:Int = category;
		return (value >= (FinalAbove : Int) && value <= (MedialPre : Int)) || (value >= (VowelAbove : Int) && value <= (PostBaseVowel : Int))
			|| (value >= (VowelModifierAbove : Int) && value <= (VowelModifierPost : Int))
			|| (value >= (FinalModifierAbove : Int) && value <= (FinalModifierPost : Int)) || category == PreBaseVowel || category == PreBaseVowelModifier;
	}
}
