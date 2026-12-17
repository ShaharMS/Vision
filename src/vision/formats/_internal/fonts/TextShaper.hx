package vision.formats._internal.fonts;

import haxe.iterators.StringIteratorUnicode;
import haxe.ds.IntMap;
import vision.formats._internal.fonts.FontData.FontLigature;
import vision.formats._internal.fonts.OpenTypeSubstitutions.SubstitutionGlyph;
import vision.formats._internal.fonts.unicode.BidiParagraph;
import vision.formats._internal.fonts.unicode.UnicodeProperties;
import vision.formats._internal.fonts.unicode.UseSyllables;

/**
	A glyph ID with the script, direction and component information needed by positioning.
**/
typedef ShapedGlyph = {
	final id:Int;
	final script:String;
	final rtl:Bool;
	final component:Int;
	final run:Int;
}

/**
	Consecutive code points that share a script and resolved directional level.
**/
private typedef TextRun = {
	final codes:Array<Int>;
	final level:Int;
	final script:String;
}

/**
	Maps Unicode text to glyphs for portable horizontal text drawing.
	Group characters by script and direction, apply each script’s substitutions,
	then arrange runs and glyphs in display order. A second pass applies
	positioning rules such as mark attachment. Unicode bidirectional rules resolve
	levels within the paragraph before its runs are placed in drawing order.
**/
@:noCompletion
class TextShaper {
	// Isolated, final, initial, and medial Unicode presentation forms.
	static final arabicForms = [
		0x0621 => [0xfe80, 0, 0, 0],
		0x0622 => [0xfe81, 0xfe82, 0, 0],
		0x0623 => [0xfe83, 0xfe84, 0, 0],
		0x0624 => [0xfe85, 0xfe86, 0, 0],
		0x0625 => [0xfe87, 0xfe88, 0, 0],
		0x0626 => [0xfe89, 0xfe8a, 0xfe8b, 0xfe8c],
		0x0627 => [0xfe8d, 0xfe8e, 0, 0],
		0x0628 => [0xfe8f, 0xfe90, 0xfe91, 0xfe92],
		0x0629 => [0xfe93, 0xfe94, 0, 0],
		0x062a => [0xfe95, 0xfe96, 0xfe97, 0xfe98],
		0x062b => [0xfe99, 0xfe9a, 0xfe9b, 0xfe9c],
		0x062c => [0xfe9d, 0xfe9e, 0xfe9f, 0xfea0],
		0x062d => [0xfea1, 0xfea2, 0xfea3, 0xfea4],
		0x062e => [0xfea5, 0xfea6, 0xfea7, 0xfea8],
		0x062f => [0xfea9, 0xfeaa, 0, 0],
		0x0630 => [0xfeab, 0xfeac, 0, 0],
		0x0631 => [0xfead, 0xfeae, 0, 0],
		0x0632 => [0xfeaf, 0xfeb0, 0, 0],
		0x0633 => [0xfeb1, 0xfeb2, 0xfeb3, 0xfeb4],
		0x0634 => [0xfeb5, 0xfeb6, 0xfeb7, 0xfeb8],
		0x0635 => [0xfeb9, 0xfeba, 0xfebb, 0xfebc],
		0x0636 => [0xfebd, 0xfebe, 0xfebf, 0xfec0],
		0x0637 => [0xfec1, 0xfec2, 0xfec3, 0xfec4],
		0x0638 => [0xfec5, 0xfec6, 0xfec7, 0xfec8],
		0x0639 => [0xfec9, 0xfeca, 0xfecb, 0xfecc],
		0x063a => [0xfecd, 0xfece, 0xfecf, 0xfed0],
		0x0641 => [0xfed1, 0xfed2, 0xfed3, 0xfed4],
		0x0642 => [0xfed5, 0xfed6, 0xfed7, 0xfed8],
		0x0643 => [0xfed9, 0xfeda, 0xfedb, 0xfedc],
		0x0644 => [0xfedd, 0xfede, 0xfedf, 0xfee0],
		0x0645 => [0xfee1, 0xfee2, 0xfee3, 0xfee4],
		0x0646 => [0xfee5, 0xfee6, 0xfee7, 0xfee8],
		0x0647 => [0xfee9, 0xfeea, 0xfeeb, 0xfeec],
		0x0648 => [0xfeed, 0xfeee, 0, 0],
		0x0649 => [0xfeef, 0xfef0, 0xfbe8, 0xfbe9],
		0x064a => [0xfef1, 0xfef2, 0xfef3, 0xfef4],
	];

	/**
		Returns only the glyph IDs produced by the shaping pipeline.
	**/
	public static function shape(line:String, font:FontData, rightToLeft:Bool, useLigatures:Bool, ?language:String):Array<Int> {
		return [for (glyph in shapeGlyphs(line, font, rightToLeft, useLigatures, language)) glyph.id];
	}

	/**
		Classifies code points, resolves neutral directions from surrounding text, groups script runs, and applies the supported shaping rules. Returns glyphs in drawing order.
	**/
	public static function shapeGlyphs(line:String, font:FontData, rightToLeft:Bool, useLigatures:Bool, ?language:String):Array<ShapedGlyph> {
		final codes = [for (code in new StringIteratorUnicode(line)) code];
		final bidi = new BidiParagraph(codes, rightToLeft);
		final scripts = [for (code in codes) scriptFor(code)];
		var nextScript = "";
		var index = scripts.length;
		while (index > 0) {
			index--;
			if (scripts[index] == "") scripts[index] = nextScript;
			else nextScript = scripts[index];
		}
		final runs:Array<TextRun> = [];
		var run:TextRun = null;
		var previousScript = "";
		for (index in 0...codes.length) {
			final code = codes[index];
			final joinControl = code == 0x200c || code == 0x200d;
			if (BidiParagraph.formatting(code)) {
				if (code >= 0x2066 && code <= 0x2069) run = null;
				continue;
			}
			var level = bidi.levels[index];
			if (level < 0) {
				if (!joinControl || run == null) continue;
				level = run.level;
			}
			var script = scriptFor(code);
			if (script == "") script = previousScript == "" ? scripts[index] : previousScript;
			if (run == null || run.level != level || run.script != script) {
				run = {codes: [], level: level, script: script};
				runs.push(run);
			}
			final mirror = (level & 1) == 0 ? code : UnicodeProperties.mirror(code);
			run.codes.push(mirror == code || font.glyph(mirror) != 0 ? mirror : code);
			previousScript = script;
		}
		BidiParagraph.reorder(runs, [for (part in runs) part.level]);

		final result:Array<ShapedGlyph> = [];
		for (index in 0...runs.length) {
			final part = runs[index];
			final rtl = (part.level & 1) != 0;
			final glyphs = switch part.script {
				case "arab", "syrc", "nko ", "mand", "mong", "mani", "phlp", "adlm", "rohg", "sogd", "ougr": joiningGlyphs(part.codes, font, useLigatures, part.script, rtl, index, language);
				default: defaultGlyphs(part, font, useLigatures, rtl, index, language);
			};
			if (rtl) glyphs.reverse();
			for (glyph in glyphs) result.push(glyph);
		}
		return result;
	}

	/**
		Positions runs sharing a script and direction with the font’s OpenType positioning engine. Uses default advances and zero offsets when no engine is available.
	**/
	public static function positionGlyphs(glyphs:Array<ShapedGlyph>, font:FontData, ?language:String):Array<OpenTypePositioning.GlyphPlacement> {
		final result = [];
		var start = 0;
		while (start < glyphs.length) {
			final first = glyphs[start];
			var end = start + 1;
			while (end < glyphs.length && glyphs[end].run == first.run) end++;
			final run = glyphs.slice(start, end);
			final engine = font.positioningFor(first.script, language);
			final placements = engine == null ? [for (index in 0...run.length) {
				final glyph = run[index];
				final kern = index + 1 < run.length ? font.pairAdjustment(glyph.id, run[index + 1].id) : 0;
				{id: glyph.id, advance: font.advance(glyph.id) + kern, x: 0, y: 0};
			}] : engine.position(run, font);
			for (glyph in placements) result.push(glyph);
			start = end;
		}
		return result;
	}

	/**
		Classifies a code point by supported script ranges. An empty result can inherit script from nearby text.
	**/
	static function scriptFor(code:Int):String {
		final tag = UnicodeProperties.script(code);
		return switch tag {
			case "deva": "dev2";
			case "beng": "bng2";
			case "gujr": "gjr2";
			case "guru": "gur2";
			case "knda": "knd2";
			case "mlym": "mlm2";
			case "orya": "ory2";
			case "taml": "tml2";
			case "telu": "tel2";
			case "mymr": "mym2";
			default: tag;
		};
	}

	/**
		Maps a run to glyphs and applies script composition and substitutions where available.
	**/
	static function defaultGlyphs(run:TextRun, font:FontData, useLigatures:Bool, rtl:Bool, runIndex:Int, language:Null<String>):Array<ShapedGlyph> {
		final indic = IndicShaping.supports(run.script);
		final universal = UniversalShaping.supports(run.script);
		final source = universal || indic ? UseSyllables.separateInvalidVowels(run.codes) : run.codes;
		final codes = switch run.script {
			case "hang": ScriptComposition.hangul(run.codes, font);
			case "thai", "lao ": ScriptComposition.southeastAsianAm(run.codes, font, run.script == "lao ");
			default: universal ? FontNormalization.normalize(source, font) : indic ? IndicShaping.normalize(source, font) : source;
		};
		if (run.script == "hebr") ArabicJoining.reorderHebrewMarks(codes);
		var glyphs = [for (index in 0...codes.length) new SubstitutionGlyph(mapGlyph(codes[index], font), index)];
		final engine = font.substitutionsFor(run.script, language);
		if (engine != null && universal) {
			glyphs = UniversalShaping.shape(codes, font, engine, useLigatures);
		} else if (engine != null) {
			engine.apply("rvrn", glyphs);
			engine.apply("locl", glyphs);
			engine.apply("ccmp", glyphs);
			if (indic) glyphs = IndicShaping.shape(codes, glyphs, engine, run.script);
			engine.apply("rlig", glyphs);
			engine.applyContext(glyphs);
			if (useLigatures) engine.apply("liga", glyphs);
			if (useLigatures || indic) engine.apply("clig", glyphs);
		} else if (run.script == "latn" && useLigatures) {
			return [for (id in substitute([for (glyph in glyphs) glyph.id], font.ligatures))
				if (id >= 0) {id: id, script: run.script, rtl: rtl, component: -1, run: runIndex}];
		}
		return [for (glyph in glyphs) if (glyph.id >= 0)
			{id: glyph.id, script: run.script, rtl: rtl, component: glyph.component, run: runIndex}];
	}

	/**
		Maps a Unicode code point to its font glyph ID.
	**/
	static inline function mapGlyph(code:Int, font:FontData):Int {
		return code == 0x200c || code == 0x200d ? -1 : font.glyph(code);
	}

	/**
		Shapes joining scripts by finding adjacent nontransparent characters and choosing isolated, initial, medial or final forms before matching ligatures.
	**/
	static function joiningGlyphs(codes:Array<Int>, font:FontData, useLigatures:Bool, script:String, rtl:Bool, runIndex:Int, language:Null<String>):Array<ShapedGlyph> {
		if (script == "arab") ArabicJoining.reorderMarks(codes);
		final substitutions = font.substitutionsFor(script, language);
		// Join controls affect joining and block GSUB matches, but draw no glyph.
		final glyphs = [for (index in 0...codes.length)
			new SubstitutionGlyph(mapGlyph(codes[index], font) < 0 ? -2 : font.glyph(codes[index]), index)];
		final forms = ArabicJoining.forms(codes, script);

		if (substitutions != null) {
			substitutions.apply("rvrn", glyphs);
			substitutions.apply("locl", glyphs);
			substitutions.apply("ccmp", glyphs);
			for (feature in ["isol", "fina", "fin2", "fin3", "medi", "med2", "init"])
				substitutions.apply(feature, glyphs, index -> forms[index]);
			substitutions.apply("rlig", glyphs);
		}
		for (index in 0...glyphs.length) {
			final glyph = glyphs[index];
			if (script != "arab" || glyph.id < 0 || glyph.substituted) continue;
			final source = glyph.source;
			final code = codes[source];
			final following = index + 1 < glyphs.length ? glyphs[index + 1] : null;
			if (code == 0x0644 && following != null && !following.substituted && following.source == source + 1) {
				final pair = lamAlef(font, codes[following.source], forms[source] == "medi" || forms[source] == "fina");
				if (pair != 0) {
					glyph.id = pair;
					following.id = -1;
					continue;
				}
			}
			final presentation = arabicForms.get(code);
			if (presentation != null) {
				final form = presentation[switch forms[source] { case "fina": 1; case "init": 2; case "medi": 3; default: 0; } ];
				final fallback = form == 0 ? 0 : font.glyph(form);
				if (fallback != 0) glyph.id = fallback;
			}
		}
		if (substitutions != null) {
			substitutions.applyContext(glyphs);
			if (useLigatures) {
				substitutions.apply("liga", glyphs);
				substitutions.apply("clig", glyphs);
			}
			substitutions.apply("mset", glyphs);
		}
		return [for (glyph in glyphs) if (glyph.id >= 0)
			{id: glyph.id, script: script, rtl: rtl, component: glyph.component, run: runIndex}];
	}

	/**
		Looks up the connected or isolated lam–alef fallback glyph for the given alef.
	**/
	static function lamAlef(font:FontData, alef:Int, joinsPrevious:Bool):Int {
		final pair = switch alef {
			case 0x0622: 0xfef5;
			case 0x0623: 0xfef7;
			case 0x0625: 0xfef9;
			case 0x0627: 0xfefb;
			default: return 0;
		};
		return font.glyph(pair + (joinsPrevious ? 1 : 0));
	}

	/**
		Finds a ligature rule whose following glyph IDs match at the given position.
	**/
	static function matchingLigature(glyphs:Array<Int>, index:Int, lookup:IntMap<Array<FontLigature>>):Null<FontLigature> {
		final rules = lookup.get(glyphs[index]);
		if (rules == null) return null;
		for (rule in rules) {
			if (index + rule.following.length >= glyphs.length) continue;
			var matches = true;
			for (j in 0...rule.following.length) {
				if (glyphs[index + 1 + j] != rule.following[j]) {
					matches = false;
					break;
				}
			}
			if (matches) return rule;
		}
		return null;
	}

	/**
		Applies matching ligature sequences and emits the replacement glyphs.
	**/
	static function substitute(glyphs:Array<Int>, lookup:IntMap<Array<FontLigature>>):Array<Int> {
		final result = [];
		var i = 0;
		while (i < glyphs.length) {
			final rule = matchingLigature(glyphs, i, lookup);
			if (rule == null) {
				result.push(glyphs[i++]);
			} else {
				result.push(rule.replacement);
				i += 1 + rule.following.length;
			}
		}
		return result;
	}
}
