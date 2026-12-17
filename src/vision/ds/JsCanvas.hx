package vision.ds;

import vision.native.ImageHandles.JsCanvasHandle;

/**
	Portable handle for image conversions. In a browser this is an HTML CanvasElement.
	Other targets store a copy of the raster with the same width and height.
**/
@:forward
abstract JsCanvas(JsCanvasHandle) from JsCanvasHandle to JsCanvasHandle {
	/** Raster width in pixels. **/
	public var width(get, never):Int;
	inline function get_width():Int return this.width;

	/** Raster height in pixels. **/
	public var height(get, never):Int;
	inline function get_height():Int return this.height;
}
