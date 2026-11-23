package vision.formats._internal.zip.brotli.decode.transform;

import haxe.io.Bytes;

/**
	A static dictionary word transformation, including the operation selector and bytes to add at each end.
**/
class Transform {
	public final prefix:Bytes;
	public final transform:Int;
	public final suffix:Bytes;

	/**
		Encodes the supplied prefix and suffix as bytes and stores the transform selector.
	**/
	public function new(prefix:String, transform:Int, suffix:String) {
		this.prefix = Bytes.ofString(prefix);
		this.transform = transform;
		this.suffix = Bytes.ofString(suffix);
	}
}
