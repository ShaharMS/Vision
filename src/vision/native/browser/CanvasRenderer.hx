package vision.native.browser;

#if js
import js.html.CanvasElement;
import vision.ds.Color;
import vision.ds.Image;
import vision.exceptions.CanvasRenderingError;

/** Draws Vision images in caller order using a dedicated browser canvas. **/
@:noCompletion
class CanvasRenderer {
	public final canvas:CanvasElement;
	public var usesWebGl(get, never):Bool;

	final renderer:CanvasScreenRenderer;
	var disposed = false;

	/** Prefer WebGL 2 where available. Pass false to request Canvas 2D directly. **/
	public function new(canvas:CanvasElement, preferWebGl:Bool = true, preserve:Bool = false) {
		this.canvas = canvas;
		final graphicsContext = preferWebGl ? canvas.getContextWebGL2({preserveDrawingBuffer: preserve}) : null;
		renderer = graphicsContext == null ? new Canvas2DScreen(canvas) : new WebGLScreen(canvas, graphicsContext);
	}

	inline function get_usesWebGl():Bool return renderer is WebGLScreen;

	/**
		Attempts to associate an image with this renderer’s WebGL context for internal texture reuse.
	**/
	public function attach(image:Image):Bool {
		checkOpen();
		return renderer.attach(image);
	}

	/**
		Releases the image texture owned by this renderer, preserving the current pixels.
	**/
	public function detach(image:Image):Void renderer.detach(image);

	/**
		Composites the source at the given canvas position.
	**/
	public function draw(image:Image, x:Int = 0, y:Int = 0):Void {
		checkOpen();
		renderer.draw(image, x, y);
	}

	/**
		Draws the inverted source at the given position, preserving the original image.
	**/
	public function drawInverted(image:Image, x:Int = 0, y:Int = 0):Void {
		checkOpen();
		renderer.drawInverted(image, x, y);
	}

	/**
		Replaces the canvas contents with the supplied color. The default is transparent black.
	**/
	public function clear(color:Color = 0x00000000):Void {
		checkOpen();
		renderer.clear(color);
	}

	/**
		Releases the internal renderer once.
	**/
	public function dispose():Void {
		if (disposed) return;
		renderer.dispose();
		disposed = true;
	}

	/**
		Raises CanvasRenderingError if the renderer was already disposed.
	**/
	inline function checkOpen():Void {
		if (disposed) throw new CanvasRenderingError("The canvas renderer has been disposed");
	}
}

/** Canvas drawing shared by the browser Screen and callers that own their canvas. **/
@:noCompletion
interface CanvasScreenRenderer {
	/** Composites the image at a canvas position. **/
	function draw(image:Image, x:Int, y:Int):Void;
	/** Composites the result of Vision inversion while leaving the source image unchanged. **/
	function drawInverted(image:Image, x:Int, y:Int):Void;
	/** Replaces the canvas contents with one color. **/
	function clear(color:Color):Void;
	/** Moves image storage to the renderer’s context when supported. **/
	function attach(image:Image):Bool;
	/** Preserves device changes before releasing the image’s context binding. **/
	function detach(image:Image):Void;
	/** Releases resources owned by this renderer. **/
	function dispose():Void;
}
#end
