package tests;

#if (vision_screen_tests && cpp && !windows && !mac && !vision_vulkan)
#error "The Linux Screen test requires Vulkan and Wayland or X11 development files discoverable by pkg-config."
#end

import haxe.Timer;
import tests.support.ImageAssertions;
import tests.support.ExceptionAssertions;
import vision.exceptions.ScreenError;
import utest.Assert;
import utest.Async;
#if vision_browser_tests
import js.Browser;
import js.html.CanvasElement;
import js.html.webgl.GL;
import js.lib.Uint8Array;
import vision.native.browser.BrowserScreenBackend;
import vision.native.browser.WebGpuScreen;
import vision.native.browser.WebGpuImageBackend;
import vision.native.browser.WebGLAccelerationBackend;
import vision.native.browser.WebGLImageBackend;
import js.lib.Promise;
import js.Syntax;
import vision.Vision;
import vision.native.browser.CanvasRenderer;
#end
import vision.ds.Image;
import vision.ds.ImageAcceleration;
import vision.ds.Screen;
import vision.ds.ImageView;

/**
	Offscreen raster behavior, browser rendering and conditional native window presentation.
**/
@:visionMaturity("semantic")
@:visionLifecycle("active")
class ScreenTest extends utest.Test {
	/** Checks overlap and newly exposed pixels, and verifies that capture returns an independent copy. **/
	@:visionTestId("vision.ds.Screen.setBounds#offscreen")
	function test_setBounds__preservesOffscreenDrawing():Void {
		final screen = new Screen(3, 4, 6, 5, {offscreen: true});
		Assert.isFalse(screen.hasDisplay);
		screen.clear(0xff112233);
		screen.draw(new Image(1, 1, 0xffabcdef), 3, 2);
		screen.x = 8;
		screen.y = 9;
		screen.width = 9;
		screen.height = 7;
		Assert.equals(8, screen.x);
		Assert.equals(9, screen.y);
		Assert.equals(9, screen.width);
		Assert.equals(7, screen.height);
		ExceptionAssertions.throwsType(() -> screen.setBounds(0, 0, 0, 7), ScreenError);
		Assert.equals(8, screen.x);
		Assert.equals(9, screen.width);
		final image = screen.capture();
		Assert.equals(0xffabcdef, image.getPixel(3, 2));
		Assert.equals(0xff112233, image.getPixel(0, 0));
		Assert.equals(0xff000000, image.getPixel(8, 6));
		image.setPixel(3, 2, 0xff000000);
		Assert.equals(0xffabcdef, screen.capture().getPixel(3, 2));
		screen.dispose();
		Assert.equals(false, screen.poll());
	}

	/** Checks frame timing where blocking is supported and verifies that repeated closes dispatch one callback. **/
	@:visionTestId("vision.ds.Screen.poll#offscreen")
	function test_poll__offscreenCompletesOnEveryTarget():Void {
		final screen = Screen.open(0, 0, 4, 4, {offscreen: true, frameRate: 50});
		Assert.isTrue(screen.poll());
		Assert.equals(0.0, screen.deltaTime);
		Assert.isTrue(screen.poll());
		#if (sys && !js)
		Assert.isTrue(screen.deltaTime >= 0.018, "Offscreen polling completed before the frame interval");
		#end
		var closed = 0;
		screen.onClose = () -> closed++;
		screen.close();
		screen.close();
		Assert.equals(1, closed);
		Assert.isFalse(screen.poll());
	}

	/** Uses the same frame callback to draw and close an offscreen screen on every target. **/
	@:visionTestId("vision.ds.Screen.run#drawAndClose")
	function test_run__drawAndClose(async:Async):Void {
		final screen = Screen.open(0, 0, 3, 3, {offscreen: true});
		final image = new Image(1, 1, 0xff334455);
		var frames = 0;
		screen.onClose = () -> {
			Assert.equals(2, frames);
			Assert.isFalse(screen.poll());
			async.done();
		};
		screen.run(() -> {
			frames++;
			screen.draw(image, 1, 1);
			ImageAssertions.pixelEquals(screen.capture(), 1, 1, 0xff334455);
			if (frames == 1) Assert.equals(0.0, screen.deltaTime);
			else {
				Assert.isTrue(screen.deltaTime > 0);
				screen.close();
			}
		});
	}

	/** Checks that canvas import restores the exported dimensions and packed pixels. **/
	@:visionTestId("vision.ds.Screen.draw#canvasRoundTrip")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_draw__canvasRoundTrip():Void {
		final image = new Image(2, 3, 0xFFFF0000);
		image.setPixel(1, 2, 0xFF123456);
		final canvas = image.toJsCanvas();
		final element = image.toJsImage();
		final converted = Image.fromJsCanvas(canvas);
		final restored = Image.fromJsImage(element);
		Assert.equals(0xFF123456, restored.getPixel(1, 2));
		image.setPixel(1, 2, 0xFF000000);
		Assert.equals(0xFF123456, vision.formats.ImageIO.from.framework.js.canvas(canvas).getPixel(1, 2));
		image.setPixel(1, 2, 0xFF123456);
		Assert.isFalse(converted.width != image.width
			|| converted.height != image.height
			|| converted.exportToBytes().compare(image.exportToBytes()) != 0,
			"Canvas conversion changed the image");
	}

	#if vision_browser_tests
	/** Exercises direct drawing using the software canvas renderer. **/
	@:visionTestId("vision.ds.Screen.draw#canvas2d")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_draw__canvas2d()
		drawing(false);

	/** Exercises direct drawing with WebGL preferred. **/
	@:visionTestId("vision.ds.Screen.draw#webgl")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_draw__webgl()
		drawing(true);

	/** Checks browser frame and draw callbacks with the software canvas renderer. **/
	@:visionTestId("vision.ds.Screen.onFirstDraw#canvas2d")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_onFirstDraw__canvas2d(async:Async)
		finishAsync(screen(false), async);

	/** Checks browser frame and draw callbacks with WebGL preferred. **/
	@:visionTestId("vision.ds.Screen.onFirstDraw#webgl")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_onFirstDraw__webgl(async:Async)
		finishAsync(screen(true), async);

	/** Checks browser frame cadence and observes close through the test runner’s asynchronous callback. **/
	@:visionTestId("vision.ds.Screen.poll#browserFrameWait")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_poll__browserFrameWait(async:Async)
		frameWait(async);

	/**
		Connects the browser check’s Promise outcome to the test runner.
	**/
	function finishAsync(result:Promise<Bool>, async:Async):Void {
		result.then(_ -> async.done(), error -> {
			Assert.fail(Std.string(error));
			async.done();
		});
	}

	/**
		Opens a browser Screen and checks geometry, its first-draw callback, pixels across frames, and disposal.
	**/
	function screen(preferGpu:Bool):Promise<Bool> {
		return new Promise((resolve, reject) -> {
			final screen = new Screen(3, 4, 5, 6, {preferGpu: preferGpu});
			final canvas:CanvasElement = cast Browser.document.body.lastElementChild;
			final image = new Image(1, 1);
			var frames = 0;
			var firstDraws = 0;
			Assert.isFalse(canvas.style.left != "3px" || canvas.style.top != "4px" || canvas.width != 5 || canvas.height != 6,
				"Screen did not use the requested geometry");
			screen.onFirstDraw = () -> {
				firstDraws++;
				image.setPixel(0, 0, 0xFF123456);
			};
			screen.clear();
			screen.draw(new Image(0, 0));
			Assert.equals(0, firstDraws);
			screen.draw(image, 1, 2);
			Assert.equals(1, firstDraws);
			/**
				Checks one stage of the expected two-frame drawing sequence and cleans up on success or failure.
			**/
			function nextFrame(_:Float):Void {
				try {
					Assert.isTrue(screen.processEvents());
					frames++;
					if (frames == 1) {
						ImageAssertions.pixelEquals(screen.capture(), 1, 2, 0xff123456);
						screen.drawInverted(new Image(1, 1, 0xFF0055BB), 3, 4);
						Browser.window.requestAnimationFrame(nextFrame);
						return;
					}
					ImageAssertions.pixelEquals(screen.capture(), 1, 2, 0xff123456);
					ImageAssertions.pixelEquals(screen.capture(), 3, 4, 0xffffaa44);
					Assert.equals(1, firstDraws);
					screen.dispose();
					Assert.isFalse(screen.processEvents(), "Disposed Screen still reports open");
					Assert.isFalse(canvas.parentElement != null, "Disposing Screen left its canvas on the page");
					resolve(true);
				} catch (error:Dynamic) {
					screen.dispose();
					reject(error);
				}
			}
			Browser.window.requestAnimationFrame(nextFrame);
		});
	}

	/**
		Checks the browser frame timing behavior using the asynchronous test runner.
	**/
	function frameWait(async:Async):Void {
		final screen = Screen.open(3, 4, 5, 6, {preferGpu: false});
		final canvas:CanvasElement = cast Browser.document.body.lastElementChild;
		Assert.isTrue(screen.poll());
		Assert.equals(0.0, screen.deltaTime);
		Assert.isTrue(screen.minimize());
		Assert.isTrue(canvas.hidden);
		Assert.isTrue(screen.maximize());
		Assert.isFalse(canvas.hidden);
		Assert.equals("100vw", canvas.style.width);
		Assert.isTrue(screen.show());
		Assert.equals("5px", canvas.style.width);
		Browser.window.requestAnimationFrame(_ -> {
			Assert.isTrue(screen.poll());
			Assert.isTrue(screen.deltaTime >= 0);
			screen.close();
			Assert.isFalse(screen.poll());
			async.done();
		});
	}

	/** Checks a multi-pass batch on a WebGL image and verifies that commit preserves the source. **/
	@:visionTestId("vision.ds.Image.accelerate#webgl")
	@:access(vision.ds.Image)
	function test_accelerate__webgl():Void {
		final source = new Image(3, 2, 0x80204060);
		source.setPixel(0, 1, 0xff000000);
		final batch:WebGLAccelerationBackend = new WebGLAccelerationBackend(source)
			.setView(ImageView.rectangle(0, 0, 3, 2))
			.invert()
			.grayscale(true)
			.invert()
			.removeView();
		final result = batch.commit();
		Assert.isTrue(result.backend().deviceStorage != null);
		Assert.equals(0xff404040, result.getPixel(0, 0));
		Assert.equals(0xff000000, result.getPixel(0, 1));
		Assert.equals(0x80204060, source.getPixel(0, 0));
	}

	/** Verifies actual WebGPU texture pixels, independent of the synchronous capture backing. **/
	@:visionTestId("vision.ds.Screen.draw#webgpu")
	@:access(vision.ds.Screen)
	@:access(vision.native.browser.BrowserScreenBackend)
	@:access(vision.native.browser.WebGpuScreen)
	@:access(vision.ds.Image)
	function test_draw__webgpu(async:Async):Void {
		if (!Syntax.code("window.visionRequireWebGpu === true")) {
			Assert.pass();
			async.done();
			return;
		}
		final screen = Screen.open(4, 2, 6, 5);
		final backend:BrowserScreenBackend = cast screen.backend;
		screen.clear(0xff602020);
		var remaining = 100;
		function frame(_:Float):Void {
			final gpu = backend.gpu;
			if (gpu == null) {
				if (--remaining > 0) Browser.window.requestAnimationFrame(frame);
				else {
					Assert.fail("Browser did not activate WebGPU.");
					screen.close();
					async.done();
				}
				return;
			}
			final source = new Image(2, 2, 0xff123456);
			final batch:ImageAcceleration = source.accelerate().setView(ImageView.rectangle(0, 0, 1, 2)).invert().removeView();
			final transformed = batch.commit();
			Assert.isTrue(transformed.backend().deviceStorage is WebGpuImageBackend);

			final selection = ImageView.mask(0, 0, 2, 2);
			selection.setMaskPixel(0, 0, true);
			final masked = source.accelerate().setView(selection).invert().commit();
			Assert.isTrue(masked.backend().deviceStorage is WebGLImageBackend);
			ImageAssertions.pixelEquals(masked, 0, 0, 0xffedcba9);
			ImageAssertions.pixelEquals(masked, 1, 0, 0xff123456);

			final cpuBatch:ImageAcceleration = source.accelerate().setView(selection).setPixel(0, 0, 0xffabcdef).invert();
			final fallback = cpuBatch.commit();
			Assert.isFalse(fallback.isGpuBacked);
			ImageAssertions.pixelEquals(fallback, 0, 0, 0xff543210);
			ImageAssertions.pixelEquals(fallback, 1, 0, 0xff123456);
			screen.draw(transformed, 1, 1);
			transformed.setPixel(0, 0, 0xff000000);
			Assert.equals(0xff123456, source.getPixel(0, 0));
			screen.drawInverted(new Image(1, 1, 0x80003399), 4, 3);
			screen.setBounds(2, 3, 8, 7);
			Assert.equals("2px", gpu.canvas.style.left);
			Assert.equals(8, gpu.canvas.width);
			Assert.equals(7, gpu.canvas.height);
			ImageAssertions.pixelEquals(screen.capture(), 1, 1, 0xffedcba9);
			ImageAssertions.pixelEquals(screen.capture(), 2, 1, 0xff123456);
			final buffer = gpu.device.createBuffer({size: 256 * 7, usage: 0x09});
			final encoder = gpu.device.createCommandEncoder();
			encoder.copyTextureToBuffer({texture: gpu.raster}, {buffer: buffer, bytesPerRow: 256}, {width: 8, height: 7});
			gpu.device.queue.submit([encoder.finish()]);
			final mapped:Promise<Void> = buffer.mapAsync(1);
			mapped.then(_ -> {
				final bytes = new Uint8Array(buffer.getMappedRange());
				for (sample in [
					{x: 0, y: 0, rgba: [96, 32, 32, 255]},
					{x: 1, y: 1, rgba: [237, 203, 169, 255]},
					{x: 2, y: 1, rgba: [18, 52, 86, 255]},
					{x: 4, y: 3, rgba: [255, 204, 102, 255]},
					{x: 7, y: 6, rgba: [0, 0, 0, 255]}
				]) for (channel in 0...4) Assert.equals(sample.rgba[channel], bytes[sample.y * 256 + sample.x * 4 + channel]);
				buffer.unmap();
				buffer.destroy();
				final lost:Promise<Dynamic> = gpu.device.lost;
				lost.then(_ -> {
					Assert.isNull(backend.gpu);
					Assert.isNull(gpu.canvas.parentElement);
					ImageAssertions.pixelEquals(screen.capture(), 1, 1, 0xffedcba9);
					final recovered = backend.displayCanvas();
					screen.close();
					Assert.isNull(recovered.parentElement);
					async.done();
				});
				gpu.device.destroy();
			}, error -> {
				Assert.fail(Std.string(error));
				buffer.destroy();
				screen.close();
				async.done();
			});
		}
		Browser.window.requestAnimationFrame(frame);
	}

	/** Enters real browser fullscreen through a trusted click and exits through show. **/
	@:visionTestId("vision.ds.Screen.fullscreen#browser")
	function test_fullscreen__browser(async:Async):Void {
		final screen = Screen.open(0, 0, 30, 20, {preferGpu: false});
		final canvas:CanvasElement = cast Browser.document.body.lastElementChild;
		final button = Browser.document.createButtonElement();
		button.id = "vision-fullscreen-test";
		button.textContent = "Test fullscreen";
		button.style.position = "fixed";
		button.style.zIndex = "1";
		Browser.document.body.appendChild(button);
		var entered = false;
		var changed:js.html.Event->Void = null;
		changed = _ -> {
			if (!entered) {
				Assert.equals(canvas, Browser.document.fullscreenElement);
				entered = true;
				Assert.isTrue(screen.show());
			} else {
				Assert.isNull(Browser.document.fullscreenElement);
				Assert.equals(30, screen.capture().width);
				Browser.document.removeEventListener("fullscreenchange", changed);
				screen.close();
				button.remove();
				async.done();
			}
		};
		button.onclick = _ -> {
			Browser.document.addEventListener("fullscreenchange", changed);
			if (!screen.fullscreen()) {
				Assert.fail("The browser rejected the fullscreen request from a trusted click.");
				screen.close();
				button.remove();
				Browser.document.removeEventListener("fullscreenchange", changed);
				async.done();
			}
		};
	}

	/** Checks canvas geometry and retained pixels after resizing with each renderer preference. **/
	@:visionTestId("vision.ds.Screen.setBounds#browser")
	function test_setBounds__preservesBrowserDrawing():Void {
		for (preferGpu in [false, true]) {
			final screen = new Screen(0, 0, 6, 5, {preferGpu: preferGpu});
			final canvas:CanvasElement = cast Browser.document.body.lastElementChild;
			screen.draw(new Image(1, 1, 0xffabcdef), 3, 2);
			screen.setBounds(12, 17, 8, 7);
			Assert.equals("12px", canvas.style.left);
			Assert.equals("17px", canvas.style.top);
			Assert.equals(8, canvas.width);
			Assert.equals(7, canvas.height);
			Assert.equals(0xffabcdef, screen.capture().getPixel(3, 2));
			Assert.equals(0xff000000, screen.capture().getPixel(7, 6));
			screen.dispose();
		}
	}

	/** Counts actual WebGL draws and verifies the pixels survive releasing the renderer binding. **/
	@:visionTestId("vision.ds.Screen.attach#preservesDevicePixels")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_attach__preservesDevicePixels():Void {
		final canvas = Browser.document.createCanvasElement();
		canvas.width = 3;
		canvas.height = 2;
		final renderer = new CanvasRenderer(canvas);
		final image = new Image(3, 2, 0x80204060);
		image.setPixel(1, 1, 0xFF01EF50);
		final expected = image.clone();
		Vision.invert(expected);
		Vision.grayscale(expected, true);
		Assert.isFalse(!renderer.attach(image) || !image.isGpuBacked, "The image could not attach to WebGL");

		final graphicsContext = canvas.getContextWebGL2();
		final draws:Dynamic = graphicsContext.drawArrays;
		var passes = 0;
		Syntax.code("{0}.drawArrays = (mode, first, count) => {1}(mode, first, count)", graphicsContext, function(mode:Int, first:Int, count:Int) {
			passes++;
			Syntax.code("{0}.call({1}, {2}, {3}, {4})", draws, graphicsContext, mode, first, count);
		});
		Vision.invert(image);
		Vision.grayscale(image, true);
		Assert.equals(2, passes);
		renderer.draw(image);
		final color = expected.getPixel(1, 1);
		expectPixel(canvas, true, 1, 1, [color.red, color.green, color.blue, color.alpha]);
		Assert.isFalse(image.exportToBytes().compare(expected.exportToBytes()) != 0, "WebGL storage did not materialize the same pixels");

		image.setPixel(2, 1, 0xFF103254);
		image.setView(ImageView.rectangle(2, 1, 1, 1));
		Vision.invert(image);
		Assert.isFalse(passes != 4 || image.getPixel(2, 1) != 0xFFEFCDAB || image.getPixel(1, 1) != color, "The GPU view changed the wrong pixels");
		image.removeView();
		Vision.invert(image);
		final alias = image;
		final bytes = alias.underlying;
		Assert.isFalse(image.isGpuBacked || renderer.attach(alias), "Exposing mutable pixels must release the GPU backing");
		bytes[bytes.length - 3] = 0xCD;
		ImageAssertions.pixelEquals(image, 2, 1, 0xFFCD3254);
		final retained = new Image(1, 1, 0xFF102030);
		Assert.isTrue(renderer.attach(retained));
		Vision.invert(retained);
		Vision.blackAndWhite(retained, 239);
		renderer.dispose();
		Assert.isFalse(retained.isGpuBacked || retained.getPixel(0, 0) != 0xFF000000, "Disposing the renderer did not preserve a pending image");
	}

	/**
		Checks pixels produced by the selected browser drawing backend.
	**/
	function drawing(webGl:Bool) {
		final canvas = Browser.document.createCanvasElement();
		canvas.width = 3;
		canvas.height = 3;
		Browser.document.body.appendChild(canvas);
		if (!webGl) canvas.getContext2d();
		final renderer = new CanvasRenderer(canvas);
		Assert.equals(webGl, renderer.usesWebGl);

		final background = new Image(3, 3, 0xFFFF0000);
		Assert.isFalse(!webGl && renderer.attach(background), "Canvas 2D must leave the image on the CPU");
		final sprite = new Image(2, 2);
		sprite.setPixel(0, 0, 0xFF00FF00);
		sprite.setPixel(0, 1, 0x800000FF);
		renderer.draw(background);
		renderer.draw(sprite, 1, 1);
		expectPixel(canvas, webGl, 1, 1, [0, 255, 0, 255]);
		expectPixel(canvas, webGl, 2, 1, [255, 0, 0, 255]);
		expectPixel(canvas, webGl, 1, 2, [127, 0, 128, 255]);

		renderer.clear();
		sprite.setPixel(0, 0, 0xFFFF00FF);
		final bytes = sprite.underlying;
		bytes[bytes.length - 12] = 255;
		bytes[bytes.length - 10] = 255;
		renderer.draw(sprite, 1, 1);
		expectPixel(canvas, webGl, 1, 1, [255, 0, 255, 255]);
		expectPixel(canvas, webGl, 2, 1, [0, 255, 0, 255]);
		expectPixel(canvas, webGl, 0, 0, [0, 0, 0, 0]);
		inverted(renderer, webGl, sprite);
		renderer.dispose();
	}

	/**
		Checks inversion against a reference image and verifies that source pixels survive the draw.
	**/
	function inverted(renderer:CanvasRenderer, webGl:Bool, sprite:Image):Void {
		final original = sprite.getPixel(0, 0);
		final expected = Vision.invert(sprite.clone());
		renderer.clear();
		renderer.drawInverted(sprite);
		for (y in 0...sprite.height) {
			for (x in 0...sprite.width) {
				final color = expected.getPixel(x, y);
				expectPixel(renderer.canvas, webGl, x, y, [color.red, color.green, color.blue, color.alpha]);
			}
		}
		Assert.isFalse(sprite.getPixel(0, 0) != original, "The source changed during drawing");

		sprite.setView(ImageView.rectangle(1, 0, 1, 1));
		renderer.clear();
		renderer.drawInverted(sprite);
		expectPixel(renderer.canvas, webGl, 0, 0, [255, 0, 255, 255]);
		expectPixel(renderer.canvas, webGl, 1, 0, [255, 0, 255, 255]);
	}

	/**
		Reads back a canvas pixel. Converts image y to the WebGL framebuffer’s vertical origin before comparing channels.
	**/
	function expectPixel(canvas:CanvasElement, webGl:Bool, x:Int, y:Int, expected:Array<Int>) {
		final pixel = if (webGl) {
			final rgba = new Uint8Array(4);
			canvas.getContextWebGL2().readPixels(x, canvas.height - 1 - y, 1, 1, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
			[for (index in 0...4) rgba[index]];
		} else {
			final rgba = canvas.getContext2d().getImageData(x, y, 1, 1).data;
			[for (index in 0...4) rgba[index]];
		};
		for (index in 0...4) {
			Assert.floatEquals(expected[index], pixel[index], 1);
		}
	}
	#elseif (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
	/** Checks Windows framebuffer pixels, resizing, presentation and window mode changes. **/
	@:visionTestId("vision.ds.Screen.draw#desktopPixels")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	@:access(vision.ds.Screen)
	function test_draw__desktopPixels():Void {
		final screen = new Screen(0, 0, 16, 16);
		screen.clear(0xFF102030);
		screen.draw(new Image(2, 2, 0xFF00CC88), 4, 6);
		screen.drawInverted(new Image(1, 1, 0xFF0055BB), 8, 9);
		Assert.equals(0xFF102030, screen.capture().getPixel(0, 0));
		Assert.equals(0xFF00CC88, screen.capture().getPixel(4, 6));
		Assert.equals(0xFFFFAA44, screen.capture().getPixel(8, 9));
		Assert.isTrue(screen.hasDisplay);
		screen.setBounds(10, 20, 22, 18);
		Assert.equals(10, screen.x);
		Assert.equals(20, screen.y);
		Assert.equals(22, screen.capture().width);
		Assert.equals(18, screen.capture().height);
		Assert.equals(0xFF00CC88, screen.capture().getPixel(4, 6));
		final native:vision.native.windows.WindowsScreenBackend = cast screen.backend;
		Assert.isTrue(native.present(), "Windows could not present the resized frame");
		Assert.isTrue(screen.minimize());
		Assert.isTrue(screen.maximize());
		Assert.isTrue(screen.fullscreen());
		Assert.isTrue(screen.show());
		Assert.isTrue(screen.processEvents());
		Assert.equals(0xFF00CC88, screen.capture().getPixel(4, 6));
		#if vision_screen_tests
		exerciseNativePixels(screen, native);
		#end
		screen.dispose();
	}

	/** Checks that clear and empty draws do not trigger the callback, then draws two frames and expects one callback. **/
	@:visionTestId("vision.ds.Screen.onFirstDraw#desktop")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_onFirstDraw__desktop() {
		final screen = new Screen(12, 18, 64, 48, {visible: false});
		final image = new Image(9, 7, 0xFF223344);
		Assert.isFalse(screen.x != 12 || screen.y != 18 || screen.width != 64 || screen.height != 48, "Screen geometry changed");
		var firstDraws = 0;
		screen.onFirstDraw = () -> firstDraws++;
		screen.clear();
		screen.draw(new Image(0, 0));
		Assert.equals(0, firstDraws);

		var frames = 0;
		while (frames < 2 && screen.processEvents() && screen.poll()) {
			image.setPixel(1, 1, 0xFF00CC88);
			if (frames == 0) screen.drawInverted(image, 4, 6);
			else screen.draw(image, 4, 6);
			frames++;
		}
		screen.dispose();
		Assert.isFalse(frames != 2 || firstDraws != 1 || screen.poll(), "Screen lifecycle did not match the caller's loop");
	}

	/** Measures the second frame interval and verifies that disposal stops polling and event processing. **/
	@:visionTestId("vision.ds.Screen.poll#desktopFrameWait")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_poll__desktopFrameWait():Void {
		final screen = new Screen(12, 18, 64, 48, {visible: false, frameRate: 20});
		screen.draw(new Image(8, 8, 0xFF102030));
		Assert.isTrue(screen.poll());
		Assert.equals(0.0, screen.deltaTime);
		final started = Timer.stamp();
		Sys.sleep(0.020);
		Assert.isTrue(screen.poll());
		final elapsed = Timer.stamp() - started;
		Assert.isFalse(screen.deltaTime < 0.045
			|| Math.abs(screen.deltaTime - elapsed) > 0.015, "Frame rate or elapsed seconds did not match the frame clock");
		screen.dispose();
		Assert.isFalse(screen.poll() || screen.processEvents(), "Disposed screen reported ready");
	}
	#elseif (cpp && !cppia && (mac || vision_vulkan) && vision_screen_tests)
	/** Opens a native window, exercises frame cadence and presentation, and checks resize and close behavior. **/
	@:visionTestId("vision.ds.Screen.draw#nativeSwapchain")
	@:access(vision.ds.Screen)
	#if mac
	@:access(vision.native.apple.MetalScreenBackend)
	#else
	@:access(vision.native.linux.VulkanScreenBackend)
	#end
	function test_draw__nativeSwapchain():Void {
		final screen = Screen.open(20, 20, 48, 36);
		#if mac
		final backend:vision.native.apple.MetalScreenBackend = cast screen.backend;
		#else
		final backend:vision.native.linux.VulkanScreenBackend = cast screen.backend;
		#end
		Assert.isTrue(screen.hasDisplay);
		#if mac
		Sys.println("Metal adapter: " + vision.native.apple.MetalDevice.adapterName().toString());
		#else
		final windowSystem = vision.native.linux.VulkanScreenBackend.VulkanWindowApi.windowSystem(backend.window).toString();
		Sys.println("Vulkan window system: " + windowSystem);
		Sys.println("Vulkan adapter: " + vision.native.linux.VulkanDevice.adapterName().toString());
		final expected = Sys.getEnv("VISION_TEST_WINDOW_SYSTEM");
		if (expected != null) Assert.equals(expected, windowSystem);
		#end
		Assert.isTrue(screen.poll());
		Assert.isTrue(screen.poll());
		Assert.isTrue(screen.deltaTime >= 0.015);
		exerciseNativePixels(screen, backend);
		#if !mac
		if (windowSystem == "wayland") {
			Assert.isTrue(vision.native.linux.VulkanScreenBackend.VulkanWindowApi.swapchainSizeMatches(backend.window, 64, 50));
			Assert.isTrue(screen.minimize());
			Assert.isTrue(screen.poll());
			Assert.isTrue(screen.show());
			Assert.isTrue(vision.native.linux.VulkanScreenBackend.VulkanWindowApi.swapchainSizeMatches(backend.window, 64, 50));
			Assert.equals(0xffabcdef, screen.capture().getPixel(3, 2));
		}
		#end

		final other = Screen.open(100, 100, 32, 32, {visible: false});
		var closed = false;
		screen.onClose = () -> closed = true;
		#if mac
		vision.native.apple.MetalScreenBackend.MetalWindowApi.requestClose(backend.window);
		#else
		vision.native.linux.VulkanScreenBackend.VulkanWindowApi.requestClose(backend.window);
		#end
		Assert.isTrue(other.processEvents());
		Assert.isFalse(screen.processEvents());
		Assert.isTrue(closed);
		Assert.isFalse(screen.hasDisplay);
		other.close();
	}
	#end

	#if (vision_screen_tests && ((cpp && !cppia && (windows || mac || vision_vulkan)) || (hl && windows && vision_hashlink_screen)))
	/**
		Returns the number of native image readbacks reported by the target device.
	**/
	static function deviceReadbacks():Int {
		#if hl
		return vision.native.windows.HashLinkWindows.readbackCount();
		#elseif windows
		return vision.native.windows.D3D11Device.readbackCount();
		#elseif mac
		return vision.native.apple.MetalDevice.readbackCount();
		#else
		return vision.native.linux.VulkanDevice.readbackCount();
		#end
	}

	/**
		Exercises native frame compositing, device updates and captured pixel correctness.
	**/
	static function exerciseNativePixels(screen:Screen, backend:vision.native.desktop.DesktopScreenBackend):Void {
		final source = new Image(4, 4, 0xff543210);
		final readbacks = deviceReadbacks();
		final sprite = source.accelerate().invert().commit();
		Assert.isTrue(sprite.isGpuBacked);
		screen.clear(0xff112233);
		screen.draw(sprite, 3, 2);
		screen.drawInverted(new Image(1, 1, 0xff0055bb), 8, 9);
		Assert.isTrue(backend.present());
		Assert.equals(readbacks, deviceReadbacks());
		final rendered = screen.capture();
		Assert.equals(0xff112233, rendered.getPixel(0, 0));
		Assert.equals(0xffabcdef, rendered.getPixel(3, 2));
		Assert.equals(0xffffaa44, rendered.getPixel(8, 9));
		Assert.isTrue(deviceReadbacks() > readbacks);
		screen.setBounds(30, 30, 64, 50);
		Assert.isTrue(backend.present());
		final resized = screen.capture();
		Assert.equals(64, resized.width);
		Assert.equals(50, resized.height);
		Assert.equals(0xffabcdef, resized.getPixel(3, 2));
		Assert.equals(0xff000000, resized.getPixel(63, 49));

		final filtered = source.accelerate()
			.fillRect({x: 0, y: 0, width: 2, height: 2}, 0x80112233)
			.resize(8, 8, NearestNeighbor)
			.convolveHorizontal([0, 1, 0])
			.convolveVertical([0, 1, 0]).commit();
		Assert.isTrue(filtered.isGpuBacked);
		Assert.equals(0x80112233, filtered.getPixel(3, 3));
		Assert.equals(0xff543210, filtered.getPixel(4, 4));
		Assert.equals(0xff543210, source.getPixel(0, 0));
		final fallback = source.accelerate().setPixel(1, 0, 0xff123456).invert().commit();
		Assert.isFalse(fallback.isGpuBacked);
		Assert.equals(0xffedcba9, fallback.getPixel(1, 0));
	}
	#end
}
