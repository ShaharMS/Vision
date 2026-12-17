package vision.formats._internal.fonts;

import vision.formats._internal.fonts.TextShaper.ShapedGlyph;

/**
	A glyph ID, its advance, and the horizontal and vertical shifts from its nominal position, in font units.
**/
typedef GlyphPlacement = {
	final id:Int;
	var advance:Int;
	var x:Int;
	var y:Int;
}

/**
	Applies supported OpenType placement rules after characters have been shaped.
	Starts with each glyph’s normal advance, then applies supported pair shifts
	and attaches marks to anchors on a base, ligature component or previous mark.
	Marks inherit placement from the glyphs they attach to so stacked marks stay
	aligned as the base moves.
**/
@:noCompletion
class OpenTypePositioning {
	final layout:OpenTypeLookups;
	static inline var MARK_CLASS = 3;

	/**
		Indexes positioning lookups for the requested script and optional glyph classes.
	**/
	public function new(gpos:FontTable, gdef:Null<FontTable>, script:String, ?coordinates:Array<Float>, ?language:String) {
		layout = new OpenTypeLookups(gpos, gdef, script, coordinates, language);
	}

	/**
		Builds initial glyph placements, processes kerning and mark rules, and resolves parent attachments.
	**/
	public function position(glyphs:Array<ShapedGlyph>, font:FontData):Array<GlyphPlacement> {
		if (glyphs.length == 0) return [];
		final script = glyphs[0].script;
		final zeroMarks = !IndicShaping.supports(script) || script == "mym2";
		final placements:Array<GlyphPlacement> = [for (glyph in glyphs) {
			id: glyph.id,
			advance: zeroMarks && layout.glyphClass(glyph.id) == MARK_CLASS ? 0 : font.advance(glyph.id),
			x: 0, y: 0
		}];
		final glyphIds = [for (glyph in glyphs) glyph.id];
		final parents = [for (_ in glyphs) -1];
		final cursive = [for (_ in glyphs) false];
		final origins = [];
		final rightToLeft = glyphs[0].rtl;
		for (lookup in layout.feature("curs"))
			for (position in 0...glyphs.length) {
				final index = rightToLeft ? glyphs.length - 1 - position : position;
				attach(lookup, glyphs, glyphIds, placements, origins, parents, cursive, index, 0, true);
			}
		final kern = layout.feature("kern");
		final advanceLookups = kern.copy();
		for (feature in ["dist", "abvm", "blwm"])
			for (lookup in layout.feature(feature)) if (!advanceLookups.contains(lookup)) advanceLookups.push(lookup);
		for (lookup in advanceLookups)
			for (position in 0...glyphs.length) {
				final index = rightToLeft ? glyphs.length - 1 - position : position;
				attach(lookup, glyphs, glyphIds, placements, origins, parents, cursive, index, 0, true);
			}
		if (kern.length == 0)
			for (index in 1...glyphs.length) placements[index - 1].advance += font.pairAdjustment(glyphIds[index - 1], glyphIds[index]);
		var pen = 0;
		for (placement in placements) {
			origins.push(pen);
			pen += placement.advance;
		}
		final attachmentLookups = [];
		for (feature in ["mark", "abvm", "blwm", "mkmk"])
			for (lookup in layout.feature(feature)) if (!attachmentLookups.contains(lookup)) attachmentLookups.push(lookup);
		for (lookup in attachmentLookups)
			for (position in 0...glyphs.length) {
				final index = rightToLeft ? glyphs.length - 1 - position : position;
				attach(lookup, glyphs, glyphIds, placements, origins, parents, cursive, index, 0);
			}
		resolveParents(placements, parents, cursive);
		return placements;
	}

	/** Resolves mark and cursive parent chains with an iterative walk for long runs. **/
	static function resolveParents(placements:Array<GlyphPlacement>, parents:Array<Int>, cursive:Array<Bool>):Void {
		final state = [for (_ in parents) 0];
		for (index in 0...parents.length) {
			var current = index;
			final stack:Array<Int> = [];
			while (current >= 0 && state[current] == 0) {
				state[current] = 1;
				stack.push(current);
				current = parents[current];
			}
			if (current >= 0 && state[current] == 1) parents[stack[stack.length - 1]] = -1;
			while (stack.length > 0) {
				final child = stack.pop();
				final parent = parents[child];
				if (parent >= 0) {
					if (!cursive[child]) placements[child].x += placements[parent].x;
					placements[child].y += placements[parent].y;
				}
				state[child] = 2;
			}
		}
	}

	/**
		Attempts a positioning lookup at the given position. Uses the nominal origins and parent links to align matched anchors.
	**/
	function attach(id:Int, glyphs:Array<ShapedGlyph>, glyphIds:Array<Int>, placements:Array<GlyphPlacement>,
		origins:Array<Int>, parents:Array<Int>, cursive:Array<Bool>, index:Int, depth:Int, single:Bool = false):Bool {
		if (depth >= 8) return false;
		final table = layout.table;
		final lookup = layout.lookup(id);
		if (lookup == 0) return false;
		final flags = table.u16(lookup + 2);
		final markFilter = layout.markFilter(lookup, flags);
		if (layout.ignored(glyphIds[index], flags, markFilter)) return false;
		// The run is stored in visual order, so forward logical traversal walks left.
		/**
			Finds the next glyph slot visible to this lookup in the requested direction.
		**/
		function next(from:Int, step:Int, flags:Int):Int {
			final delta = glyphs[index].rtl ? -step : step;
			var i = from + delta;
			while (i >= 0 && i < glyphIds.length && glyphs[i].script == glyphs[index].script) {
				if (!layout.ignored(glyphIds[i], flags, markFilter)) return i;
				i += delta;
			}
			return -1;
		}
		for (i in 0...table.u16(lookup + 4)) {
			var subtableOffset = lookup + table.u16(lookup + 6 + i * 2);
			var type = table.u16(lookup);
			if (type == 9 && table.u16(subtableOffset) == 1) {
				type = table.u16(subtableOffset + 2);
				subtableOffset += table.u32(subtableOffset + 4);
			}
			if (type == 7 || type == 8) {
				final match = layout.context(subtableOffset, glyphIds, index, flags, next, type == 8);
				if (match == null) continue;
				for (j in 0...match.count) {
					final record = match.records + j * 4;
					final input = table.u16(record);
					if (input < match.inputs.length)
						attach(table.u16(record + 2), glyphs, glyphIds, placements, origins, parents, cursive, match.inputs[input], depth + 1, single);
				}
				return true;
			}
			if (single && type == 1) {
				final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphIds[index]);
				if (covered < 0) continue;
				final format = table.u16(subtableOffset);
				final fields = table.u16(subtableOffset + 4);
				var value = subtableOffset + 6;
				if (format == 2) {
					if (covered >= table.u16(value)) continue;
					value += 2 + covered * valueSize(fields);
				} else if (format != 1) continue;
				applyValue(placements[index], subtableOffset, value, fields);
				return true;
			}
			if (single && type == 2) {
				final following = next(index, 1, flags);
				if (following < 0) continue;
				final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphIds[index]);
				if (covered < 0) continue;
				final first = table.u16(subtableOffset + 4);
				final second = table.u16(subtableOffset + 6);
				final width = valueSize(first) + valueSize(second);
				var value = -1;
				var valueParent = subtableOffset;
				switch table.u16(subtableOffset) {
					case 1:
						if (covered >= table.u16(subtableOffset + 8)) continue;
						final set = subtableOffset + table.u16(subtableOffset + 10 + covered * 2);
						for (j in 0...table.u16(set)) {
							final record = set + 2 + j * (2 + width);
							if (table.u16(record) == glyphIds[following]) {
								value = record + 2;
								valueParent = set;
								break;
							}
						}
					case 2:
						final a = layout.classAt(subtableOffset + table.u16(subtableOffset + 8), glyphIds[index]);
						final b = layout.classAt(subtableOffset + table.u16(subtableOffset + 10), glyphIds[following]);
						final columns = table.u16(subtableOffset + 14);
						if (a < table.u16(subtableOffset + 12) && b < columns) value = subtableOffset + 16 + (a * columns + b) * width;
					default:
				}
				if (value < 0) continue;
				applyValue(placements[index], valueParent, value, first);
				applyValue(placements[following], valueParent, value + valueSize(first), second);
				return true;
			}
			if (single && type == 3 && table.u16(subtableOffset) == 1) {
				final following = next(index, 1, flags);
				if (following < 0) continue;
				final coverage = subtableOffset + table.u16(subtableOffset + 2);
				final covered = layout.coverage(coverage, glyphIds[index]);
				final nextCovered = layout.coverage(coverage, glyphIds[following]);
				final count = table.u16(subtableOffset + 4);
				if (covered < 0 || covered >= count || nextCovered < 0 || nextCovered >= count) continue;
				final exit = table.u16(subtableOffset + 8 + covered * 4);
				final entry = table.u16(subtableOffset + 6 + nextCovered * 4);
				if (entry == 0 || exit == 0) continue;
				connect(placements, parents, cursive, index, following, subtableOffset + exit, subtableOffset + entry,
					glyphs[index].rtl, (flags & 1) != 0);
				return true;
			}

			if (single) continue;
			if ((type < 4 || type > 6) || table.u16(subtableOffset) != 1) continue;
			final markIndex = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphIds[index]);
			if (markIndex < 0) continue;
			var base = next(index, -1, flags);
			if (type != 6)
				while (base >= 0 && layout.glyphClass(glyphIds[base]) == MARK_CLASS) base = next(base, -1, flags);
			if (base < 0) continue;
			final baseIndex = layout.coverage(subtableOffset + table.u16(subtableOffset + 4), glyphIds[base]);
			if (baseIndex < 0) continue;
			if (type == 6 && glyphs[index].component != glyphs[base].component) continue;
			final classes = table.u16(subtableOffset + 6);
			final markArray = subtableOffset + table.u16(subtableOffset + 8);
			final baseArray = subtableOffset + table.u16(subtableOffset + 10);
			if (markIndex >= table.u16(markArray) || baseIndex >= table.u16(baseArray)) continue;
			final markRecord = markArray + 2 + markIndex * 4;
			final markClass = table.u16(markRecord);
			if (markClass >= classes) continue;
			final markOffset = table.u16(markRecord + 2);
			var anchorTable = baseArray;
			var row = baseIndex;
			if (type == 5) {
				anchorTable += table.u16(baseArray + 2 + baseIndex * 2);
				final count = table.u16(anchorTable);
				if (count == 0) continue;
				final component = glyphs[index].component;
				row = component < 0 || component >= count ? count - 1 : component;
			}
			final baseOffset = table.u16(anchorTable + 2 + (row * classes + markClass) * 2);
			if (markOffset == 0 || baseOffset == 0) continue;
			final markAnchor = markArray + markOffset;
			final baseAnchor = anchorTable + baseOffset;
			placements[index].x = origins[base] - origins[index] + anchorCoordinate(baseAnchor, 0) - anchorCoordinate(markAnchor, 0);
			placements[index].y = anchorCoordinate(baseAnchor, 1) - anchorCoordinate(markAnchor, 1);
			parents[index] = base;
			cursive[index] = false;
			return true;
		}
		return false;
	}

	/**
		Aligns exit and entry anchors. Horizontal changes alter the pen advance.
		Vertical changes form a chain that follows the baseline anchor selected
		by the lookup’s right-to-left bit.
	**/
	function connect(placements:Array<GlyphPlacement>, parents:Array<Int>, cursive:Array<Bool>,
		left:Int, right:Int, exit:Int, entry:Int, rightToLeft:Bool, lastOnBaseline:Bool):Void {
		final exitX = anchorCoordinate(exit, 0), entryX = anchorCoordinate(entry, 0);
		final first = placements[left], second = placements[right];
		if (rightToLeft) {
			first.advance -= exitX + first.x;
			first.x = -exitX;
			second.advance = entryX + second.x;
		} else {
			first.advance = exitX + first.x;
			second.advance -= entryX + second.x;
			second.x = -entryX;
		}
		final child = lastOnBaseline ? left : right;
		final parent = lastOnBaseline ? right : left;
		final shift = anchorCoordinate(entry, 1) - anchorCoordinate(exit, 1);
		placements[child].y = lastOnBaseline ? shift : -shift;
		parents[child] = parent;
		cursive[child] = true;
	}

	/**
		Counts two bytes for each active field in the supported value record bit mask.
	**/
	static function valueSize(fields:Int):Int {
		var width = 0;
		for (bit in 0...8) if ((fields & (1 << bit)) != 0) width += 2;
		return width;
	}

	/**
		Adds the record’s supported horizontal shift, vertical shift, and horizontal advance adjustment.
	**/
	function applyValue(placement:GlyphPlacement, parent:Int, offset:Int, fields:Int):Void {
		final table = layout.table;
		var value = offset;
		for (bit in 0...8) {
			if ((fields & (1 << bit)) == 0) continue;
			final adjustment = bit < 4 ? table.i16(value) : variant(parent, table.u16(value));
			switch (bit & 3) {
				case 0: placement.x += adjustment;
				case 1: placement.y += adjustment;
				case 2: placement.advance += adjustment;
				default:
			}
			value += 2;
		}
	}

	/** Reads one anchor coordinate and its optional variable-font adjustment. **/
	function anchorCoordinate(anchor:Int, axis:Int):Int {
		final table = layout.table;
		final value = table.i16(anchor + 2 + axis * 2);
		return table.u16(anchor) == 3 ? value + variant(anchor, table.u16(anchor + 6 + axis * 2)) : value;
	}

	/** Resolves design-unit adjustments. Device-specific pixel corrections are separate. **/
	function variant(parent:Int, offset:Int):Int {
		if (offset == 0 || layout.variationStore == null) return 0;
		final table = layout.table;
		final record = parent + offset;
		if (table.u16(record + 4) != 0x8000) return 0;
		final outer = table.u16(record), inner = table.u16(record + 2);
		return outer == 0xffff && inner == 0xffff ? 0 : Math.round(layout.variationStore.delta(outer, inner));
	}
}
