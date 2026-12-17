package vision.native.portable;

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
import vision.native.ImageBatch;

/**
	A synchronous image batch for targets using packed CPU pixels.
	Every command in this backend uses the portable Haxe implementation.
	View snapshots and selection masks are also prepared on the CPU.
**/
class CpuAccelerationBackend extends ImageBatch<CpuAccelerationBackend> {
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

		**CPU preparation.** Snapshots the selection in Haxe. A procedural or complex view can
		require rasterizing a mask.

		@param view Region to snapshot. Null selects the entire current canvas;
		an explicitly empty view permits no selection-aware writes.
		@return This batch for chaining. No queued pixel operation runs until commit.
	**/
	override public function setView(view:Null<ImageView>):CpuAccelerationBackend
		return super.setView(view);

	/**
		Queues removal of the batch selection for subsequent commands.
		Equivalent to `setView(null)`: later selection-aware commands can write anywhere
		on the current canvas. Earlier commands retain their previous selection.
		Does not remove the source image's live view or change any view object.

		**CPU recording.** Queues a selection reset.

		@return This batch for chaining; execution remains deferred until commit.
	**/
	override public function removeView():CpuAccelerationBackend
		return super.removeView();

	/**
		Replaces every pixel inside the active view.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function clear(color:Color):CpuAccelerationBackend
		return super.clear(color);

	/**
		Queues a checked replacement pixel write.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function setPixel(x:Int, y:Int, color:Color):CpuAccelerationBackend
		return super.setPixel(x, y, color);

	/**
		Queues a line in image coordinates.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function drawLine(line:Line2D, color:Color):CpuAccelerationBackend
		return super.drawLine(line, color);

	/**
		Queues the outline of an image-space rectangle.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function drawRect(bounds:Rectangle, color:Color):CpuAccelerationBackend
		return super.drawRect(bounds, color);

	/**
		Queues an outlined circle.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function drawCircle(circle:Circle2D, color:Color):CpuAccelerationBackend
		return super.drawCircle(circle, color);

	/**
		Queues a filled circle.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function fillCircle(circle:Circle2D, color:Color):CpuAccelerationBackend
		return super.fillCircle(circle, color);

	/**
		Queues an outlined ellipse.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function drawEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):CpuAccelerationBackend
		return super.drawEllipse(center, radiusX, radiusY, color);

	/**
		Queues a filled ellipse.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function fillEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):CpuAccelerationBackend
		return super.fillEllipse(center, radiusX, radiusY, color);

	/**
		Queues a canvas crop. Reads the whole source rectangle and translates the batch selection.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function crop(bounds:Rectangle):CpuAccelerationBackend
		return super.crop(bounds);

	/**
		Queues an alpha-blended stamp at the given image coordinate. The source image reference is
		retained through commit.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function blit(source:Image, x:Int, y:Int):CpuAccelerationBackend
		return super.blit(source, x, y);

	/**
		Queues an RGBA replacement fill using image coordinates and the active view.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function fillRect(bounds:Rectangle, color:Color):CpuAccelerationBackend
		return super.fillRect(bounds, color);

	/**
		Queues canvas resampling and scales the batch selection with the canvas. The entire canvas
		is resampled.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm):CpuAccelerationBackend
		return super.resize(width, height, algorithm);

	/**
		Queues an odd-sized RGB kernel with clamped borders and preserved alpha.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function convolve(kernel:Matrix2D):CpuAccelerationBackend
		return super.convolve(kernel);

	/**
		Queues a horizontal pass with clamped borders, rounded RGB, and preserved alpha.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function convolveHorizontal(weights:Array<Float>):CpuAccelerationBackend
		return super.convolveHorizontal(weights);

	/**
		Queues a vertical pass with clamped borders, rounded RGB, and preserved alpha.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function convolveVertical(weights:Array<Float>):CpuAccelerationBackend
		return super.convolveVertical(weights);

	/**
		Draws horizontal, vertical or crossed scanlines in image coordinates. Queues a snapshot of the options and preserves alpha.

		**CPU execution.** The portable executor applies this filter at commit.
		@return This batch for chaining.
	**/
	override public function crt(?options:CrtOptions):CpuAccelerationBackend
		return super.crt(options);

	/**
		Adds repeatable monochrome grain to the selected pixels. Queues a snapshot of the options and preserves alpha.

		**CPU execution.** The portable executor applies this filter at commit.
		@return This batch for chaining.
	**/
	override public function grain(?options:GrainOptions):CpuAccelerationBackend
		return super.grain(options);

	/**
		Adjusts tone and color using piecewise linear RGB curves and saturation. Queues a snapshot of the options and preserves alpha.

		**CPU execution.** The portable executor applies this filter at commit.
		@return This batch for chaining.
	**/
	override public function grade(options:GradeOptions):CpuAccelerationBackend
		return super.grade(options);

	/**
		Queues RGB inversion with opaque alpha.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function invert():CpuAccelerationBackend
		return super.invert();

	/**
		Queues grayscale conversion. Simple mode averages the RGB channels.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function grayscale(simple:Bool = false):CpuAccelerationBackend
		return super.grayscale(simple);

	/**
		Queues a binary threshold against the largest RGB channel.

		**CPU execution.** Queues the command for the portable Haxe executor. Pixel processing runs
		at commit.
	**/
	override public function threshold(level:Int):CpuAccelerationBackend
		return super.threshold(level);

	/**
		Executes the batch once. In-place commit preserves the identity of the source.

		**CPU execution.** Applies the entire batch synchronously using the portable Haxe executor.
	**/
	override public function commit(mode:ImageCommitMode = NewImage):Image
		return super.commit(mode);

	/** Applies all recorded commands on the CPU. **/
	function execute(mode:ImageCommitMode):Image return executeOnCpu(mode);
}
