package vision.formats._internal.images.webp;

// Adapted from golang.org/x/image/vp8, copyright The Go Authors. See VP8-LICENSE.

import vision.ds.ByteArray;

/**
	Reads probability-coded bits from a bounded VP8 byte partition.
	The decoder divides a numeric range according to the supplied probability.
	The encoded value indicates which half contains the next bit. Narrow ranges
	are shifted back up for the next decision, consuming input bits as needed.
**/
@:noCompletion
class Vp8Partition {
	final bytes:ByteArray;
	final end:Int;
	var position:Int;
	var range = 254;
	var bits = 0;
	var available = 0;

	/**
		Starts reading at the inclusive start byte and stops before end.
	**/
	public function new(bytes:ByteArray, start:Int, end:Int) {
		this.bytes = bytes;
		this.end = end;
		position = start;
	}

	/**
		Decodes one boolean with the supplied eight-bit probability for zero. Raises an invalid WebP error if more bytes are needed beyond the partition.
	**/
	public function readBit(probability:Int):Bool {
		if (available < 8) {
			if (position == end) throw WebpContainer.invalid("Truncated VP8 arithmetic partition.");
			bits |= bytes[position++] << (8 - available);
			available += 8;
		}
		final split = ((range * probability) >> 8) + 1;
		final bit = bits >= (split << 8);
		if (bit) {
			range -= split;
			bits -= split << 8;
		} else {
			range = split - 1;
		}
		while (range < 127) {
			range = (range << 1) | 1;
			bits <<= 1;
			available--;
		}
		return bit;
	}

	/**
		Reads count probability-coded bits, most significant first.
	**/
	public function readUint(probability:Int, count:Int):Int {
		var value = 0;
		for (_ in 0...count) value = (value << 1) | (readBit(probability) ? 1 : 0);
		return value;
	}

	/**
		Reads a presence flag, then a magnitude and sign when present. An absent value is zero.
	**/
	public function readOptionalInt(probability:Int, count:Int):Int {
		if (!readBit(probability)) return 0;
		final value = readUint(probability, count);
		return readBit(probability) ? -value : value;
	}
}
