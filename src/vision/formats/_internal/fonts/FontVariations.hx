package vision.formats._internal.fonts;

import vision.ds.specifics.FontAxis;
import vision.exceptions.FontLoadingError;

/** Axis definitions and the design coordinates associated with one font instance. **/
@:noCompletion
class FontVariations {
	public final axes:Array<FontAxis>;
	public final design:Map<String, Float>;
	public final normalized:Array<Float>;
	public final isDefault:Bool;

	/**
		Clamps coordinates to their axis ranges, then maps each axis’s minimum,
		default and maximum to −1, 0 and 1. The optional avar table changes
		the interpolation between those positions to match the font’s design.
	**/
	public function new(fvar:Null<FontTable>, avar:Null<FontTable>, selected:Null<Map<String, Float>>, family:String) {
		axes = [];
		design = new Map();
		normalized = [];
		var nonDefault = false;
		if (fvar != null) {
			if (fvar.u16(0) != 1 || fvar.u16(2) != 0) throw new FontLoadingError(family, "Unsupported fvar version.");
			final offset = fvar.u16(4);
			final count = fvar.u16(8);
			final stride = fvar.u16(10);
			if (count == 0 || stride < 20 || offset < 16 || count > Std.int((fvar.length - offset) / stride))
				throw new FontLoadingError(family, "Invalid fvar axis array.");
			for (index in 0...count) {
				final record = offset + index * stride;
				final tag = fvar.tag(record);
				final minimum = fixed(fvar, record + 4);
				final defaultValue = fixed(fvar, record + 8);
				final maximum = fixed(fvar, record + 12);
				if (minimum > defaultValue || defaultValue > maximum || design.exists(tag))
					throw new FontLoadingError(family, 'Invalid variation axis "$tag".');
				axes.push({tag: tag, minimum: minimum, defaultValue: defaultValue, maximum: maximum, hidden: (fvar.u16(record + 16) & 1) != 0});
				final value = selected != null && selected.exists(tag) ? selected.get(tag) : defaultValue;
				if (!Math.isFinite(value)) throw new FontLoadingError(family, 'Axis "$tag" requires a finite coordinate.');
				final clamped = Math.max(minimum, Math.min(maximum, value));
				design.set(tag, clamped);
				nonDefault = nonDefault || clamped != defaultValue;
				normalized.push(clamped == defaultValue ? 0.0 : (clamped - defaultValue) / (clamped < defaultValue ? defaultValue - minimum : maximum - defaultValue));
			}
		}
		if (selected != null)
			for (tag in selected.keys())
				if (!design.exists(tag)) throw new FontLoadingError(family, 'Unknown variation axis "$tag".');
		isDefault = !nonDefault;
		if (nonDefault && avar != null) remap(avar, family);
		for (axis in 0...normalized.length) normalized[axis] = Math.round(normalized[axis] * 16384.0) / 16384.0;
	}

	/** Reads a signed OpenType 16.16 design coordinate. **/
	static inline function fixed(table:FontTable, offset:Int):Float return table.i16(offset) + table.u16(offset + 2) / 65536.0;

	/** Interpolates each axis between the adjacent mapping entries. **/
	function remap(table:FontTable, family:String):Void {
		final version = table.u16(0);
		if ((version != 1 && version != 2) || table.u16(2) != 0 || table.u16(6) != normalized.length)
			throw new FontLoadingError(family, "Unsupported avar table.");
		var offset = 8;
		for (axis in 0...normalized.length) {
			final count = table.u16(offset);
			offset += 2;
			table.slice(offset, count * 4);
			final coordinate = normalized[axis];
			var previousFrom = -2.0, previousTo = -2.0;
			var output = coordinate;
			var hasOrigin = false;
			for (index in 0...count) {
				final from = table.i16(offset) / 16384.0;
				final to = table.i16(offset + 2) / 16384.0;
				offset += 4;
				if (from <= previousFrom || to < previousTo || from < -1 || from > 1 || to < -1 || to > 1
					|| (index == 0 && (from != -1 || to != -1)) || (index == count - 1 && (from != 1 || to != 1)))
					throw new FontLoadingError(family, "Invalid avar segment map.");
				if (from == 0 && to == 0) hasOrigin = true;
				if (index > 0 && previousFrom <= coordinate && coordinate <= from)
					output = previousTo + (to - previousTo) * (coordinate - previousFrom) / (from - previousFrom);
				previousFrom = from;
				previousTo = to;
			}
			if (count != 0 && !hasOrigin) throw new FontLoadingError(family, "Missing avar origin.");
			normalized[axis] = output;
		}
		if (version == 2) {
			final indexMap = table.u32(offset);
			final storeOffset = table.u32(offset + 4);
			if (storeOffset != 0) {
				final store = new VariationStore(table, storeOffset, normalized, family);
				for (axis in 0...normalized.length) {
					final index = VariationStore.mappedIndex(table, indexMap, axis);
					final delta = index == null ? 0.0 : store.delta(index.outer, index.inner);
					normalized[axis] = Math.max(-1, Math.min(1, normalized[axis] + delta / 16384.0));
				}
			}
		}
	}
}
