package vision.formats._internal.fonts.ttf;

import vision.exceptions.FontLoadingError;
import vision.formats._internal.fonts.FontData.FontPoint;
import vision.formats._internal.fonts.FontTable;
import vision.formats._internal.fonts.VariationStore;

/**
	TrueType gvar tuples store outline or component deltas for a region of the
	design space. A glyph’s final adjustment is the sum of its weighted tuples.
	Each tuple can name only a few contour points. In that case, interpolation
	uses the original outline to infer deltas between the named points.
**/
@:noCompletion
class GlyphVariations {
	final table:FontTable;
	final coordinates:Array<Float>;
	final sharedTuples:Array<Array<Float>>;
	final offsets:Array<Int>;

	/** Reads the shared peak tuples and each glyph’s byte range. **/
	public function new(table:FontTable, coordinates:Array<Float>, glyphCount:Int) {
		this.table = table;
		this.coordinates = coordinates;
		if (table.u16(0) != 1 || table.u16(2) != 0 || table.u16(4) != coordinates.length || table.u16(12) != glyphCount)
			throw invalid("Invalid gvar header.");
		final sharedOffset = table.u32(8);
		final sharedCount = table.u16(6);
		if (sharedCount > 4096) throw invalid("Too many shared gvar tuples.");
		table.slice(sharedOffset, sharedCount * coordinates.length * 2);
		sharedTuples = [for (index in 0...sharedCount) tuple(table, sharedOffset + index * coordinates.length * 2)];
		final longOffsets = (table.u16(14) & 1) != 0;
		final base = table.u32(16);
		final stride = longOffsets ? 4 : 2;
		offsets = [];
		var previous = 0;
		for (index in 0...glyphCount + 1) {
			final row = 20 + index * stride;
			final relative = longOffsets ? table.u32(row) : table.u16(row) * 2;
			if (relative < previous || relative > table.length - base) throw invalid("Invalid gvar glyph offsets.");
			offsets.push(base + relative);
			previous = relative;
		}
	}

	/** Calculates point deltas and the change in the distance between the horizontal phantom points. **/
	public function apply(glyph:Int, count:Int, ?points:Array<FontPoint>, ?contourEnds:Array<Int>):{x:Array<Float>, y:Array<Float>, advance:Float} {
		final start = offsets[glyph];
		final length = offsets[glyph + 1] - start;
		final pointCount = count + 4;
		final x:Array<Float> = [for (_ in 0...pointCount) 0.0];
		final y:Array<Float> = [for (_ in 0...pointCount) 0.0];
		if (length == 0) return {x: x, y: y, advance: 0.0};
		final data = table.slice(start, length);
		final flags = data.u16(0);
		final dataOffset = data.u16(2);
		if (dataOffset < 4) throw invalid("Invalid gvar tuple data offset.");
		final headers = data.slice(0, dataOffset);
		var dataPosition = dataOffset;
		final shared = new PackedGlyphDeltas(data);
		shared.offset = dataPosition;
		final sharedPoints = (flags & 0x8000) != 0 ? shared.readPoints(pointCount) : null;
		dataPosition = shared.offset;
		var headerOffset = 4;
		final tupleSize = coordinates.length * 2;
		for (_ in 0...(flags & 0x0fff)) {
			final size = headers.u16(headerOffset);
			final tupleFlags = headers.u16(headerOffset + 2);
			headerOffset += 4;
			final sharedIndex = tupleFlags & 0x0fff;
			final peak = (tupleFlags & 0x8000) != 0 ? tuple(headers, headerOffset) : sharedTuples[sharedIndex];
			if (peak == null) throw invalid("Invalid shared gvar tuple index.");
			if ((tupleFlags & 0x8000) != 0) headerOffset += tupleSize;
			final intermediate = (tupleFlags & 0x4000) != 0;
			final lower = intermediate ? tuple(headers, headerOffset) : null;
			final upper = intermediate ? tuple(headers, headerOffset + tupleSize) : null;
			if (intermediate) headerOffset += tupleSize * 2;
			final bytes = data.slice(dataPosition, size);
			dataPosition += size;
			var weight = 1.0;
			for (axis in 0...coordinates.length) {
				final center = peak[axis];
				weight *= VariationStore.axisWeight(coordinates[axis],
					lower == null ? Math.min(center, 0) : lower[axis], center, upper == null ? Math.max(center, 0) : upper[axis]);
			}
			if (weight == 0) continue;
			final packed = new PackedGlyphDeltas(bytes);
			final selected = (tupleFlags & 0x2000) != 0 ? packed.readPoints(pointCount) : sharedPoints;
			final deltaCount = selected == null ? pointCount : selected.length;
			final tupleX = packed.readDeltas(deltaCount);
			final tupleY = packed.readDeltas(deltaCount);
			for (index in 0...deltaCount) {
				final point = selected == null ? index : selected[index];
				x[point] += tupleX[index] * weight;
				y[point] += tupleY[index] * weight;
			}
			if (selected != null && points != null) {
				infer(points, contourEnds, selected, tupleX, x, weight, true);
				infer(points, contourEnds, selected, tupleY, y, weight, false);
			}
		}
		return {x: x, y: y, advance: x[count + 1] - x[count]};
	}

	/** Reads the signed fractional coordinates in a peak or boundary tuple. **/
	function tuple(data:FontTable, offset:Int):Array<Float> {
		return [for (axis in 0...coordinates.length) data.i16(offset + axis * 2) / 16384.0];
	}

	/**
		Walks each closed contour between consecutive points with explicit deltas.
		Points outside the reference coordinate interval inherit its nearest end
		delta. The other points interpolate in original coordinate space.
	**/
	static function infer(points:Array<FontPoint>, ends:Array<Int>, selected:Array<Int>, deltas:Array<Float>,
		output:Array<Float>, weight:Float, horizontal:Bool):Void {
		var start = 0;
		var first = 0;
		for (end in ends) {
			var limit = first;
			while (limit < selected.length && selected[limit] < end) limit++;
			if (first < limit) {
				for (reference in first...limit) {
					final next = reference + 1 == limit ? first : reference + 1;
					final from = selected[reference];
					final to = selected[next];
					final startValue = horizontal ? points[from].x : points[from].y;
					final endValue = horizontal ? points[to].x : points[to].y;
					var point = from + 1 == end ? start : from + 1;
					while (point != to) {
						final value = horizontal ? points[point].x : points[point].y;
						final delta = if (startValue == endValue) deltas[reference] == deltas[next] ? deltas[reference] : 0.0
						else {
							final proportion = Math.max(0, Math.min(1, (value - startValue) / (endValue - startValue)));
							deltas[reference] + proportion * (deltas[next] - deltas[reference]);
						};
						output[point] += delta * weight;
						point = point + 1 == end ? start : point + 1;
					}
				}
			}
			start = end;
			first = limit;
		}
	}

	static function invalid(reason:String):FontLoadingError return new FontLoadingError("TrueType", reason);
}

/** Cursor for the run-encoded point numbers and signed deltas inside one tuple. **/
private class PackedGlyphDeltas {
	final data:FontTable;
	public var offset = 0;

	public function new(data:FontTable) this.data = data;

	/** Reads strictly increasing point numbers. A count of zero means all points. **/
	public function readPoints(pointCount:Int):Null<Array<Int>> {
		var count = data.u8(offset++);
		if ((count & 0x80) != 0) count = ((count & 0x7f) << 8) | data.u8(offset++);
		if (count == 0) return null;
		if (count > pointCount) throw new FontLoadingError("TrueType", "Too many gvar points.");
		final points = [];
		var point = 0;
		while (points.length < count) {
			final control = data.u8(offset++);
			final length = (control & 0x7f) + 1;
			if (length > count - points.length) throw new FontLoadingError("TrueType", "Invalid gvar point run.");
			for (_ in 0...length) {
				final wide = (control & 0x80) != 0;
				final difference = wide ? data.u16(offset) : data.u8(offset);
				offset += wide ? 2 : 1;
				point += difference;
				if (point >= pointCount || (points.length != 0 && difference == 0))
					throw new FontLoadingError("TrueType", "Invalid gvar point number.");
				points.push(point);
			}
		}
		return points;
	}

	/** Expands zero, signed byte, and signed word runs. **/
	public function readDeltas(count:Int):Array<Float> {
		final values:Array<Float> = [];
		while (values.length < count) {
			final control = data.u8(offset++);
			final length = (control & 0x3f) + 1;
			if (length > count - values.length) throw new FontLoadingError("TrueType", "Invalid gvar delta run.");
			for (_ in 0...length) {
				switch control >> 6 {
					case 0: values.push(data.i8(offset++));
					case 1:
						values.push(data.i16(offset));
						offset += 2;
					case 2, 3: values.push(0.0);
				}
			}
		}
		return values;
	}
}
