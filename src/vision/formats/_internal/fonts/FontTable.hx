package vision.formats._internal.fonts;

import haxe.io.Bytes;
import vision.exceptions.FontLoadingError;

/**
	A bounded view of font bytes, with offsets relative to the start of a table. Multibyte values use big-endian order.
**/
@:noCompletion
class FontTable {
	final bytes:Bytes;
	final start:Int;
	public final length:Int;

	/**
		Wraps an existing byte range. Callers of this constructor provide a valid base range.
	**/
	public function new(bytes:Bytes, start:Int, length:Int) {
		this.bytes = bytes;
		this.start = start;
		this.length = length;
	}

	/**
		Creates a checked child view without copying its bytes.
	**/
	public function slice(offset:Int, size:Int):FontTable {
		check(offset, size);
		return new FontTable(bytes, start + offset, size);
	}

	/**
		Returns a copy of this view’s bytes.
	**/
	public function toBytes():Bytes {
		return bytes.sub(start, length);
	}

	/**
		Reads the four-character table tag at a relative offset.
	**/
	public function tag(offset:Int):String {
		check(offset, 4);
		return bytes.getString(start + offset, 4);
	}

	/**
		Reads an unsigned byte at a relative offset.
	**/
	public function u8(offset:Int):Int {
		check(offset, 1);
		return bytes.get(start + offset);
	}

	/**
		Reads a signed byte, subtracting 256 when its sign bit is set.
	**/
	public inline function i8(offset:Int):Int {
		final value = u8(offset);
		return value < 128 ? value : value - 256;
	}

	/**
		Reads two big-endian bytes as an unsigned integer.
	**/
	public inline function u16(offset:Int):Int {
		return (u8(offset) << 8) | u8(offset + 1);
	}

	/**
		Reads two big-endian bytes and interprets them as signed two’s complement.
	**/
	public inline function i16(offset:Int):Int {
		final value = u16(offset);
		return value < 32768 ? value : value - 65536;
	}

	/**
		Reads four big-endian bytes as a nonnegative Int. Rejects values whose highest bit is set.
	**/
	public function u32(offset:Int):Int {
		final high = u16(offset);
		if (high >= 32768) throw new FontLoadingError("Font", "Unsupported unsigned font value.");
		return (high << 16) | u16(offset + 2);
	}

	/**
		Rejects reads or slices that cross the range boundaries.
	**/
	inline function check(offset:Int, size:Int):Void {
		if (offset < 0 || size < 0 || offset > length - size) throw new FontLoadingError("Font", "Truncated font table.");
	}
}
