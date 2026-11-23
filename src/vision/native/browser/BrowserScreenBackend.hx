package vision.native.browser;

#if js
import js.Browser;
import js.Syntax;
import vision.ds.Color;
import vision.native.ScreenBackend.ScreenWindowMode;
import vision.ds.Image;
import vision.ds.specifics.ScreenOptions;
import vision.native.ScreenBackend.ScreenDriver;

/** Presents a screen on a browser page. **/
@:noCompletion
class BrowserScreenBackend implements ScreenDriver {
	final renderer:CanvasRenderer;
	var x:Int;
	var y:Int;

	/**
		Checks that a browser document and body exist before creating a canvas.
	**/
	public static function isAvailable():Bool {
		return Syntax.code("typeof document !== 'undefined'") && Browser.document.body != null;
	}

	/**
		Creates and appends an absolutely positioned canvas, selects its renderer, and clears the initial frame to black.
	**/
	public function new(x:Int, y:Int, width:Int, height:Int, options:ScreenOptions) {
		final canvas = Browser.document.createCanvasElement();
		canvas.width = width;
		canvas.height = height;
		canvas.style.position = "absolute";
		canvas.hidden = !options.visible;
		renderer = new CanvasRenderer(canvas, options.preferGpu, true);
		setBounds(x, y, width, height);
		renderer.clear(Color.BLACK);
		Browser.document.body.appendChild(canvas);
	}

	/**
		Updates size and page placement. A raster resize captures the old frame, clears to black and redraws its overlapping contents.
	**/
	public function setBounds(x:Int, y:Int, width:Int, height:Int):Void {
		final canvas = renderer.canvas;
		if (width != canvas.width || height != canvas.height) {
			final contents = capture();
			canvas.width = width;
			canvas.height = height;
			renderer.clear(Color.BLACK);
			renderer.draw(contents);
		}
		this.x = x;
		this.y = y;
		canvas.style.left = x + "px";
		canvas.style.top = y + "px";
		canvas.style.width = width + "px";
		canvas.style.height = height + "px";
	}

	/**
		Clears the raster through the selected browser renderer.
	**/
	public function clear(color:Color):Void renderer.clear(color);
	/**
		Draws a source at a canvas-pixel offset.
	**/
	public function draw(image:Image, x:Int, y:Int):Void renderer.draw(image, x, y);
	/**
		Draws an inverted source at a canvas-pixel offset.
	**/
	public function drawInverted(image:Image, x:Int, y:Int):Void renderer.drawInverted(image, x, y);
	/**
		Maps show and minimize to canvas visibility, and maximize to a viewport-sized CSS box. The logical raster size stays fixed. Fullscreen is unsupported.
	**/
	public function setWindowMode(mode:ScreenWindowMode):Bool {
		if (mode == Fullscreen) return false;
		final canvas = renderer.canvas;
		canvas.hidden = mode == Minimize;
		canvas.style.position = mode == Maximize ? "fixed" : "absolute";
		if (mode == Maximize) {
			canvas.style.left = canvas.style.top = "0";
			canvas.style.width = "100vw";
			canvas.style.height = "100vh";
		} else {
			canvas.style.left = x + "px";
			canvas.style.top = y + "px";
			canvas.style.width = canvas.width + "px";
			canvas.style.height = canvas.height + "px";
		}

		return true;
	}

	/**
		Returns true because browser events are dispatched externally to this backend.
	**/
	public function processEvents():Bool return true;
	/**
		Reports a browser presentation surface rather than a native system window.
	**/
	public function hasWindow():Bool return true;

	/**
		Reads the canvas into an Image. For WebGL, first copies the canvas into a temporary Canvas 2D surface.
	**/
	public function capture():Image {
		if (!renderer.usesWebGl) return Image.fromJsCanvas(renderer.canvas);
		final copy = Browser.document.createCanvasElement();
		copy.width = renderer.canvas.width;
		copy.height = renderer.canvas.height;
		copy.getContext2d().drawImage(renderer.canvas, 0, 0);
		return Image.fromJsCanvas(copy);
	}



	/**
		Disposes the renderer and removes its canvas from the document.
	**/
	public function dispose():Void {
		renderer.dispose();
		renderer.canvas.remove();
	}
}
#end
