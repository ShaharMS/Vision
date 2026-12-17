package vision.ds.specifics;

import vision.ds.ByteArray;
import vision.ds.Rectangle;
import vision.ds.Image;

/** A clipped selection ready for CPU traversal or GPU upload. Mask words are 0 or 1. **/
@:noCompletion
class ViewRegion {
	public final bounds:Rectangle;
	var cachedImage:Null<Image>;
	public final mask:Null<ByteArray>;

	/**
		Stores clipped bounds and an optional row-major membership buffer. Null membership selects every pixel within bounds.
	**/
	public function new(bounds:Rectangle, mask:Null<ByteArray>) {
		this.bounds = bounds;
		this.mask = mask;
	}

	/** Lazily owns a GPU-uploadable mask. Its resource follows this compiled region's lifetime. **/
	@:allow(vision.native)
	function maskImage():Null<Image> {
		if (mask == null) return null;
		if (cachedImage == null) cachedImage = Image.loadFromBytes(mask, bounds.width, bounds.height);
		return cachedImage;
	}

	/**
		Tests clipped bounds and then checks the corresponding membership word when a mask is present.
	**/
	public inline function contains(x:Int, y:Int):Bool {
		final column = x - bounds.x;
		final row = y - bounds.y;
		return column >= 0 && row >= 0 && column < bounds.width && row < bounds.height
			&& (mask == null || mask.getInt32((row * bounds.width + column) * 4) != 0);
	}
}
