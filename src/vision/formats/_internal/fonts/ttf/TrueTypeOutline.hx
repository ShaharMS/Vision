package vision.formats._internal.fonts.ttf;

import haxe.ds.IntMap;
import vision.exceptions.FontLoadingError;
import vision.formats._internal.fonts.FontTable;
import vision.formats._internal.fonts.FontData.FontPoint;

/**
	Reads outlines from the TrueType glyf table. The loca table identifies each
	glyph’s byte interval. A simple glyph stores contour ends, point flags, and
	coordinate deltas. A composite glyph places other glyphs with component
	transforms. Decoding produces contour points in font design units.
**/
@:noCompletion
class TrueTypeOutline {
	final family:String;
	final glyphTable:FontTable;
	final offsets:Array<Int>;
	final variations:Null<GlyphVariations>;
	final advanceDeltas = new IntMap<Float>();
	final outlines = new IntMap<Array<Array<FontPoint>>>();

	/**
		Stores outline data and the short or long offset layout selected by the font header.
	**/
	public function new(family:String, glyphTable:FontTable, locationTable:FontTable, glyphCount:Int, indexFormat:Int, ?variations:GlyphVariations) {
		this.family = family;
		this.glyphTable = glyphTable;
		this.variations = variations;
		offsets = [for (i in 0...glyphCount + 1) indexFormat == 0 ? locationTable.u16(i * 2) * 2 : locationTable.u32(i * 4)];
		for (i in 0...glyphCount)
			if (offsets[i] > offsets[i + 1] || offsets[i + 1] > glyphTable.length)
				throw invalid("Invalid glyph offsets.");
	}

	/**
		Finds the byte range for a glyph, returns empty contours for an empty range, and dispatches to the simple or composite reader.
	**/
	public function read(id:Int, depth:Int = 0):Array<Array<FontPoint>> {
		final saved = outlines.get(id);
		if (saved != null) return saved;
		if (id < 0 || id >= offsets.length - 1 || depth > 16) throw invalid("Invalid composite glyph.");
		final length = offsets[id + 1] - offsets[id];
		if (length == 0) {
			if (variations != null) advanceDeltas.set(id, variations.apply(id, 0).advance);
			final empty:Array<Array<FontPoint>> = [];
			outlines.set(id, empty);
			return empty;
		}
		final data = glyphTable.slice(offsets[id], length);
		final count = data.i16(0);
		final contours = count >= 0 ? simpleOutline(data, id, count) : compositeOutline(data, id, depth);
		outlines.set(id, contours);
		return contours;
	}

	/** Uses the horizontal phantom points to obtain an advance delta when HVAR is absent. **/
	public function advanceDelta(id:Int):Float {
		if (variations == null) return 0.0;
		if (!advanceDeltas.exists(id)) read(id);
		return advanceDeltas.get(id);
	}

	/**
		Expands repeated flags, accumulates x and y deltas, and splits the resulting points at the stored contour boundaries.
	**/
	function simpleOutline(data:FontTable, glyph:Int, count:Int):Array<Array<FontPoint>> {
		if (count == 0) {
			if (variations != null) advanceDeltas.set(glyph, variations.apply(glyph, 0).advance);
			return [];
		}
		final ends = [for (i in 0...count) data.u16(10 + i * 2) + 1];
		var byteOffset = 10 + count * 2;
		byteOffset += 2 + data.u16(byteOffset);
		final size = ends[count - 1];
		final flags:Array<Int> = [];
		while (flags.length < size) {
			final flag = data.u8(byteOffset++);
			final repeat = (flag & 8) != 0 ? data.u8(byteOffset++) + 1 : 1;
			if (flags.length + repeat > size) throw invalid("Invalid glyph point flags.");
			for (_ in 0...repeat) flags.push(flag);
		}
		final coordinates:Array<Array<Int>> = [];
		for (axis in 0...2) {
			final shortMask = 2 << axis;
			final sameMask = 16 << axis;
			final values:Array<Int> = [];
			var value = 0;
			for (flag in flags) {
				if ((flag & shortMask) != 0) {
					final delta = data.u8(byteOffset++);
					value += (flag & sameMask) != 0 ? delta : -delta;
				} else if ((flag & sameMask) == 0) {
					value += data.i16(byteOffset);
					byteOffset += 2;
				}
				values.push(value);
			}
			coordinates.push(values);
		}
		final points:Array<FontPoint> = [
			for (index in 0...size) {x: coordinates[0][index], y: coordinates[1][index], onCurve: (flags[index] & 1) != 0}
		];
		var start = 0;
		for (end in ends) {
			if (end <= start || end > size) throw invalid("Invalid glyph contour.");
			start = end;
		}
		if (variations != null) {
			final adjustment = variations.apply(glyph, size, points, ends);
			advanceDeltas.set(glyph, adjustment.advance);
			for (index in 0...size) {
				final point = points[index];
				points[index] = {x: point.x + adjustment.x[index], y: point.y + adjustment.y[index], onCurve: point.onCurve};
			}
		}
		start = 0;
		final contours = [];
		for (end in ends) {
			contours.push(points.slice(start, end));
			start = end;
		}
		return contours;
	}

	/**
		Reads referenced component glyphs recursively and applies each component transform and supported placement offsets.
	**/
	function compositeOutline(data:FontTable, glyph:Int, depth:Int):Array<Array<FontPoint>> {
		final contours:Array<Array<FontPoint>> = [];
		final points:Array<FontPoint> = [];
		var byteOffset = 10;
		var flags:Int;
		final components = [];
		do {
			flags = data.u16(byteOffset);
			final id = data.u16(byteOffset + 2);
			byteOffset += 4;
			final words = (flags & 1) != 0;
			final offset = (flags & 2) != 0;
			final first = words ? (offset ? data.i16(byteOffset) : data.u16(byteOffset)) : (offset ? data.i8(byteOffset) : data.u8(byteOffset));
			byteOffset += words ? 2 : 1;
			final second = words ? (offset ? data.i16(byteOffset) : data.u16(byteOffset)) : (offset ? data.i8(byteOffset) : data.u8(byteOffset));
			byteOffset += words ? 2 : 1;
			var a = 1.0, b = 0.0, c = 0.0, d = 1.0;
			if ((flags & 8) != 0) {
				a = d = data.i16(byteOffset) / 16384;
				byteOffset += 2;
			} else if ((flags & 64) != 0) {
				a = data.i16(byteOffset) / 16384;
				d = data.i16(byteOffset + 2) / 16384;
				byteOffset += 4;
			} else if ((flags & 128) != 0) {
				a = data.i16(byteOffset) / 16384;
				b = data.i16(byteOffset + 2) / 16384;
				c = data.i16(byteOffset + 4) / 16384;
				d = data.i16(byteOffset + 6) / 16384;
				byteOffset += 8;
			}
			components.push({flags: flags, glyph: id, first: first, second: second, offset: offset, a: a, b: b, c: c, d: d});
		} while ((flags & 32) != 0);
		final adjustment = variations == null ? null : variations.apply(glyph, components.length);
		var advanceDelta = adjustment == null ? 0.0 : adjustment.advance;
		for (index in 0...components.length) {
			final component = components[index];
			final a = component.a, b = component.b, c = component.c, d = component.d;
			final first = component.first, second = component.second;
			final part = read(component.glyph, depth + 1);
			final transformed:Array<FontPoint> = [];
			for (contour in part)
				for (p in contour) transformed.push({x: a * p.x + c * p.y, y: b * p.x + d * p.y, onCurve: p.onCurve});
			var x:Float = first, y:Float = second;
			if (!component.offset) {
				if (first >= points.length || second >= transformed.length) throw invalid("Invalid composite glyph attachment.");
				x = points[first].x - transformed[second].x;
				y = points[first].y - transformed[second].y;
			} else {
				if (adjustment != null) {
					x += adjustment.x[index];
					y += adjustment.y[index];
				}
				if ((component.flags & 0x0800) != 0) {
					final unscaledX = x;
					x = a * unscaledX + c * y;
					y = b * unscaledX + d * y;
				}
			}
			if (adjustment != null && (component.flags & 0x0200) != 0) advanceDelta = advanceDeltas.get(component.glyph) * a;
			if (points.length + transformed.length > 65536) throw invalid("Composite glyph has too many points.");
			var index = 0;
			for (contour in part) {
				final translated = [];
				for (_ in contour) {
					final p = transformed[index++];
					final point:FontPoint = {x: p.x + x, y: p.y + y, onCurve: p.onCurve};
					translated.push(point);
					points.push(point);
				}
				contours.push(translated);
			}
		}
		if (adjustment != null) advanceDeltas.set(glyph, advanceDelta);
		return contours;
	}

	/**
		Creates a glyph parsing error with the current font family.
	**/
	inline function invalid(reason:String):FontLoadingError {
		return new FontLoadingError(family, reason);
	}
}
