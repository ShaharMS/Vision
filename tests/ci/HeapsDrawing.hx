import hxd.App;
import vision.formats._internal.images.HeapsBitmap;
import vision.ds.Image;

/**
	Smoke test for the pixels and resource reuse of a Vision-backed Heaps bitmap.
**/
class HeapsDrawing extends App {
	/**
		Creates the texture, checks its initial pixels, updates the source, then checks texture identity and the changed pixel.
	**/
	override function init() {
		final image = new Image(2, 2, 0xFFFF0000);
		final bitmap = new HeapsBitmap(image, s2d);
		final texture = bitmap.tile.getTexture();
		check(texture.capturePixels().getPixel(0, 0) == 0xFFFF0000, "initial texture");
		image.setPixel(0, 0, 0xFF00FF00);
		bitmap.update(image);
		check(bitmap.tile.getTexture() == texture, "texture reuse");
		check(texture.capturePixels().getPixel(0, 0) == 0xFF00FF00, "updated texture");
		bitmap.dispose();
		#if js
		js.Browser.document.body.setAttribute("data-result", "pass");
		#else
		Sys.println("Heaps texture assertions passed");
		Sys.exit(0);
		#end
	}

	/**
		Exits with a named failure if the required invariant is false.
	**/
	static function check(condition:Bool, name:String) {
		if (!condition) throw 'Failed: $name';
	}

	/**
		Starts the Heaps application so it can create and test its texture.
	**/
	static function main() new HeapsDrawing();
}
