package vision.formats._internal.fonts;

import vision.exceptions.FontLoadingError;

/**
	An OpenType item variation store evaluated at one normalized location.
	A region’s influence is the product of its per-axis weights. Each axis
	ramps from zero at the start to one at the peak, and back to zero at the
	end. A zero peak leaves that axis unrestricted.
**/
@:noCompletion
class VariationStore {
	final data:FontTable;
	final regions:Array<Float>;
	final offsets:Array<Int>;
	final family:String;

	/** Reads the region list and locates the delta groups without copying their rows. **/
	public function new(table:FontTable, offset:Int, coordinates:Null<Array<Float>>, family:String) {
		this.family = family;
		data = table.slice(offset, table.length - offset);
		if (data.u16(0) != 1) throw invalid("Unsupported item variation store.");
		final list = data.u32(2);
		final axisCount = data.u16(list);
		final regionCount = data.u16(list + 2);
		if (axisCount == 0 || (coordinates != null && axisCount != coordinates.length)
			|| regionCount > Std.int((data.length - list - 4) / (axisCount * 6)))
			throw invalid("Invalid variation region array.");
		regions = [for (region in 0...regionCount) {
			var weight = 1.0;
			for (axis in 0...axisCount) {
				final record = list + 4 + (region * axisCount + axis) * 6;
				weight *= axisWeight(coordinates == null ? 0.0 : coordinates[axis],
					data.i16(record) / 16384.0, data.i16(record + 2) / 16384.0, data.i16(record + 4) / 16384.0);
			}
			weight;
		}];
		offsets = [for (index in 0...data.u16(6)) data.u32(8 + index * 4)];
	}

	/** Returns each delta group’s region weights, used directly by CFF2 blends. **/
	public function blendWeights():Array<Array<Float>> {
		return [for (offset in offsets) {
			if (data.u16(offset) != 0 || data.u16(offset + 2) != 0) throw invalid("Invalid CFF2 blend data.");
			[for (index in 0...data.u16(offset + 4)) regionWeight(data.u16(offset + 6 + index * 2))];
		}];
	}

	/** Multiplies the requested row’s deltas by their region weights and adds the contributions. **/
	public function delta(outer:Int, inner:Int):Float {
		if (outer < 0 || outer >= offsets.length) throw invalid("Invalid variation delta group.");
		final offset = offsets[outer];
		final itemCount = data.u16(offset);
		final wordFlags = data.u16(offset + 2);
		final regionCount = data.u16(offset + 4);
		final wideCount = wordFlags & 0x7fff;
		final narrowSize = (wordFlags & 0x8000) != 0 ? 2 : 1;
		if (inner < 0 || inner >= itemCount || wideCount > regionCount) throw invalid("Invalid variation delta row.");
		final start = offset + 6 + regionCount * 2;
		final stride = (regionCount + wideCount) * narrowSize;
		if (stride > 0 && itemCount > Std.int((data.length - start) / stride)) throw invalid("Truncated variation delta rows.");
		var cursor = start + stride * inner;
		var total = 0.0;
		for (index in 0...regionCount) {
			final size = index < wideCount ? narrowSize * 2 : narrowSize;
			final value:Float = size == 1 ? data.i8(cursor) : size == 2 ? data.i16(cursor) : data.i16(cursor) * 65536.0 + data.u16(cursor + 2);
			total += value * regionWeight(data.u16(offset + 6 + index * 2));
			cursor += size;
		}
		return total;
	}

	/** Resolves an index map entry. Without a map, item numbers are direct row indices. **/
	public static function mappedIndex(table:FontTable, offset:Int, item:Int):Null<{outer:Int, inner:Int}> {
		if (offset == 0) return {outer: 0, inner: item};
		final format = table.u8(offset);
		final flags = table.u8(offset + 1);
		if (format > 1 || (flags & 0xc0) != 0) throw new FontLoadingError("Font", "Invalid variation index map.");
		final count = format == 0 ? table.u16(offset + 2) : table.u32(offset + 2);
		if (count == 0) return null;
		final size = ((flags >> 4) & 3) + 1;
		final innerBits = (flags & 15) + 1;
		if (innerBits > size * 8) throw new FontLoadingError("Font", "Invalid variation index width.");
		final start = offset + (format == 0 ? 4 : 6);
		if (count > Std.int((table.length - start) / size)) throw new FontLoadingError("Font", "Truncated variation index map.");
		final record = start + (item < count ? item : count - 1) * size;
		var packed = 0;
		for (byte in 0...size) packed = (packed << 8) | table.u8(record + byte);
		return packed == -1 ? null : {outer: packed >>> innerBits, inner: packed & ((1 << innerBits) - 1)};
	}

	/** Evaluates one triangular region axis, ignoring unrestricted or invalid triples per OpenType. **/
	public static inline function axisWeight(coordinate:Float, start:Float, peak:Float, end:Float):Float {
		return peak == 0 || start > peak || peak > end || (start < 0 && end > 0) || coordinate == peak ? 1.0
			: coordinate <= start || coordinate >= end ? 0.0
			: coordinate < peak ? (coordinate - start) / (peak - start) : (end - coordinate) / (end - peak);
	}

	inline function regionWeight(index:Int):Float {
		if (index >= regions.length) throw invalid("Invalid variation region index.");
		return regions[index];
	}

	inline function invalid(reason:String):FontLoadingError return new FontLoadingError(family, reason);
}
