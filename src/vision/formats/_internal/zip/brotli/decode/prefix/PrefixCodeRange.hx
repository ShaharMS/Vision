package vision.formats._internal.zip.brotli.decode.prefix;

/**
	An encoded range with a base value and a number of additional bits that select a value within it.
**/
class PrefixCodeRange
{
	public var offset:Int;
	public var nbits:Int;

	/**
		Records a base value and the width of its extra-bit payload.
	**/
	public function new(offset:Int,nbits:Int)
	{
		this.offset = offset;
		this.nbits = nbits;
	}

}
