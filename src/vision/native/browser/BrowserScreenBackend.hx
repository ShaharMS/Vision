package vision.native.browser;

#if js
import js.Browser;
import js.Syntax;
import js.html.Event;
import js.html.CanvasElement;
import js.lib.Promise;
import vision.ds.Color;
import vision.Vision;
import vision.native.ScreenBackend.ScreenWindowMode;
import vision.ds.Image;
import vision.ds.specifics.ScreenOptions;
import vision.native.ScreenBackend.ScreenDriver;

/** Presents a screen on a browser page. **/
@:noCompletion
class BrowserScreenBackend implements ScreenDriver {
	var renderer:CanvasRenderer;
	var gpu:Null<WebGpuScreen>;
	var disposed = false;
	var replayBytes = 0.0;
	final replay:Array<{snapshot:Void->Image, x:Int, y:Int, inverted:Bool}> = [];
	static inline var REPLAY_LIMIT = 16 * 1024 * 1024;
	var x:Int;
	var y:Int;
	var mode:ScreenWindowMode;
	var modeRequest = 0;
	final fullscreenChanged:Event->Void;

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
		mode = options.visible ? Show : Minimize;
		renderer = new CanvasRenderer(canvas, options.preferGpu, true);
		setBounds(x, y, width, height);
		renderer.clear(Color.BLACK);
		Browser.document.body.appendChild(canvas);
		fullscreenChanged = _ -> {
			if (mode == Fullscreen && Browser.document.fullscreenElement != displayCanvas()) {
				mode = Show;
				updatePresentation();
			}
		};
		Browser.document.addEventListener("fullscreenchange", fullscreenChanged);
		if (options.preferGpu) {
			final requested = WebGpuDevice.request();
			if (requested != null) requested.then(activateGpu, _ -> null);
		}
	}

	/** Opens a GPU canvas when ready, preserving draws made during device initialization. **/
	function activateGpu(device:Dynamic):Void {
		if (device == null) return;
		final previousRenderer = renderer;
		final original = previousRenderer.canvas;
		if (disposed || mode == Fullscreen || original.parentNode == null) return;
		final canvas = Browser.document.createCanvasElement();
		var candidate:WebGpuScreen = null;
		var shadow:CanvasRenderer = null;
		try {
			candidate = new WebGpuScreen(canvas, device);
			if (!candidate.fits(original.width, original.height)) {
				candidate.dispose();
				return;
			}
			final contents = capture();
			candidate.resize(original.width, original.height);
			candidate.clear(Color.TRANSPARENT_COLOR);
			candidate.draw(contents, 0, 0, false);

			// The recovery surface must still work if the browser loses the GPU process.
			final backing = Browser.document.createCanvasElement();
			backing.width = original.width;
			backing.height = original.height;
			shadow = new CanvasRenderer(backing, false);
			shadow.draw(contents);
			candidate.onLost(fallback);
			gpu = candidate;
			updatePresentation();
			original.parentNode.replaceChild(canvas, original);
			renderer = shadow;
			previousRenderer.dispose();
		} catch (_:Dynamic) {
			gpu = null;
			if (candidate != null) candidate.dispose();
			if (shadow != null && renderer != shadow) shadow.dispose();
		}
	}

	/** Restores the synchronously readable canvas from the current frame on GPU loss or an unsupported size. **/
	function fallback():Void {
		final previous = gpu;
		if (previous == null) return;
		materialize();
		gpu = null;
		updatePresentation();
		final parent = previous.canvas.parentNode;
		if (parent != null) parent.replaceChild(renderer.canvas, previous.canvas);
		previous.dispose();
	}

	/** Chooses the canvas currently attached to the document. **/
	inline function displayCanvas():CanvasElement return gpu == null ? renderer.canvas : gpu.canvas;

	/** Replays snapshots into the fallback canvas to keep capture synchronous. **/
	function materialize():Void {
		for (draw in replay) {
			final image = draw.snapshot();
			if (draw.inverted) renderer.drawInverted(image, draw.x, draw.y);
			else renderer.draw(image, draw.x, draw.y);
		}
		replay.resize(0);
		replayBytes = 0.0;
	}

	/**
		Updates size and page placement. A raster resize captures the old frame, clears to black and redraws its overlapping contents.
	**/
	public function setBounds(x:Int, y:Int, width:Int, height:Int):Void {
		final canvas = renderer.canvas;
		if (width != canvas.width || height != canvas.height) {
			if (gpu != null && !gpu.fits(width, height)) fallback();
			final contents = capture();
			canvas.width = width;
			canvas.height = height;
			renderer.clear(Color.BLACK);
			renderer.draw(contents);
			if (gpu != null) gpu.resize(width, height);
		}
		this.x = x;
		this.y = y;
		updatePresentation();
	}

	/**
		Clears the raster through the selected browser renderer.
	**/
	public function clear(color:Color):Void {
		replay.resize(0);
		replayBytes = 0.0;
		renderer.clear(color);
		if (gpu != null) gpu.clear(color);
	}
	/**
		Draws a source at a canvas-pixel offset.
	**/
	public function draw(image:Image, x:Int, y:Int):Void drawPixels(image, x, y, false);
	/**
		Draws an inverted source at a canvas-pixel offset.
	**/
	public function drawInverted(image:Image, x:Int, y:Int):Void drawPixels(image, x, y, true);

	/** Draws directly on WebGPU and keeps bounded source snapshots for a later synchronous capture. **/
	function drawPixels(image:Image, x:Int, y:Int, inverse:Bool):Void {
		final canvas = renderer.canvas;
		if (x >= canvas.width || y >= canvas.height || x + image.width * 1.0 <= 0 || y + image.height * 1.0 <= 0) return;
		if (gpu != null && !gpu.fits(image.width, image.height)) fallback();
		if (gpu == null) {
			if (inverse) renderer.drawInverted(image, x, y);
			else renderer.draw(image, x, y);
			return;
		}
		final selection = inverse && image.hasView();
		final applyInversion = inverse && !selection;
		final resident = selection ? null : gpu.resident(image);
		var getSnapshot:Void->Image;
		if (resident != null) {
			getSnapshot = resident.snapshot();
			gpu.drawTexture(resident.texture, image.width, image.height, x, y, applyInversion);
		} else {
			final snapshot = image.clone();
			if (selection) Vision.invert(snapshot);
			gpu.draw(snapshot, x, y, applyInversion);
			getSnapshot = () -> snapshot;
		}
		replay.push({snapshot: getSnapshot, x: x, y: y, inverted: applyInversion});
		replayBytes += image.width * image.height * 4.0;
		if (replayBytes >= REPLAY_LIMIT || replay.length >= 64) materialize();
	}
	/**
		Requests a browser presentation mode. Fullscreen needs permission from
		the browser and a user gesture. Returns true once the request is submitted.
	**/
	public function setWindowMode(requested:ScreenWindowMode):Bool {
		final canvas = displayCanvas();
		final request = ++modeRequest;
		if (requested == Fullscreen) {
			if (Browser.document.fullscreenElement == canvas) return true;
			if (!Browser.document.fullscreenEnabled || !Syntax.code("(typeof {0}.requestFullscreen === 'function')", canvas)
				|| !Syntax.code("(!navigator.userActivation || navigator.userActivation.isActive)"))
				return false;
			final previous = mode;
			try {
				mode = Fullscreen;
				updatePresentation();
				// The platform may still decline the request after checking permissions.
				final entered:Promise<Void> = Syntax.code("{0}.requestFullscreen()", canvas);
				entered.then(_ -> {
					if (request != modeRequest && mode != Fullscreen) leaveFullscreen();
				}, _ -> {
					if (request == modeRequest) {
						mode = previous;
						updatePresentation();
					}
				});
				return true;
			} catch (_:Dynamic) {
				mode = previous;
				updatePresentation();
				return false;
			}
		}
		mode = requested;
		updatePresentation();
		leaveFullscreen();
		return true;
	}

	/** Leaves browser fullscreen only when this screen owns it. **/
	function leaveFullscreen():Void {
		if (Browser.document.fullscreenElement == displayCanvas())
			Browser.document.exitFullscreen().catchError(_ -> null);
	}

	/** Applies the active window mode without changing the logical raster size. **/
	function updatePresentation():Void {
		final canvas = displayCanvas();
		canvas.hidden = mode == Minimize;
		final fitted = mode == Maximize || mode == Fullscreen;
		canvas.style.position = fitted ? "fixed" : "absolute";
		canvas.style.left = fitted ? "0" : x + "px";
		canvas.style.top = fitted ? "0" : y + "px";
		canvas.style.width = fitted ? "100vw" : canvas.width + "px";
		canvas.style.height = fitted ? "100vh" : canvas.height + "px";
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
		materialize();
		if (!renderer.usesWebGl) return vision.formats._internal.images.FrameworkImageIO.fromDomCanvas(renderer.canvas);
		final copy = Browser.document.createCanvasElement();
		copy.width = renderer.canvas.width;
		copy.height = renderer.canvas.height;
		copy.getContext2d().drawImage(renderer.canvas, 0, 0);
		return vision.formats._internal.images.FrameworkImageIO.fromDomCanvas(copy);
	}



	/**
		Disposes the renderer and removes its canvas from the document.
	**/
	public function dispose():Void {
		disposed = true;
		modeRequest++;
		mode = Minimize;
		Browser.document.removeEventListener("fullscreenchange", fullscreenChanged);
		leaveFullscreen();
		replay.resize(0);
		if (gpu != null) {
			gpu.canvas.remove();
			gpu.dispose();
			gpu = null;
		}
		renderer.dispose();
		renderer.canvas.remove();
	}
}
#end
