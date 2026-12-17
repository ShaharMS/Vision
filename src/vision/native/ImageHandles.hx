package vision.native;

#if (js && !nodejs)
typedef JsCanvasHandle = js.html.CanvasElement;
typedef JsImageHandle = js.html.ImageElement;
#else
import vision.ds.Image;

/** Independent raster backing for conversions on targets without a DOM. **/
private class RasterSnapshot {
	final pixels:Image;
	public final width:Int;
	public final height:Int;

	public function new(source:Image) {
		pixels = source.clone().removeView();
		width = pixels.width;
		height = pixels.height;
	}

	@:allow(vision.formats._internal.images.FrameworkImageIO)
	function copy():Image return pixels.clone();
}

private class CanvasSnapshot extends RasterSnapshot {}
private class ImageSnapshot extends RasterSnapshot {}

typedef JsCanvasHandle = CanvasSnapshot;
typedef JsImageHandle = ImageSnapshot;
#end
