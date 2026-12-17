package vision.formats._internal.fonts;

import haxe.ds.IntMap;
import vision.exceptions.FontLoadingError;
import vision.formats._internal.fonts.otf.CffOutline;
import vision.formats._internal.fonts.ttf.TrueTypeOutline;
import vision.formats._internal.fonts.ttf.GlyphVariations;

/**
	A contour point in font design units. An off-curve point controls a quadratic segment.
**/
typedef FontPoint = {
	final x:Float;
	final y:Float;
	final onCurve:Bool;
}

/**
	Name record identifiers used to select font family and style metadata.
**/
enum abstract FontNameId(Int) to Int {
	var FAMILY = 1;
	var SUBFAMILY = 2;
	var TYPOGRAPHIC_FAMILY = 16;
	var TYPOGRAPHIC_SUBFAMILY = 17;
}

/**
	A replacement glyph and the remaining glyph IDs that must follow the starting glyph.
**/
typedef FontLigature = {
	final following:Array<Int>;
	final replacement:Int;
}

/**
	Parsed font tables for Unicode mapping, metrics, outlines, glyph substitution, and positioning. Readers and decoded outlines are cached for repeated use.
**/
@:noCompletion
class FontData {
	final family:String;
	public final unitsPerEm:Int;
	public final ascent:Int;
	public final descent:Int;
	public final lineGap:Int;
	final tables:Map<String, FontTable>;
	public final variations:FontVariations;
	final horizontalVariation:Null<VariationStore>;
	final horizontalMapOffset:Int;
	final cmap:FontTable;
	public final glyphCount:Int;
	final advances:Array<Int>;
	final trueType:Null<TrueTypeOutline>;
	final cff:Null<CffOutline>;
	final outlines = new IntMap<Array<Array<FontPoint>>>();
	public final ligatures = new IntMap<Array<FontLigature>>();
	final substitutionsByScript = new Map<String, OpenTypeSubstitutions>();
	final positioningByScript = new Map<String, OpenTypePositioning>();
	final kerning = new IntMap<Int>();

	/**
		Validates required metrics, chooses the outline reader, and prepares Unicode mapping and optional layout data.
	**/
	public function new(tables:Map<String, FontTable>, family:String, ?selected:Map<String, Float>) {
		this.family = family;
		this.tables = tables;
		variations = new FontVariations(tables.get("fvar"), tables.get("avar"), selected, family);
		final coordinates = variations.axes.length == 0 ? null : variations.normalized;
		final hvar = variations.isDefault ? null : tables.get("HVAR");
		if (hvar != null && (hvar.u16(0) != 1 || hvar.u16(2) != 0 || hvar.u32(4) == 0))
			throw invalid("Invalid HVAR header.");
		horizontalVariation = hvar == null ? null : new VariationStore(hvar, hvar.u32(4), coordinates, family);
		horizontalMapOffset = hvar == null ? 0 : hvar.u32(8);
		final head = table("head");
		final hhea = table("hhea");
		final maxp = table("maxp");
		final hmtx = table("hmtx");
		final indexFormat = head.i16(50);
		unitsPerEm = head.u16(18);
		final os2 = tables.get("OS/2");
		final typographic = os2 != null && os2.length >= 74 && (os2.u16(62) & 0x80) != 0;
		final metricTable = typographic ? os2 : hhea;
		final baseMetrics = typographic ? 68 : 4;
		final deltas = typographic && !variations.isDefault ? readMetricVariations(tables.get("MVAR"), coordinates) : [0, 0, 0];
		ascent = metricTable.i16(baseMetrics) + deltas[0];
		descent = metricTable.i16(baseMetrics + 2) + deltas[1];
		lineGap = metricTable.i16(baseMetrics + 4) + deltas[2];
		glyphCount = maxp.u16(4);
		final metricCount = hhea.u16(34);
		if (unitsPerEm < 16 || unitsPerEm > 16384 || glyphCount == 0 || metricCount == 0 || metricCount > glyphCount
			|| (indexFormat != 0 && indexFormat != 1))
			throw invalid("Invalid font metrics.");
		advances = [for (i in 0...metricCount) hmtx.u16(i * 4)];
		if (tables.exists("CFF ") || tables.exists("CFF2")) {
			cff = new CffOutline(table(tables.exists("CFF2") ? "CFF2" : "CFF "), family, glyphCount, coordinates);
			trueType = null;
		} else {
			cff = null;
			final gvar = variations.isDefault ? null : tables.get("gvar");
			final glyphVariations = gvar == null ? null : new GlyphVariations(gvar, coordinates, glyphCount);
			trueType = new TrueTypeOutline(family, table("glyf"), table("loca"), glyphCount, indexFormat, glyphVariations);
		}
		cmap = readCharacterMap(table("cmap"));
		if (tables.exists("GSUB")) readLigatures(table("GSUB"));
		if (tables.exists("kern")) readKerning(table("kern"));
	}

	/** Reads MVAR deltas for the typographic ascent, descent, and line gap. **/
	function readMetricVariations(table:Null<FontTable>, coordinates:Null<Array<Float>>):Array<Int> {
		final result = [0, 0, 0];
		if (table == null) return result;
		final stride = table.u16(6);
		final count = table.u16(8);
		final offset = table.u16(10);
		if (table.u16(0) != 1 || table.u16(2) != 0 || stride < 8 || (count != 0 && offset == 0))
			throw invalid("Invalid MVAR header.");
		if (count == 0) return result;
		table.slice(12, count * stride);
		final store = new VariationStore(table, offset, coordinates, family);
		for (index in 0...count) {
			final record = 12 + index * stride;
			final metric = switch table.tag(record) {
				case "hasc": 0;
				case "hdsc": 1;
				case "hlgp": 2;
				default: -1;
			};
			if (metric >= 0) {
				final outer = table.u16(record + 4), inner = table.u16(record + 6);
				if (outer != 0xffff || inner != 0xffff) result[metric] = Math.round(store.delta(outer, inner));
			}
		}
		return result;
	}

	/** Reuses the font tables while creating independent caches and variation state. **/
	public function withAxes(selected:Map<String, Float>):FontData return new FontData(tables, family, selected);

	/**
		Creates and caches the substitution engine for a script. Returns null when the font has no GSUB table.
	**/
	public function substitutionsFor(script:String, ?language:String):Null<OpenTypeSubstitutions> {
		if (!tables.exists("GSUB")) return null;
		final key = language == null ? script : script + language;
		var engine = substitutionsByScript.get(key);
		if (engine == null) {
			engine = new OpenTypeSubstitutions(table("GSUB"), tables.get("GDEF"), script, this, language);
			substitutionsByScript.set(key, engine);
		}
		return engine;
	}

	/**
		Creates and caches the positioning engine for a script. Returns null when the font has no GPOS table.
	**/
	public function positioningFor(script:String, ?language:String):Null<OpenTypePositioning> {
		if (!tables.exists("GPOS")) return null;
		final key = language == null ? script : script + language;
		var engine = positioningByScript.get(key);
		if (engine == null) {
			engine = new OpenTypePositioning(table("GPOS"), tables.get("GDEF"), script, variations.normalized, language);
			positioningByScript.set(key, engine);
		}
		return engine;
	}

	/**
		Chooses a supported Unicode character map, preferring groups that cover supplementary code points over the basic multilingual plane format.
	**/
	function readCharacterMap(map:FontTable):FontTable {
		var best:FontTable = null;
		var bestFormat = 0;
		for (i in 0...map.u16(2)) {
			final entry = 4 + i * 8;
			final platform = map.u16(entry);
			final encoding = map.u16(entry + 2);
			if (platform != 0 && !(platform == 3 && (encoding == 1 || encoding == 10))) continue;
			final start = map.u32(entry + 4);
			final format = map.u16(start);
			if ((format == 4 || format == 12) && format > bestFormat) {
				best = map.slice(start, format == 12 ? map.u32(start + 4) : map.u16(start + 2));
				bestFormat = format;
			}
		}
		if (best == null) throw invalid("No supported Unicode character map.");
		if (bestFormat == 12 && best.u32(12) > Std.int((best.length - 16) / 12))
			throw invalid("Invalid Unicode character map group count.");
		return best;
	}

	/**
		Resolves a Unicode code point to a glyph ID. Zero indicates that the mapping is unavailable.
	**/
	public function glyph(code:Int):Int {
		var id = 0;
		if (cmap.u16(0) == 12) {
			var left = 0;
			var right = cmap.u32(12) - 1;
			while (left <= right) {
				final mid = (left + right) >>> 1;
				final row = 16 + mid * 12;
				final start = cmap.u32(row);
				if (code < start) right = mid - 1;
				else if (code > cmap.u32(row + 4)) left = mid + 1;
				else {
					id = cmap.u32(row + 8) + code - start;
					break;
				}
			}
		} else if (code <= 0xffff) {
			final count = cmap.u16(6) >> 1;
			var left = 0;
			var right = count - 1;
			while (left <= right) {
				final i = (left + right) >>> 1;
				if (code > cmap.u16(14 + i * 2)) {
					left = i + 1;
					continue;
				}
				final start = cmap.u16(16 + count * 2 + i * 2);
				if (code < start) {
					right = i - 1;
					continue;
				}
				final delta = cmap.i16(16 + count * 4 + i * 2);
				final row = 16 + count * 6 + i * 2;
				final range = cmap.u16(row);
				id = range == 0 ? code : cmap.u16(row + range + (code - start) * 2);
				if (id != 0 || range == 0) id = (id + delta) & 0xffff;
				break;
			}
		}
		return id >= 0 && id < glyphCount ? id : 0;
	}

	/**
		Enumerates Unicode code points with supported mappings in the selected character map.
	**/
	public function codePoints():Array<Int> {
		final result = [];
		if (cmap.u16(0) == 12) {
			for (i in 0...cmap.u32(12)) {
				final row = 16 + i * 12;
				final start = cmap.u32(row);
				final end = cmap.u32(row + 4);
				final firstGlyph = cmap.u32(row + 8);
				if (start > end || end > 0x10ffff || firstGlyph >= glyphCount || end - start >= glyphCount - firstGlyph)
					throw invalid("Invalid Unicode character map range.");
				for (code in start...end + 1)
					if (firstGlyph + code - start != 0 && (code < 0xd800 || code > 0xdfff)) result.push(code);
			}
		} else {
			final count = cmap.u16(6) >> 1;
			var previous = -1;
			for (i in 0...count) {
				final start = cmap.u16(16 + count * 2 + i * 2);
				final end = cmap.u16(14 + i * 2);
				if (start <= previous || end < start) throw invalid("Invalid Unicode character map range.");
				previous = end;
				for (code in start...end + 1)
					if ((code < 0xd800 || code > 0xdfff) && glyph(code) != 0) result.push(code);
			}
		}
		return result;
	}

	/**
		Looks up a text name record, trying the preferred name ID before the fallback name ID.
	**/
	public function name(preferred:Int, fallback:Int):Null<String> {
		final data = tables.get("name");
		if (data == null) return null;
		final strings = data.u16(4);
		var best:Null<String> = null;
		var priority = 0;
		for (i in 0...data.u16(2)) {
			final record = 6 + i * 12;
			final platform = data.u16(record);
			final encoding = data.u16(record + 2);
			final language = data.u16(record + 4);
			final id = data.u16(record + 6);
			if ((id != preferred && id != fallback) || (platform != 0 && !(platform == 3 && (encoding == 1 || encoding == 10)))) continue;
			final score = (id == preferred ? 4 : 2) + (language == 0x409 ? 1 : 0);
			if (score <= priority) continue;
			final bytes = data.slice(strings + data.u16(record + 10), data.u16(record + 8));
			final text = new StringBuf();
			var at = 0;
			while (at + 1 < bytes.length) {
				var code = bytes.u16(at);
				at += 2;
				if (code >= 0xd800 && code <= 0xdbff && at + 1 < bytes.length) {
					final low = bytes.u16(at);
					if (low >= 0xdc00 && low <= 0xdfff) {
						code = 0x10000 + ((code - 0xd800) << 10) + low - 0xdc00;
						at += 2;
					}
				}
				if (code != 0 && (code < 0xd800 || code > 0xdfff)) text.add(character(code));
			}
			final decoded = text.toString();
			if (decoded.length == 0) continue;
			best = decoded;
			priority = score;
		}
		return best;
	}

	/**
		Converts a Unicode code point to its Haxe string representation.
	**/
	public static inline function character(code:Int):String {
		return String.fromCharCode(code);
	}

	/**
		Returns the glyph’s horizontal advance in font design units. Glyphs beyond the explicit advance list use the final recorded advance.
	**/
	public function advance(id:Int):Int {
		final base = advances[id < advances.length ? id : advances.length - 1];
		if (horizontalVariation == null) return trueType == null ? base : base + Math.round(trueType.advanceDelta(id));
		final index = VariationStore.mappedIndex(tables.get("HVAR"), horizontalMapOffset, id);
		return index == null ? base : base + Math.round(horizontalVariation.delta(index.outer, index.inner));
	}

	/**
		Reads supported horizontal legacy kerning subtables and combines overlapping pair adjustments according to their override flags.
	**/
	function readKerning(data:FontTable):Void {
		if (data.u16(0) != 0) return;
		var offset = 4;
		for (_ in 0...data.u16(2)) {
			var length = data.u16(offset + 2);
			final coverage = data.u16(offset + 4);
			final horizontal = (coverage >> 8) == 0 && (coverage & 7) == 1;
			if (horizontal) {
				final expected = 14 + data.u16(offset + 6) * 6;
				// Some large legacy kern tables wrap the 16-bit length field.
				if (expected > length && (expected & 0xffff) == length) length = expected;
			}
			final subtable = data.slice(offset, length);
			offset += length;
			if (!horizontal) continue;
			for (i in 0...subtable.u16(6)) {
				final entry = 14 + i * 6;
				final key = (subtable.u16(entry) << 16) | subtable.u16(entry + 2);
				final prior = kerning.get(key);
				final delta = subtable.i16(entry + 4);
				kerning.set(key, prior == null || (coverage & 8) != 0 ? delta : prior + delta);
			}
		}
	}

	/**
		Returns a legacy kern pair adjustment when the active script has no GPOS kern feature.
	**/
	public function pairAdjustment(left:Int, right:Int):Int {
		final value = kerning.get((left << 16) | right);
		return value == null ? 0 : value;
	}

	/**
		Collects supported ligature replacement records for later shaping and glyph representation lookup.
	**/
	function readLigatures(gsub:FontTable):Void {
		final features = gsub.u16(6);
		final lookups = gsub.u16(8);
		final visited = new IntMap<Bool>();
		for (i in 0...gsub.u16(features)) {
			final entry = features + 2 + i * 6;
			if (gsub.tag(entry) != "liga") continue;
			final feature = features + gsub.u16(entry + 4);
			for (j in 0...gsub.u16(feature + 2)) {
				final index = gsub.u16(feature + 4 + j * 2);
				if (index >= gsub.u16(lookups) || visited.exists(index)) continue;
				visited.set(index, true);
				final lookup = lookups + gsub.u16(lookups + 2 + index * 2);
				final type = gsub.u16(lookup);
				for (k in 0...gsub.u16(lookup + 4)) {
					final sub = lookup + gsub.u16(lookup + 6 + k * 2);
					if (type == 4) readLigatureSet(gsub, sub, ligatures);
					else if (type == 7 && gsub.u16(sub) == 1 && gsub.u16(sub + 2) == 4)
						readLigatureSet(gsub, sub + gsub.u32(sub + 4), ligatures);
				}
			}
		}
		for (set in ligatures) set.sort((a, b) -> b.following.length - a.following.length);
	}

	/**
		Expands a coverage table to the ordered glyph IDs used to index its associated records.
	**/
	@:allow(vision.formats._internal.fonts.OpenTypeSubstitutions)
	function coverageGlyphs(data:FontTable, coverage:Int):Array<Int> {
		final glyphs:Array<Int> = [];
		switch data.u16(coverage) {
			case 1:
				for (i in 0...data.u16(coverage + 2)) glyphs.push(data.u16(coverage + 4 + i * 2));
			case 2:
				for (i in 0...data.u16(coverage + 2)) {
					final row = coverage + 4 + i * 6;
					final start = data.u16(row);
					final end = data.u16(row + 2);
					final first = data.u16(row + 4);
					if (first != glyphs.length || end < start || glyphs.length + end - start >= glyphCount)
						throw invalid("Invalid glyph coverage.");
					for (id in start...end + 1) glyphs.push(id);
				}
			default: return [];
		}
		return glyphs;
	}

	/**
		Reads ligature components and replacement IDs into a map keyed by the first glyph.
	**/
	@:allow(vision.formats._internal.fonts.OpenTypeSubstitutions)
	function readLigatureSet(data:FontTable, sub:Int, target:IntMap<Array<FontLigature>>):Void {
		if (data.u16(sub) != 1) return;
		final glyphs = coverageGlyphs(data, sub + data.u16(sub + 2));
		for (i in 0...data.u16(sub + 4)) {
			if (i >= glyphs.length) throw invalid("Invalid ligature set.");
			final set = sub + data.u16(sub + 6 + i * 2);
			final first = glyphs[i];
			var rules = target.get(first);
			if (rules == null) {
				rules = [];
				target.set(first, rules);
			}
			for (j in 0...data.u16(set)) {
				final row = set + data.u16(set + 2 + j * 2);
				final replacement = data.u16(row);
				final count = data.u16(row + 2);
				if (replacement < glyphCount && count > 1)
					rules.push({replacement: replacement, following: [for (k in 1...count) data.u16(row + 2 + k * 2)]});
			}
		}
	}

	/**
		Returns the decoded contours for a glyph ID, decoding and caching them on first access. Coordinates are in font design units.
	**/
	public function outline(id:Int):Array<Array<FontPoint>> {
		if (id < 0 || id >= glyphCount) throw invalid("Invalid glyph index.");
		final saved = outlines.get(id);
		if (saved != null) return saved;
		final contours = cff != null ? cff.outline(id) : trueType.read(id);
		outlines.set(id, contours);
		return contours;
	}

	/**
		Returns a required table by tag or raises a font loading error.
	**/
	function table(tag:String):FontTable {
		final result = tables.get(tag);
		if (result == null) throw invalid('Missing "$tag" table.');
		return result;
	}

	/**
		Adds the current font family to a parsing error.
	**/
	inline function invalid(reason:String):FontLoadingError {
		return new FontLoadingError(family, reason);
	}
}
