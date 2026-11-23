package vision.formats._internal.images.webp;

import haxe.io.Bytes;
import haxe.io.BytesOutput;
import vision.exceptions.ImageLoadingFailed;

/**
	Reads low-bit-first fields from a bounded lossless WebP payload.
**/
@:noCompletion
class WebpBits {
	final input:Bytes;
	var position:Int;
	final end:Int;
	var buffer = 0;
	var bits = 0;

	/**
		Starts reading at the given byte offset and caps reads at the exclusive end.
	**/
	public function new(input:Bytes, start:Int, end:Int) {
		this.input = input;
		position = start;
		this.end = end;
	}

	/**
		Refills the bit buffer from whole bytes and returns the requested low bits. Raises a loading error if the payload ends first.
	**/
	public function read(count:Int):Int {
		while (bits < count) {
			if (position >= end) throw new ImageLoadingFailed(WEBP, "Truncated lossless WebP data.");
			buffer |= input.get(position++) << bits;
			bits += 8;
		}
		final result = buffer & ((1 << count) - 1);
		buffer >>>= count;
		bits -= count;
		return result;
	}
}

/**
	Accumulates low-bit-first fields and emits complete bytes as they become available.
**/
@:noCompletion
class WebpBitWriter {
	final output = new BytesOutput();
	var buffer = 0;
	var bits = 0;

	/** Starts an empty bitstream. **/
	public function new() {}

	/**
		Appends the given value using count bits, with the least significant bit first.
	**/
	public function write(value:Int, count:Int):Void {
		buffer |= value << bits;
		bits += count;
		while (bits >= 8) {
			output.writeByte(buffer & 255);
			buffer >>>= 8;
			bits -= 8;
		}
	}

	/**
		Flushes any partial final byte and returns the encoded bitstream.
	**/
	public function finish():Bytes {
		if (bits > 0) output.writeByte(buffer);
		return output.getBytes();
	}
}
