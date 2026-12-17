package vision.formats._internal.fonts;

import haxe.ds.IntMap;

/** Input slot indices and the sequence of nested lookup records to apply when a rule matches. **/
private typedef ContextMatch = {inputs:Array<Int>, records:Int, count:Int};

/**
	Shared interpretation of OpenType layout tables. Chooses the requested
	script or the default script, then indexes the active default-language
	features. Coverage entries map glyph IDs to record indices. Class tables
	group glyphs so one rule can match several glyphs.
**/
@:noCompletion
class OpenTypeLookups {
	public final table:FontTable;
	final list:Int;
	final features = new Map<String, Array<Int>>();
	final glyphClasses:Null<FontTable>;
	final markClasses:Null<FontTable>;
	final markSets:Null<FontTable>;
	public final variationStore:Null<VariationStore>;

	/**
		Selects the requested language system within the script when present.
		Otherwise selects the script’s default language and indexes its active features.
	**/
	public function new(table:FontTable, gdef:Null<FontTable>, scriptTag:String, ?coordinates:Array<Float>, ?languageTag:String) {
		this.table = table;
		final classOffset = gdef == null ? 0 : gdef.u16(4);
		glyphClasses = classOffset == 0 ? null : gdef.slice(classOffset, gdef.length - classOffset);
		final markOffset = gdef == null ? 0 : gdef.u16(10);
		markClasses = markOffset == 0 ? null : gdef.slice(markOffset, gdef.length - markOffset);
		final markSetOffset = gdef == null || gdef.u16(2) < 2 ? 0 : gdef.u16(12);
		markSets = markSetOffset == 0 ? null : gdef.slice(markSetOffset, gdef.length - markSetOffset);
		final storeOffset = gdef == null || coordinates == null || coordinates.length == 0 || gdef.u16(2) < 3 ? 0 : gdef.u32(14);
		variationStore = storeOffset == 0 ? null : new VariationStore(gdef, storeOffset, coordinates, "GDEF");
		final scripts = table.u16(4);
		final featureList = table.u16(6);
		list = table.u16(8);
		var script = 0;
		var fallback = 0;
		var legacy = 0;
		final legacyTag = switch scriptTag {
			case "dev2": "deva";
			case "bng2": "beng";
			case "gjr2": "gujr";
			case "gur2": "guru";
			case "knd2": "knda";
			case "mlm2": "mlym";
			case "ory2": "orya";
			case "tml2": "taml";
			case "tel2": "telu";
			case "mym2": "mymr";
			default: "";
		};
		for (i in 0...table.u16(scripts)) {
			final record = scripts + 2 + i * 6;
			final tag = table.tag(record);
			if (tag == scriptTag) script = scripts + table.u16(record + 4);
			else if (tag == legacyTag) legacy = scripts + table.u16(record + 4);
			else if (tag == "DFLT") fallback = scripts + table.u16(record + 4);
		}
		if (script == 0) script = legacy == 0 ? fallback : legacy;
		if (script == 0) return;
		var relativeLanguage = table.u16(script);
		if (languageTag != null)
			for (index in 0...table.u16(script + 2)) {
				final record = script + 4 + index * 6;
				if (table.tag(record) == languageTag) {
					relativeLanguage = table.u16(record + 4);
					break;
				}
			}
		if (relativeLanguage == 0) return;
		final language = script + relativeLanguage;
		final required = table.u16(language + 2);
		final indices = [for (i in 0...table.u16(language + 4)) table.u16(language + 6 + i * 2)];
		if (required != 0xffff) indices.push(required);
		final alternates = featureAlternates(coordinates);
		for (index in indices) {
			if (index >= table.u16(featureList)) continue;
			final record = featureList + 2 + index * 6;
			final tag = table.tag(record);
			final alternate = alternates.get(index);
			final feature = alternate == null ? featureList + table.u16(record + 4) : alternate;
			var lookups = features.get(tag);
			if (lookups == null) features.set(tag, lookups = []);
			for (i in 0...table.u16(feature + 2)) {
				final id = table.u16(feature + 4 + i * 2);
				if (id < table.u16(list) && !lookups.contains(id)) lookups.push(id);
			}
			lookups.sort((a, b) -> a - b);
		}
	}

	/** Resolves the first matching feature variation for the current axes. **/
	function featureAlternates(coordinates:Null<Array<Float>>):IntMap<Int> {
		final matches = new IntMap<Int>();
		if (coordinates == null || coordinates.length == 0 || table.u16(2) < 1) return matches;
		final offset = table.u32(10);
		if (offset == 0 || table.u16(offset) != 1 || table.u16(offset + 2) != 0) return matches;
		final count = table.u32(offset + 4);
		table.slice(offset + 8, count <= (table.length - offset - 8) / 8 ? count * 8 : -1);
		for (index in 0...count) {
			final record = offset + 8 + index * 8;
			final conditions = table.u32(record);
			if (conditions != 0 && !matchesConditions(offset + conditions, coordinates)) continue;
			final relative = table.u32(record + 4);
			if (relative == 0) return matches;
			final substitution = offset + relative;
			if (table.u16(substitution) != 1 || table.u16(substitution + 2) != 0) continue;
			for (entry in 0...table.u16(substitution + 4)) {
				final row = substitution + 6 + entry * 6;
				matches.set(table.u16(row), substitution + table.u32(row + 2));
			}
			return matches;
		}
		return matches;
	}

	/** Checks the normalized axis ranges in a feature’s conjunction of conditions. **/
	function matchesConditions(offset:Int, coordinates:Array<Float>):Bool {
		for (index in 0...table.u16(offset)) {
			final record = offset + table.u32(offset + 2 + index * 4);
			if (table.u16(record) != 1) return false;
			final axis = table.u16(record + 2);
			if (axis >= coordinates.length) return false;
			final value = coordinates[axis] * 16384.0;
			if (value < table.i16(record + 4) || value > table.i16(record + 6)) return false;
		}
		return true;
	}

	/**
		Returns lookup numbers for the requested feature tag, or an empty array when inactive.
	**/
	public function feature(tag:String):Array<Int> {
		final found = features.get(tag);
		return found == null ? [] : found;
	}

	/**
		Resolves a lookup number to a table-relative offset. Returns zero when the lookup number exceeds the list.
	**/
	public function lookup(id:Int):Int return id >= table.u16(list) ? 0 : list + table.u16(list + 2 + id * 2);

	/**
		Returns a glyph’s GDEF category, defaulting to class zero when it is unavailable.
	**/
	public function glyphClass(glyph:Int):Int {
		return glyphClasses == null ? 0 : readClass(glyphClasses, 0, glyph);
	}

	/**
		Reads a glyph class from the class definition at the supplied table-relative offset.
	**/
	public function classAt(offset:Int, glyph:Int):Int return readClass(table, offset, glyph);

	/**
		Looks for the glyph in either a contiguous indexed class table or sorted inclusive ranges.
	**/
	static function readClass(data:FontTable, offset:Int, glyph:Int):Int {
		if (glyph < 0) return 0;
		switch data.u16(offset) {
			case 1:
				final index = glyph - data.u16(offset + 2);
				if (index >= 0 && index < data.u16(offset + 4)) return data.u16(offset + 6 + index * 2);
			case 2:
				for (i in 0...data.u16(offset + 2)) {
					final row = offset + 4 + i * 6;
					if (glyph < data.u16(row)) break;
					if (glyph <= data.u16(row + 2)) return data.u16(row + 4);
				}
			default:
		}
		return 0;
	}

	/** Returns the mark-filter set selected by a lookup, or −1 when the flag is absent. **/
	public function markFilter(lookup:Int, flags:Int):Int {
		return (flags & 0x10) == 0 ? -1 : table.u16(lookup + 6 + table.u16(lookup + 4) * 2);
	}

	/** Applies base, ligature, mark attachment, and mark filtering lookup flags. **/
	public function ignored(glyph:Int, flags:Int, filter:Int = -1):Bool {
		if (glyph == -1) return true;
		final category = glyphClass(glyph);
		if (category >= 1 && category <= 3 && (flags & (1 << category)) != 0) return true;
		if (category != 3) return false;
		if (filter >= 0) {
			if (markSets == null || markSets.u16(0) != 1 || filter >= markSets.u16(2)) return true;
			return coverageIn(markSets, markSets.u32(4 + filter * 4), glyph) < 0;
		}
		final attachment = flags >>> 8;
		return attachment != 0 && (markClasses == null || attachment != readClass(markClasses, 0, glyph));
	}

	/**
		Returns the index of a covered glyph in the table’s ordered coverage, or -1 when uncovered.
	**/
	public function coverage(offset:Int, glyph:Int):Int return coverageIn(table, offset, glyph);

	static function coverageIn(table:FontTable, offset:Int, glyph:Int):Int {
		switch table.u16(offset) {
			case 1:
				var lowerIndex = 0;
				var upperIndex = table.u16(offset + 2);
				while (lowerIndex < upperIndex) {
					final middleIndex = (lowerIndex + upperIndex) >> 1;
					final value = table.u16(offset + 4 + middleIndex * 2);
					if (value == glyph) return middleIndex;
					if (value < glyph) lowerIndex = middleIndex + 1;
					else upperIndex = middleIndex;
				}
			case 2:
				var lowerIndex = 0;
				var upperIndex = table.u16(offset + 2);
				while (lowerIndex < upperIndex) {
					final middleIndex = (lowerIndex + upperIndex) >> 1;
					final row = offset + 4 + middleIndex * 6;
					final first = table.u16(row);
					if (glyph < first) upperIndex = middleIndex;
					else if (glyph > table.u16(row + 2)) lowerIndex = middleIndex + 1;
					else return table.u16(row + 4) + glyph - first;
				}
			default:
		}
		return -1;
	}

	/**
		Matches an OpenType context rule. Formats 1 and 2 store rule sets keyed by
		the first glyph or glyph class. Format 3 supplies a coverage for each
		position. Chained rules add backtrack and lookahead around the input.
	**/
	public function context(subtable:Int, glyphs:Array<Int>, index:Int, flags:Int, next:(Int, Int, Int)->Int, chained:Bool):Null<ContextMatch> {
		final format = table.u16(subtable);
		if (format == 3) return coverageContext(subtable, glyphs, index, flags, next, chained);
		if (format != 1 && format != 2) return null;
		final covered = coverage(subtable + table.u16(subtable + 2), glyphs[index]);
		if (covered < 0) return null;
		final inputClass = format == 2 ? subtable + table.u16(subtable + (chained ? 6 : 4)) : -1;
		final backClass = format == 2 && chained ? subtable + table.u16(subtable + 4) : -1;
		final aheadClass = format == 2 && chained ? subtable + table.u16(subtable + 8) : -1;
		final set = format == 1 ? covered : classAt(inputClass, glyphs[index]);
		final setList = subtable + (format == 1 ? 4 : chained ? 10 : 6);
		if (set >= table.u16(setList)) return null;
		final relative = table.u16(setList + 2 + set * 2);
		if (relative == 0) return null;
		final rules = subtable + relative;
		for (rule in 0...table.u16(rules)) {
			var offset = rules + table.u16(rules + 2 + rule * 2);
			if (chained) {
				final backCount = table.u16(offset);
				offset += 2;
				if (matchFollowing(offset, backCount, glyphs, index, -1, flags, next, subtable, backClass, false) == null) continue;
				offset += backCount * 2;
			}
			final inputCount = table.u16(offset);
			if (inputCount == 0) continue;
			final count = chained ? 0 : table.u16(offset + 2);
			offset += chained ? 2 : 4;
			final rest = matchFollowing(offset, inputCount - 1, glyphs, index, 1, flags, next, subtable, inputClass, false);
			if (rest == null) continue;
			final inputs = [index].concat(rest);
			offset += (inputCount - 1) * 2;
			if (!chained) return {inputs: inputs, records: offset, count: count};
			final aheadCount = table.u16(offset);
			offset += 2;
			if (matchFollowing(offset, aheadCount, glyphs, inputs[inputCount - 1], 1, flags, next, subtable, aheadClass, false) == null) continue;
			offset += aheadCount * 2;
			return {inputs: inputs, records: offset + 2, count: table.u16(offset)};
		}
		return null;
	}

	/** Matches the input and optional surrounding coverages in a format 3 rule. **/
	function coverageContext(subtable:Int, glyphs:Array<Int>, index:Int, flags:Int, next:(Int, Int, Int)->Int, chained:Bool):Null<ContextMatch> {
		var offset = subtable + 2;
		if (chained) {
			final backCount = table.u16(offset);
			offset += 2;
			if (matchFollowing(offset, backCount, glyphs, index, -1, flags, next, subtable, -1, true) == null) return null;
			offset += backCount * 2;
		}
		final inputCount = table.u16(offset);
		if (inputCount == 0) return null;
		final count = chained ? 0 : table.u16(offset + 2);
		offset += chained ? 2 : 4;
		if (coverage(subtable + table.u16(offset), glyphs[index]) < 0) return null;
		final rest = matchFollowing(offset + 2, inputCount - 1, glyphs, index, 1, flags, next, subtable, -1, true);
		if (rest == null) return null;
		final inputs = [index].concat(rest);
		offset += inputCount * 2;
		if (!chained) return {inputs: inputs, records: offset, count: count};
		final aheadCount = table.u16(offset);
		offset += 2;
		if (matchFollowing(offset, aheadCount, glyphs, inputs[inputCount - 1], 1, flags, next, subtable, -1, true) == null) return null;
		offset += aheadCount * 2;
		return {inputs: inputs, records: offset + 2, count: table.u16(offset)};
	}

	/** Walks the visible glyphs and returns the positions matched by a rule segment. **/
	function matchFollowing(offset:Int, count:Int, glyphs:Array<Int>, from:Int, step:Int, flags:Int,
		next:(Int, Int, Int)->Int, subtable:Int, classes:Int, coverages:Bool):Null<Array<Int>> {
		final matched = [];
		var position = from;
		for (index in 0...count) {
			position = next(position, step, flags);
			if (position < 0) return null;
			final expected = table.u16(offset + index * 2);
			final glyph = glyphs[position];
			if (coverages ? coverage(subtable + expected, glyph) < 0 : (classes < 0 ? glyph : classAt(classes, glyph)) != expected) return null;
			matched.push(position);
		}
		return matched;
	}
}
