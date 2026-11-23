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
	public function new(gpos:FontTable, gdef:Null<FontTable>, script:String) {
		layout = new OpenTypeLookups(gpos, gdef, script);
	}

	/**
		Builds initial glyph placements, processes kerning and mark rules, and resolves parent attachments.
	**/
	public function position(glyphs:Array<ShapedGlyph>, font:FontData):Array<GlyphPlacement> {
		final placements:Array<GlyphPlacement> = [for (glyph in glyphs) {
			id: glyph.id,
			advance: layout.glyphClass(glyph.id) == MARK_CLASS ? 0 : font.advance(glyph.id),
			x: 0, y: 0
		}];
		final glyphIds = [for (glyph in glyphs) glyph.id];
		final parents = [for (_ in glyphs) -1];
		final origins = [];
		for (lookup in layout.feature("kern"))
			for (i in 0...glyphs.length)
				attach(lookup, glyphs, glyphIds, placements, origins, parents, i, 0, true);
		var pen = 0;
		for (i in 0...glyphs.length) {
			if (i > 0) pen += font.pairAdjustment(glyphs[i - 1].id, glyphs[i].id);
			origins.push(pen);
			pen += placements[i].advance;
		}
		final order = [for (tag in ["mark", "abvm", "blwm", "mkmk"]) for (lookup in layout.feature(tag)) lookup];
		for (lookup in order) {
			for (j in 0...glyphs.length) {
				final i = glyphs[0].rtl ? glyphs.length - 1 - j : j;
				attach(lookup, glyphs, glyphIds, placements, origins, parents, i, 0);
			}
		}
		// Resolve attachments in logical order.
		for (j in 0...glyphs.length) {
			final i = glyphs[j].rtl ? glyphs.length - 1 - j : j;
			final parent = parents[i];
			if (parent < 0) continue;
			placements[i].x += placements[parent].x;
			placements[i].y += placements[parent].y;
		}
		return placements;
	}

	/**
		Attempts a positioning lookup at the given position. Uses the nominal origins and parent links to align matched anchors.
	**/
	function attach(id:Int, glyphs:Array<ShapedGlyph>, glyphIds:Array<Int>, placements:Array<GlyphPlacement>,
		origins:Array<Int>, parents:Array<Int>, index:Int, depth:Int, single:Bool = false):Bool {
		if (depth >= 8) return false;
		final table = layout.table;
		final lookup = layout.lookup(id);
		if (lookup == 0) return false;
		final flags = table.u16(lookup + 2);
		if ((flags & 0xfff0) != 0 || layout.ignored(glyphIds[index], flags)) return false;
		// The run is stored in visual order, so forward logical traversal walks left.
		/**
			Finds the next glyph slot visible to this lookup in the requested direction.
		**/
		function next(from:Int, step:Int, flags:Int):Int {
			final delta = glyphs[index].rtl ? -step : step;
			var i = from + delta;
			while (i >= 0 && i < glyphIds.length && glyphs[i].script == glyphs[index].script) {
				if (!layout.ignored(glyphIds[i], flags)) return i;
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
			if (type == 8 && table.u16(subtableOffset) == 3) {
				final match = layout.context(subtableOffset, glyphIds, index, flags, next);
				if (match == null) continue;
				for (j in 0...table.u16(match.records)) {
					final record = match.records + 2 + j * 4;
					final input = table.u16(record);
					if (input < match.inputs.length)
						attach(table.u16(record + 2), glyphs, glyphIds, placements, origins, parents, match.inputs[input], depth + 1, single);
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
				applyValue(placements[index], value, fields);
				return true;
			}
			if (single && type == 2 && glyphs[index].rtl) {
				final following = next(index, 1, flags);
				if (following < 0) continue;
				final covered = layout.coverage(subtableOffset + table.u16(subtableOffset + 2), glyphIds[index]);
				if (covered < 0) continue;
				final first = table.u16(subtableOffset + 4);
				final second = table.u16(subtableOffset + 6);
				final width = valueSize(first) + valueSize(second);
				var value = -1;
				switch table.u16(subtableOffset) {
					case 1:
						if (covered >= table.u16(subtableOffset + 8)) continue;
						final set = subtableOffset + table.u16(subtableOffset + 10 + covered * 2);
						for (j in 0...table.u16(set)) {
							final record = set + 2 + j * (2 + width);
							if (table.u16(record) == glyphIds[following]) {
								value = record + 2;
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
				applyValue(placements[index], value, first);
				applyValue(placements[following], value + valueSize(first), second);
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
			placements[index].x = origins[base] - origins[index] + table.i16(baseAnchor + 2) - table.i16(markAnchor + 2);
			placements[index].y = table.i16(baseAnchor + 4) - table.i16(markAnchor + 4);
			parents[index] = base;
			return true;
		}
		return false;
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
	function applyValue(placement:GlyphPlacement, offset:Int, fields:Int):Void {
		final table = layout.table;
		var value = offset;
		if ((fields & 1) != 0) {
			placement.x += table.i16(value);
			value += 2;
		}
		if ((fields & 2) != 0) {
			placement.y += table.i16(value);
			value += 2;
		}
		if ((fields & 4) != 0) placement.advance += table.i16(value);
	}
}
