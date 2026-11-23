package vision.formats._internal.zip.brotli.decode.huffman;

/**
	One prefix lookup entry holding a bit count and either a decoded symbol or a subtable offset.
**/
class HuffmanCode
{

	public var bits:UInt;//uint8_t     /* number of bits used for this symbol */
	public var value:UInt;//uint16_t   /* symbol value or table offset */
	/**
		Stores the number of bits and lookup value for one table entry.
	**/
	public function new(bits,value)
	{
		this.bits = bits;
		this.value = value;
	}

}
