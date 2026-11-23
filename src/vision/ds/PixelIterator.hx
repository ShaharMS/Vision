package vision.ds;

@:noCompletion
class PixelIterator {
	var i = 0;
	var img:Image;

	@:allow(vision.tools.ImageTools)
	inline function new(img:Image) {
		this.img = img;
	}

	public inline function next():Pixel {
		final x = i % img.width;
		final y = Math.floor(i / img.width);
		var pixel:Pixel = {x: x, y: y, color: img.getPixel(x, y)};
		i++;
		return pixel;
	}

	public inline function hasNext():Bool {
		return i < (img.width * img.height);
	}
}
