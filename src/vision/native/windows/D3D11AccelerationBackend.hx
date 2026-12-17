package vision.native.windows;

#if (windows && ((cpp && !cppia) || (hl && vision_hashlink_screen)))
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
import vision.native.desktop.DesktopImageStorage;
import vision.native.ImageBatch;

/**
	A synchronous image batch for Direct3D 11. All operations are available.

	**CPU fallback.** One unsupported command sends the entire batch to the
	portable executor. Exposed mutable pixel bytes, device limits, or an
	unavailable device can also require CPU execution. The result of a successful
	device batch stays on the GPU. Shader rounding can differ at byte boundaries.
**/
class D3D11AccelerationBackend extends ImageBatch<D3D11AccelerationBackend> {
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

		**CPU preparation.** Snapshots the selection in Haxe. A complex view can require rasterizing
		and uploading a mask. Subsequent pixel operations can use the selection on Direct3D 11.

		@param view Region to snapshot. Null selects the entire current canvas;
		an explicitly empty view permits no selection-aware writes.
		@return This batch for chaining. No queued pixel operation runs until commit.
	**/
	override public function setView(view:Null<ImageView>):D3D11AccelerationBackend
		return super.setView(view);

	/**
		Queues removal of the batch selection for subsequent commands.
		Equivalent to `setView(null)`: later selection-aware commands can write anywhere
		on the current canvas. Earlier commands retain their previous selection.
		Does not remove the source image's live view or change any view object.

		**CPU recording.** Queues a selection reset. Subsequent pixel operations can still run on
		Direct3D 11.

		@return This batch for chaining; execution remains deferred until commit.
	**/
	override public function removeView():D3D11AccelerationBackend
		return super.removeView();

	/**
		Replaces every pixel inside the active view.

		**GPU execution.** Runs on Direct3D 11, including with masked selections. An unavailable
		device can send the entire batch to the CPU.
	**/
	override public function clear(color:Color):D3D11AccelerationBackend
		return super.clear(color);

	/**
		Queues a checked replacement pixel write.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function setPixel(x:Int, y:Int, color:Color):D3D11AccelerationBackend
		return super.setPixel(x, y, color);

	/**
		Queues a line in image coordinates.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function drawLine(line:Line2D, color:Color):D3D11AccelerationBackend
		return super.drawLine(line, color);

	/**
		Queues the outline of an image-space rectangle.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function drawRect(bounds:Rectangle, color:Color):D3D11AccelerationBackend
		return super.drawRect(bounds, color);

	/**
		Queues an outlined circle.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function drawCircle(circle:Circle2D, color:Color):D3D11AccelerationBackend
		return super.drawCircle(circle, color);

	/**
		Queues a filled circle.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function fillCircle(circle:Circle2D, color:Color):D3D11AccelerationBackend
		return super.fillCircle(circle, color);

	/**
		Queues an outlined ellipse.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function drawEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):D3D11AccelerationBackend
		return super.drawEllipse(center, radiusX, radiusY, color);

	/**
		Queues a filled ellipse.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function fillEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):D3D11AccelerationBackend
		return super.fillEllipse(center, radiusX, radiusY, color);

	/**
		Queues a canvas crop. Reads the whole source rectangle and translates the batch selection.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function crop(bounds:Rectangle):D3D11AccelerationBackend
		return super.crop(bounds);

	/**
		Queues an alpha-blended stamp at the given image coordinate. The source image reference is
		retained through commit.

		**CPU only.** The Direct3D 11 batch executor lacks a native implementation for this
		operation. Queuing it makes the entire batch run on the CPU.
	**/
	override public function blit(source:Image, x:Int, y:Int):D3D11AccelerationBackend
		return super.blit(source, x, y);

	/**
		Queues an RGBA replacement fill using image coordinates and the active view.

		**GPU execution.** Runs on Direct3D 11 when the rectangle fits inside the canvas. **CPU
		fallback.** A rectangle that extends outside the canvas sends the entire batch to the CPU
		for clipping.
	**/
	override public function fillRect(bounds:Rectangle, color:Color):D3D11AccelerationBackend
		return super.fillRect(bounds, color);

	/**
		Queues canvas resampling and scales the batch selection with the canvas. The entire canvas
		is resampled.

		**GPU execution.** Direct3D 11 supports nearest-neighbor and bilinear resampling for
		positive dimensions up to 16384 per side, subject to device limits. **CPU fallback.** Other
		modes or sizes send the batch to the CPU.
	**/
	override public function resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm):D3D11AccelerationBackend
		return super.resize(width, height, algorithm);

	/**
		Queues an odd-sized RGB kernel with clamped borders and preserved alpha.

		**GPU execution.** Direct3D 11 supports kernels with up to 81 finite weights. **CPU
		fallback.** Larger kernels send the batch to the CPU.
	**/
	override public function convolve(kernel:Matrix2D):D3D11AccelerationBackend
		return super.convolve(kernel);

	/**
		Queues a horizontal pass with clamped borders, rounded RGB, and preserved alpha.

		**GPU execution.** Direct3D 11 supports kernels with up to 81 finite weights. **CPU
		fallback.** Larger kernels send the batch to the CPU.
	**/
	override public function convolveHorizontal(weights:Array<Float>):D3D11AccelerationBackend
		return super.convolveHorizontal(weights);

	/**
		Queues a vertical pass with clamped borders, rounded RGB, and preserved alpha.

		**GPU execution.** Direct3D 11 supports kernels with up to 81 finite weights. **CPU
		fallback.** Larger kernels send the batch to the CPU.
	**/
	override public function convolveVertical(weights:Array<Float>):D3D11AccelerationBackend
		return super.convolveVertical(weights);

	/**
		Draws horizontal, vertical or crossed scanlines in image coordinates. Queues a snapshot of the options and preserves alpha.

		**CPU fallback.** This command sends the entire batch to the portable executor.
		@return This batch for chaining.
	**/
	override public function crt(?options:CrtOptions):D3D11AccelerationBackend
		return super.crt(options);

	/**
		Adds repeatable monochrome grain to the selected pixels. Queues a snapshot of the options and preserves alpha.

		**CPU fallback.** This command sends the entire batch to the portable executor.
		@return This batch for chaining.
	**/
	override public function grain(?options:GrainOptions):D3D11AccelerationBackend
		return super.grain(options);

	/**
		Adjusts tone and color using piecewise linear RGB curves and saturation. Queues a snapshot of the options and preserves alpha.

		**CPU fallback.** This command sends the entire batch to the portable executor.
		@return This batch for chaining.
	**/
	override public function grade(options:GradeOptions):D3D11AccelerationBackend
		return super.grade(options);

	/**
		Queues RGB inversion with opaque alpha.

		**GPU execution.** Runs on Direct3D 11, including with masked selections. An unavailable
		device can send the entire batch to the CPU.
	**/
	override public function invert():D3D11AccelerationBackend
		return super.invert();

	/**
		Queues grayscale conversion. Simple mode averages the RGB channels.

		**GPU execution.** Runs on Direct3D 11, including with masked selections. An unavailable
		device can send the entire batch to the CPU.
	**/
	override public function grayscale(simple:Bool = false):D3D11AccelerationBackend
		return super.grayscale(simple);

	/**
		Queues a binary threshold against the largest RGB channel.

		**GPU execution.** Runs on Direct3D 11, including with masked selections. An unavailable
		device can send the entire batch to the CPU.
	**/
	override public function threshold(level:Int):D3D11AccelerationBackend
		return super.threshold(level);

	/**
		Executes the batch once. In-place commit preserves the identity of the source.

		**GPU execution.** Tries Direct3D 11 for the entire queue. **CPU fallback.** An unsupported
		command, exposed mutable pixel bytes, or an unavailable device makes the full queue run on
		the CPU.
	**/
	override public function commit(mode:ImageCommitMode = NewImage):Image
		return super.commit(mode);

	/**
		Attempts the shared D3D11 desktop batch path. The portable implementation handles queues that cannot complete on the device.
	**/
	function execute(mode:ImageCommitMode):Image {
		final result = DesktopImageStorage.execute(source, commands, mode, initialView);
		return result == null ? executeOnCpu(mode) : result;
	}
}
#end
