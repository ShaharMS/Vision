import js.Browser;
import vision.ds.Image;
import vision.native.browser.CanvasRenderer;
import vision.native.portable.CpuImage;

/**
	Compares drawing with WebGL inversion to drawing CPU-inverted pixels, with both fresh and reused CPU results.
**/
class BrowserInversionBenchmark {
	/**
		Creates a fixed input and measures cold and warmed draw paths. Publishes per-frame results and renderer details in the browser document.
	**/
	static function main() {
		final canvas = Browser.document.createCanvasElement();
		canvas.width = canvas.height = 1024;
		final renderer = new CanvasRenderer(canvas);
		final graphicsContext = canvas.getContextWebGL2();
		if (!renderer.usesWebGl) throw "WebGL unavailable";
		final info = graphicsContext.getExtension("WEBGL_debug_renderer_info");
		final source = new Image(1024, 1024, 0x80305593);
		source.setPixel(40, 54, 0xFFABCDEF);
		/**
			Clones the sample image and applies the CPU invert operation.
		**/
		function invertOnCpu():Image {
			final image = source.clone();
			CpuImage.apply(image, Invert, 0);
			return image;
		}
		final cached = invertOnCpu();
		final gpu = () -> renderer.drawInverted(source);
		final cpu = () -> renderer.draw(invertOnCpu());
		final cpuCached = () -> renderer.draw(cached);
		/**
			Drains pending WebGL work, executes the requested number of draw calls, then waits for completion and divides elapsed milliseconds by the frame count.
		**/
		function measure(draw:Void->Void, frames:Int) {
			graphicsContext.finish();
			final start = Browser.window.performance.now();
			for (_ in 0...frames) draw();
			graphicsContext.finish();
			return (Browser.window.performance.now() - start) / frames;
		}
		final coldGpu = measure(gpu, 1);
		final coldCpu = measure(cpu, 1);
		measure(gpu, 10);
		measure(cpu, 10);
		final samples = [for (trial in 0...5) {
			gpu: measure(gpu, 30),
			cpu: measure(cpu, 30),
			cpuCached: measure(cpuCached, 30)
		}];
		final results:Dynamic = {
			renderer: info == null ? null : graphicsContext.getParameter(info.UNMASKED_RENDERER_WEBGL),
			coldGpu: coldGpu, coldCpu: coldCpu, warmMilliseconds: samples,
			glError: graphicsContext.getError()
		};
		renderer.dispose();
		Browser.document.body.setAttribute("data-result", "pass");
		Browser.document.body.innerText = haxe.Json.stringify(results);
	}
}
