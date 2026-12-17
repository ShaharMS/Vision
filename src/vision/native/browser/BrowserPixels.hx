package vision.native.browser;

#if js
import js.lib.Uint8Array;
import vision.ds.ByteArray;
import vision.ds.Image;

/**
	Caches browser-ready RGBA bytes and detects changes when preparing an image for upload or drawing.
**/
@:noCompletion
class BrowserPixels {
	public var rgba:Uint8Array;

	var width = 0;
	var height = 0;

	/**
		Creates an empty cache with no raster allocated.
	**/
	public function new() {}

	/**
		Synchronizes the source raster and updates this cache using the supplied dimensions. Returns true if the dimensions or converted bytes changed.
	**/
	public function update(image:Image, width:Int, height:Int):Bool {
		return updatePacked(image.backend().readPixels(), width, height, 0);
	}

	/**
		Converts packed ARGB bytes beginning at offset into RGBA order. Compares each channel with the previous cache and returns whether anything changed.
	**/
	public function updatePacked(argb:ByteArray, width:Int, height:Int, offset:Int):Bool {
		final length = width * height * 4;
		var changed = this.width != width || this.height != height;
		this.width = width;
		this.height = height;
		if (rgba == null || rgba.length != length) rgba = new Uint8Array(length);

		// Image.underlying exposes writable bytes. Compare the actual data on each draw.
		var index = 0;
		while (index < length) {
			final start = offset + index;
			final red = argb[start + 1];
			final green = argb[start + 2];
			final blue = argb[start + 3];
			final alpha = argb[start];
			if (rgba[index] != red || rgba[index + 1] != green || rgba[index + 2] != blue || rgba[index + 3] != alpha) {
				rgba[index] = red;
				rgba[index + 1] = green;
				rgba[index + 2] = blue;
				rgba[index + 3] = alpha;
				changed = true;
			}
			index += 4;
		}
		return changed;
	}
}
#end
