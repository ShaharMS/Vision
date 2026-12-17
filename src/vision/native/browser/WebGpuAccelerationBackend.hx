package vision.native.browser;

#if js
import vision.ds.specifics.CrtOptions;
import vision.ds.specifics.GrainOptions;
import vision.ds.specifics.GradeOptions;
import vision.ds.Circle2D;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageResizeAlgorithm;
import vision.ds.ImageView;
import vision.ds.Line2D;
import vision.ds.Matrix2D;
import vision.ds.Point2D;
import vision.ds.Rectangle;
import vision.ds.specifics.ImageCommitMode;
import vision.native.ImageBackend.ImageOperation;
import vision.native.ImageBatch;

/**
	A synchronous browser image batch that prefers WebGPU. All operations are
	available while the device is starting or when the browser has no GPU support.

	**Fallback.** The entire batch uses WebGL when it cannot run on WebGPU. If
	WebGL also cannot execute the queue, the entire batch runs on the CPU.
	Synchronous pixel reads of a WebGPU result replay transforms on the CPU.
**/
class WebGpuAccelerationBackend extends ImageBatch<WebGpuAccelerationBackend> {
	/**
		Queues a selection change affecting only commands recorded after this call.
		The view is snapshotted synchronously now, before commit: later edits to it
		or its source regions do not change the recorded selection. Procedural views
		are evaluated into masks when snapshotted. Coordinates use image space, not
		a local origin at the selection's top-left corner.

		Selection changes are local to the batch and never replace the source image's
		live view, including when committed in place. A new-image commit has no view.
		Filters restrict destination writes but may read neighboring unselected pixels.
		Canvas crop translates the selection. Canvas resize scales it.

		**CPU preparation.** Snapshots the selection in Haxe. WebGPU handles rectangular selections.
		A complex mask sends the entire batch to WebGL if available, or to the CPU.

		@param view Region to snapshot. Null selects the entire current canvas;
		an explicitly empty view permits no selection-aware writes.
		@return This batch for chaining. No queued pixel operation runs until commit.
	**/
	override public function setView(view:Null<ImageView>):WebGpuAccelerationBackend
		return super.setView(view);

	/**
		Queues removal of the batch selection for subsequent commands.
		Equivalent to `setView(null)`: later selection-aware commands can write anywhere
		on the current canvas. Earlier commands retain their previous selection.
		Does not remove the source image's live view or change any view object.

		**CPU recording.** Queues a selection reset. Subsequent transforms can still run on the GPU.

		@return This batch for chaining; execution remains deferred until commit.
	**/
	override public function removeView():WebGpuAccelerationBackend
		return super.removeView();

	/**
		Replaces every pixel inside the active view.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function clear(color:Color):WebGpuAccelerationBackend
		return super.clear(color);

	/**
		Queues a checked replacement pixel write.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function setPixel(x:Int, y:Int, color:Color):WebGpuAccelerationBackend
		return super.setPixel(x, y, color);

	/**
		Queues a line in image coordinates.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function drawLine(line:Line2D, color:Color):WebGpuAccelerationBackend
		return super.drawLine(line, color);

	/**
		Queues the outline of an image-space rectangle.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function drawRect(bounds:Rectangle, color:Color):WebGpuAccelerationBackend
		return super.drawRect(bounds, color);

	/**
		Queues an outlined circle.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function drawCircle(circle:Circle2D, color:Color):WebGpuAccelerationBackend
		return super.drawCircle(circle, color);

	/**
		Queues a filled circle.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function fillCircle(circle:Circle2D, color:Color):WebGpuAccelerationBackend
		return super.fillCircle(circle, color);

	/**
		Queues an outlined ellipse.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function drawEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):WebGpuAccelerationBackend
		return super.drawEllipse(center, radiusX, radiusY, color);

	/**
		Queues a filled ellipse.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function fillEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):WebGpuAccelerationBackend
		return super.fillEllipse(center, radiusX, radiusY, color);

	/**
		Queues a canvas crop. Reads the whole source rectangle and translates the batch selection.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function crop(bounds:Rectangle):WebGpuAccelerationBackend
		return super.crop(bounds);

	/**
		Queues an alpha-blended stamp at the given image coordinate. The source image reference is
		retained through commit.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function blit(source:Image, x:Int, y:Int):WebGpuAccelerationBackend
		return super.blit(source, x, y);

	/**
		Queues an RGBA replacement fill using image coordinates and the active view.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function fillRect(bounds:Rectangle, color:Color):WebGpuAccelerationBackend
		return super.fillRect(bounds, color);

	/**
		Queues canvas resampling and scales the batch selection with the canvas. The entire canvas
		is resampled.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm):WebGpuAccelerationBackend
		return super.resize(width, height, algorithm);

	/**
		Queues an odd-sized RGB kernel with clamped borders and preserved alpha.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function convolve(kernel:Matrix2D):WebGpuAccelerationBackend
		return super.convolve(kernel);

	/**
		Queues a horizontal pass with clamped borders, rounded RGB, and preserved alpha.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function convolveHorizontal(weights:Array<Float>):WebGpuAccelerationBackend
		return super.convolveHorizontal(weights);

	/**
		Queues a vertical pass with clamped borders, rounded RGB, and preserved alpha.

		**CPU only.** WebGPU and WebGL omit this operation. Queuing this
		operation makes the entire batch run on the CPU.
	**/
	override public function convolveVertical(weights:Array<Float>):WebGpuAccelerationBackend
		return super.convolveVertical(weights);

	/**
		Draws horizontal, vertical or crossed scanlines in image coordinates. Queues a snapshot of the options and preserves alpha.

		**GPU execution.** WebGPU supports rectangular selections. Other selections or an unavailable device use CPU fallback for the batch.
		@return This batch for chaining.
	**/
	override public function crt(?options:CrtOptions):WebGpuAccelerationBackend
		return super.crt(options);

	/**
		Adds repeatable monochrome grain to the selected pixels. Queues a snapshot of the options and preserves alpha.

		**GPU execution.** WebGPU supports rectangular selections. Other selections or an unavailable device use CPU fallback for the batch.
		@return This batch for chaining.
	**/
	override public function grain(?options:GrainOptions):WebGpuAccelerationBackend
		return super.grain(options);

	/**
		Adjusts tone and color using piecewise linear RGB curves and saturation. Queues a snapshot of the options and preserves alpha.

		**GPU execution.** WebGPU supports rectangular selections. Other selections or an unavailable device use CPU fallback for the batch.
		@return This batch for chaining.
	**/
	override public function grade(options:GradeOptions):WebGpuAccelerationBackend
		return super.grade(options);

	/**
		Queues RGB inversion with opaque alpha.

		**GPU execution.** WebGPU handles rectangular selections. WebGL supports masks and can take
		over during WebGPU startup. The CPU runs the batch if neither GPU backend can execute it.
	**/
	override public function invert():WebGpuAccelerationBackend
		return super.invert();

	/**
		Queues grayscale conversion. Simple mode averages the RGB channels.

		**GPU execution.** With `simple = true`, WebGPU averages the channels for rectangular
		selections. WebGL supports masks. **CPU fallback.** The default weighted calculation sends
		the entire batch to the CPU.
	**/
	override public function grayscale(simple:Bool = false):WebGpuAccelerationBackend
		return super.grayscale(simple);

	/**
		Queues a binary threshold against the largest RGB channel.

		**GPU execution.** WebGPU handles rectangular selections. WebGL supports masks and can take
		over during WebGPU startup. The CPU runs the batch if neither GPU backend can execute it.
	**/
	override public function threshold(level:Int):WebGpuAccelerationBackend
		return super.threshold(level);

	/**
		Executes the batch once. In-place commit preserves the identity of the source.

		**GPU execution.** Tries WebGPU first and then WebGL. **CPU fallback.** The CPU executes the
		whole queue if neither device can run it. Synchronous reads of WebGPU results replay
		transforms on the CPU.
	**/
	override public function commit(mode:ImageCommitMode = NewImage):Image
		return super.commit(mode);

	/** Tries WebGPU, then WebGL, then the portable executor. **/
	function execute(mode:ImageCommitMode):Image {
		final gpuResult = tryExecute(mode);
		if (gpuResult != null) return gpuResult;
		final glResult = WebGLAccelerationBackend.tryExecute(source, commands, mode, initialView);
		return glResult == null ? executeOnCpu(mode) : glResult;
	}

	/** Verifies the whole batch before submitting any GPU work to an independent result. **/
	function tryExecute(mode:ImageCommitMode):Null<Image> {
		if (commands.length == 0) return null;
		if (WebGpuDevice.ready == null) {
			WebGpuDevice.request();
			return null;
		}
		if (initialView != null && initialView.compile(source.width, source.height).mask != null) return null;
		for (command in commands) switch command {
			case SelectView(view):
				if (view != null && view.compile(source.width, source.height).mask != null) return null;
			case Filter(_):
			case Transform(operation, _) if (operation != Grayscale):
			default: return null;
		}
		final result = source.clone().setView(initialView);
		for (command in commands) switch command {
			case SelectView(view): result.setView(view);
			case Filter(filter):
				if (!WebGpuImageBackend.applyView(result, null, 0, filter)) return null;
			case Transform(operation, value):
				if (!WebGpuImageBackend.applyView(result, operation, value)) return null;
			default:
		}
		if (mode == InPlace) {
			source.backend().takePixelsFrom(result.backend());
			return source;
		}
		return result.removeView();
	}
}
#end
