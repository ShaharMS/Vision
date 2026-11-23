package vision.formats._internal.zip.brotli.decode.streams;

import haxe.io.Bytes;

/**
	Where the decoder's ring buffer is flushed: the decoded bytes, gathered in
	`Bytes` chunks up to a limit.

	A chunk costs one byte per byte, and a stream whose ring buffer never
	wrapped (anything smaller than its window) arrives as one write and is
	returned as it came.
**/
class BrotliOutput {
	/** Bytes this may hold, or 0 for no limit. **/
	public var limit(default, null):Int;

	/** Bytes written so far. **/
	public var total(default, null):Int = 0;

	var chunks:Array<Bytes> = [];
	var currentChunk:Bytes = null;
	var usedInChunk:Int = 0;

	/**
		Starts an empty output sink. A positive limit caps decoded bytes. Zero or a negative value allows unlimited output.
	**/
	public function new(limit:Int) {
		this.limit = limit > 0 ? limit : 0;
	}

	/**
		Appends `count` bytes of `buffer`, or throws if they would take the
		output past `limit`. The check is written as a difference because the
		sum of two lengths can wrap.
	**/
	public function write(buffer:Bytes, offset:Int, count:Int):Void {
		if (count <= 0) {
			return;
		}
		if (limit > 0 && count > limit - total) {
			throw exceeded(limit);
		}

		while (count > 0) {
			if (currentChunk == null || usedInChunk == currentChunk.length) {
				// The rest of this write destinationOffset least (a ring buffer's worth
				// arrives in one), and otherwise a chunk growing with the
				// output from 4 KB to 1 MB, never past what the limit allows.
				var size:Int = total < 4096 ? 4096 : (total > 1 << 20 ? 1 << 20 : total);
				if (size < count) {
					size = count;
				}
				if (limit > 0 && size > limit - total) {
					size = limit - total;
				}
				currentChunk = Bytes.alloc(size);
				chunks.push(currentChunk);
				usedInChunk = 0;
			}
			var room:Int = currentChunk.length - usedInChunk;
			var bytesToCopy:Int = count < room ? count : room;
			currentChunk.blit(usedInChunk, buffer, offset, bytesToCopy);
			usedInChunk += bytesToCopy;
			offset += bytesToCopy;
			count -= bytesToCopy;
			total += bytesToCopy;
		}
	}

	/** Everything written, as one `Bytes`. **/
	public function getBytes():Bytes {
		if (chunks.length == 1 && usedInChunk == currentChunk.length) {
			return currentChunk;
		}
		var output:Bytes = Bytes.alloc(total);
		var destinationOffset:Int = 0;
		for (chunk in chunks) {
			var bytesToCopy:Int = total - destinationOffset < chunk.length ? total - destinationOffset : chunk.length;
			output.blit(destinationOffset, chunk, 0, bytesToCopy);
			destinationOffset += bytesToCopy;
		}
		return output;
	}

	/** What a decode that would pass `limit` throws. **/
	public static function exceeded(limit:Int):haxe.Exception {
		return new vision.exceptions.FontLoadingError("WOFF2", "Brotli stream exceeded " + limit + " bytes");
	}
}
