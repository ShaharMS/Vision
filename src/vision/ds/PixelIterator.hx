package vision.ds;

/**
	Walks the image raster in row-major order. Yields image coordinates and the current color, including pixels outside the active view.
**/
@:noCompletion
class PixelIterator {
	var pixelIndex = 0;
	var image:Image;

	/**
		Starts iteration at the first pixel of the supplied image.
	**/
	@:allow(vision.tools.ImageTools)
	inline function new(image:Image) {
		this.image = image;
	}

	/**
		Reads the current pixel and advances. Call hasNext before reading beyond the last pixel.
	**/
	public inline function next():Pixel {
		final x = pixelIndex % image.width;
		final y = Math.floor(pixelIndex / image.width);
		var pixel:Pixel = {x: x, y: y, color: image.getPixel(x, y)};
		pixelIndex++;
		return pixel;
	}

	/**
		Reports whether the current index is still within the image raster.
	**/
	public inline function hasNext():Bool {
		return pixelIndex < (image.width * image.height);
	}
}
