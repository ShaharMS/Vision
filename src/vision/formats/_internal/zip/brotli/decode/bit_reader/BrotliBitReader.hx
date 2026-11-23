package vision.formats._internal.zip.brotli.decode.bit_reader;

import haxe.io.Bytes;

/**
	Mutable low-bit-first input state. The four-byte lookahead value holds bytes before the next input index, and a bit offset tracks which bits are spent.
**/
class BrotliBitReader {
	public var val_:UInt; /* pre-fetched bits */
	public var pos_:Int; /* index of the next byte to load into val_ */
	public var bit_pos_:UInt; /* bits of val_ already consumed */

	/** The stream, and the index one past its last byte. **/
	public var input_:Bytes;
	public var end_:Int;

	/**
		Creates reader state to be initialized with a stream.
	**/
	public function new() {}
}
