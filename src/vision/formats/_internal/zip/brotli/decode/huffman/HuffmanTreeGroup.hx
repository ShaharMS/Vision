package vision.formats._internal.zip.brotli.decode.huffman;
import haxe.ds.Vector;

/** A group of Huffman trees that decode different contexts over the same symbol alphabet. **/
/**
	A group of prefix tables sharing an alphabet. Offsets locate the individual trees in their backing storage.
**/
class HuffmanTreeGroup
{

	public var alphabet_size:Int;
	public var num_htrees:Int;
	public var codes:Vector<HuffmanCode>;//*
	public var htrees:Array<Vector<HuffmanCode>>;//**
	public var htrees_off:Array<Int>;
	/**
		Creates a group to be initialized by the Huffman table builder.
	**/
	public function new()
	{

	}

}
