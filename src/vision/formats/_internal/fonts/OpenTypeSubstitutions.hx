package vision.formats._internal.fonts;

import haxe.ds.IntMap;
import vision.formats._internal.fonts.FontData.FontLigature;

/**
	A glyph slot tracks its source index while OpenType expands, merges, or
	reorders slots. Keeping the object identity lets a contextual lookup keep
	pointing to the correct input even after a previous lookup grows the run.
**/
class SubstitutionGlyph {
	public var id:Int;
	public final source:Int;
	public var component = -1;
	public var substituted = false;
	/** True when a ligature lookup merged input glyphs into this slot. **/
	public var ligated = false;
	/** True for slots after the first output of a multiple substitution. **/
	public var extraOutput = false;

	public function new(id:Int, source:Int) {
		this.id = id;
		this.source = source;
	}
}

/**
	Applies supported OpenType glyph substitutions to a script run. A feature
	selects a list of lookups. A lookup can replace one glyph, collapse a ligature,
	or match surrounding glyphs before applying another lookup. Substitution
	preserves source indices and ligature components while changing the glyph run.
**/
@:noCompletion
class OpenTypeSubstitutions {
	final layout:OpenTypeLookups;
	final font:FontData;
	final ligatures = new IntMap<IntMap<Array<FontLigature>>>();
	static inline var MAX_CONTEXT_DEPTH = 8;

	/**
		Indexes the substitution lookups active for the requested script.
	**/
	public function new(gsub:FontTable, gdef:Null<FontTable>, script:String, font:FontData, ?language:String) {
		layout = new OpenTypeLookups(gsub, gdef, script, font.variations.normalized, language);
		this.font = font;
	}

	/** Applies a feature to the current run. Optional form tags are indexed by source position. **/
	public function apply(tag:String, glyphs:Array<SubstitutionGlyph>, ?formAt:Int->String):Void {
		applyLookups(layout.feature(tag), glyphs, tag, formAt);
	}

	/** Applies a shaping stage in font lookup order, visiting a shared lookup only once. **/
	public function applyGroup(tags:Array<String>, glyphs:Array<SubstitutionGlyph>):Void {
		final seen = new IntMap<Bool>();
		final lookups = [];
		for (tag in tags) for (lookup in layout.feature(tag)) {
			if (seen.exists(lookup)) continue;
			seen.set(lookup, true);
			lookups.push(lookup);
		}
		lookups.sort((first, second) -> first - second);
		applyLookups(lookups, glyphs, "");
	}

	/** Applies distinct required and optional contextual lookups in font order. **/
	public function applyContext(glyphs:Array<SubstitutionGlyph>):Void {
		final required = layout.feature("rclt");
		final lookups = required.concat(layout.feature("calt").filter(id -> !required.contains(id)));
		lookups.sort((a, b) -> a - b);
		applyLookups(lookups, glyphs, "");
	}

	/** Visits the existing slots in lookup order. A multiple substitution's output is not input to the same lookup. **/
	function applyLookups(lookups:Array<Int>, glyphs:Array<SubstitutionGlyph>, tag:String, ?formAt:Int->String):Void {
		for (id in lookups) {
			final lookup = layout.lookup(id);
			if (lookup == 0) continue;
			final type = layout.table.u16(lookup);
			final extension = type == 7 && layout.table.u16(lookup + 4) != 0 ? lookup + layout.table.u16(lookup + 6) : 0;
			final reversed = type == 8 || (extension != 0 && layout.table.u16(extension + 2) == 8);
			var index = reversed ? glyphs.length - 1 : 0;
			while (index >= 0 && index < glyphs.length) {
				final slot = glyphs[index];
				final length = glyphs.length;
				if ((formAt == null || formAt(slot.source) == tag) && applyAt(id, glyphs, index, 0)) slot.substituted = true;
				index += reversed ? -1 : 1 + glyphs.length - length;
			}
		}
	}

	/**
		Attempts one lookup at a glyph position, skipping unsupported flags and enforcing the contextual recursion limit.
	**/
	function applyAt(id:Int, glyphs:Array<SubstitutionGlyph>, index:Int, depth:Int):Bool {
		if (depth >= MAX_CONTEXT_DEPTH || glyphs.length > 65536) return false;
		final table = layout.table;
		final lookup = layout.lookup(id);
		if (lookup == 0) return false;
		final flags = table.u16(lookup + 2);
		final markFilter = layout.markFilter(lookup, flags);
		if (glyphs[index].id < 0 || layout.ignored(glyphs[index].id, flags, markFilter)) return false;
		/**
			Finds the next glyph slot that this lookup does not ignore. Returns -1 at the end of the run.
		**/
		function next(from:Int, step:Int, flags:Int):Int {
			var i = from + step;
			while (i >= 0 && i < glyphs.length) {
				if (!layout.ignored(glyphs[i].id, flags, markFilter)) return i;
				i += step;
			}
			return -1;
		}
		for (i in 0...table.u16(lookup + 4)) {
			var subtableOffset = lookup + table.u16(lookup + 6 + i * 2);
			var type = table.u16(lookup);
			if (type == 7 && table.u16(subtableOffset) == 1) {
				type = table.u16(subtableOffset + 2);
				subtableOffset += table.u32(subtableOffset + 4);
			}
			switch type {
				case 1:
					final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphs[index].id);
					if (covered < 0) continue;
					final replacement = switch table.u16(subtableOffset) {
						case 1: (glyphs[index].id + table.i16(subtableOffset + 4)) & 0xffff;
						case 2: covered < table.u16(subtableOffset + 4) ? table.u16(subtableOffset + 6 + covered * 2) : -1;
						default: -1;
					};
					if (replacement < 0 || replacement >= font.glyphCount) continue;
					glyphs[index].id = replacement;
					return true;
				case 2, 3:
					if (table.u16(subtableOffset) != 1) continue;
					final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphs[index].id);
					if (covered < 0 || covered >= table.u16(subtableOffset + 4)) continue;
					final sequence = subtableOffset + table.u16(subtableOffset + 6 + covered * 2);
					final count = table.u16(sequence);
					if ((type == 3 && count == 0) || (type == 2 && count > 65536 - glyphs.length + 1)) continue;
					final replacements = [for (entry in 0...(type == 3 ? 1 : count)) table.u16(sequence + 2 + entry * 2)];
					if (Lambda.exists(replacements, replacement -> replacement >= font.glyphCount)) continue;
					final slot = glyphs[index];
					slot.id = replacements.length == 0 ? -1 : replacements[0];
					if (replacements.length > 1) slot.ligated = false;
					for (entry in 1...replacements.length) {
						final added = new SubstitutionGlyph(replacements[entry], slot.source);
						added.component = slot.component;
						added.substituted = true;
						added.extraOutput = true;
						glyphs.insert(index + entry, added);
					}
					return true;
				case 4:
					var rules = ligatures.get(subtableOffset);
					if (rules == null) {
						rules = new IntMap();
						font.readLigatureSet(table, subtableOffset, rules);
						ligatures.set(subtableOffset, rules);
					}
					final candidates = rules.get(glyphs[index].id);
					if (candidates == null) continue;
					for (rule in candidates) {
						final matched = [];
						var position = index;
						for (expected in rule.following) {
							position = next(position, 1, flags);
							if (position < 0 || glyphs[position].id != expected) break;
							matched.push(position);
						}
						if (matched.length != rule.following.length) continue;
						glyphs[index].id = rule.replacement;
						glyphs[index].ligated = true;
						// Keep logical indices stable for later contextual rules and fallback.
						var previous = index;
						for (part in 0...matched.length) {
							final position = matched[part];
							for (mark in previous + 1...position)
								if (layout.glyphClass(glyphs[mark].id) == 3) glyphs[mark].component = part;
							glyphs[position].id = -1;
							previous = position;
						}
						var mark = previous + 1;
						while (mark < glyphs.length && layout.glyphClass(glyphs[mark].id) == 3)
							glyphs[mark++].component = matched.length;
						return true;
					}
				case 5, 6:
					final ids = [for (glyph in glyphs) glyph.id];
					final match = layout.context(subtableOffset, ids, index, flags, next, type == 6);
					if (match == null) continue;
					final inputs = [for (position in match.inputs) glyphs[position]];
					for (j in 0...match.count) {
						final record = match.records + j * 4;
						final input = table.u16(record);
						if (input >= inputs.length || inputs[input].id < 0) continue;
						final slot = inputs[input];
						final position = glyphs.indexOf(slot);
						if (position >= 0 && applyAt(table.u16(record + 2), glyphs, position, depth + 1)) slot.substituted = true;
					}
					return true;
				case 8:
					if (table.u16(subtableOffset) != 1) continue;
					final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphs[index].id);
					if (covered < 0) continue;
					var row = subtableOffset + 4;
					var matched = true;
					for (step in [-1, 1]) {
						final count = table.u16(row);
						row += 2;
						var position = index;
						for (_ in 0...count) {
							final coverage = subtableOffset + table.u16(row);
							row += 2;
							if (!matched) continue;
							position = next(position, step, flags);
							matched = position >= 0 && layout.coverage(coverage, glyphs[position].id) >= 0;
						}
					}
					if (!matched || covered >= table.u16(row)) continue;
					final replacement = table.u16(row + 2 + covered * 2);
					if (replacement >= font.glyphCount) continue;
					glyphs[index].id = replacement;
					return true;
				default:
			}
		}
		return false;
	}
}
