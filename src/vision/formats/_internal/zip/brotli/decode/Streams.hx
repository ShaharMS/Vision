package vision.formats._internal.zip.brotli.decode;

import vision.formats._internal.zip.brotli.decode.streams.BrotliOutput;
import haxe.io.Bytes;

/**
	Writes decoded byte ranges to the output sink, which enforces the caller’s byte limit.
**/
class Streams
{
	/* Writes len bytes of buf to the output, or throws past its limit. */
	/**
		Writes an exact byte range to the output and returns its length. The output limit is enforced by BrotliOutput.
	**/
	static public inline function BrotliWrite(out:BrotliOutput, buf:Bytes, buf_off:Int, len:Int):Int {
		out.write(buf, buf_off, len);
		return len;
	}
}
