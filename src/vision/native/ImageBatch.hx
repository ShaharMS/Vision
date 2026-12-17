package vision.native;

import vision.algorithms.PixelFilters;
import vision.ds.specifics.CrtOptions;
import vision.ds.specifics.GrainOptions;
import vision.ds.specifics.GradeOptions;
import vision.ds.Line2D;
import vision.ds.Point2D;
import vision.ds.Circle2D;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.ds.ImageResizeAlgorithm;
import vision.ds.Matrix2D;
import vision.ds.Rectangle;
import vision.ds.specifics.AccelerationBackend;
import vision.ds.specifics.ImageCommand;
import vision.ds.specifics.ImageCommitMode;
import vision.exceptions.VisionError;
import vision.native.portable.CpuBatchExecutor;

/**
	Records commands and owns the lifetime of a single-use image batch.
	Arguments such as rectangles and filter weights are copied when recorded.
	The concrete backend selects an executor at commit, when source pixels are read.

	Each backend supplies its own class as `Batch` so every recording method
	returns that same concrete type, including when execution needs the CPU.
**/
@:noCompletion
abstract class ImageBatch<Batch:ImageBatch<Batch>> implements AccelerationBackend<Batch> {
	final source:Image;
	final initialView:Null<ImageView>;
	final commands:Array<ImageCommand> = [];
	var closed = false;

	/** Opens a batch without changing the image. **/
	public function new(source:Image) {
		this.source = source;
		final view = source.getView();
		if (view != null) view.compile(source.width, source.height);
		initialView = view == null ? null : view.snapshot();
	}

	/**
		Queues a selection change affecting only commands recorded after this call.
		The view is snapshotted synchronously now, before commit: later edits to it
		or its source regions do not change the recorded selection. Procedural views
		are evaluated into masks when snapshotted. Coordinates use image space, not
		a local origin at the selection's top-left corner.

		Selection changes are local to the batch and never replace the source image's
		live view, including when committed in place. A new-image commit has no view.
		Filters restrict destination writes but may read neighboring unselected pixels.
		Canvas crop translates the selection. Canvas resize scales it. Snapshotting
		is host work and may build a mask for a procedural or complex view.
		See the concrete backend for which selections it can use on the GPU.

		@param view Region to snapshot. Null selects the entire current canvas;
		an explicitly empty view permits no selection-aware writes.
		@return This batch for chaining. No queued pixel operation runs until commit.
	**/
	public function setView(view:Null<ImageView>):Batch {
		if (view != null) view.compile(source.width, source.height);
		return record(SelectView(view == null ? null : view.snapshot()));
	}

	/**
		Queues removal of the batch selection for subsequent commands.
		Equivalent to `setView(null)`: later selection-aware commands can write anywhere
		on the current canvas. Earlier commands retain their previous selection.
		Does not remove the source image's live view or change any view object.

		@return This batch for chaining; execution remains deferred until commit.
	**/
	public function removeView():Batch return record(SelectView(null));

	/** Replaces every pixel inside the active view. **/
	public function clear(color:Color):Batch {
		return record(Clear(color));
	}

	/** Queues a checked replacement pixel write. **/
	public function setPixel(x:Int, y:Int, color:Color):Batch {
		return record(SetPixel(x, y, color));
	}

	/** Queues a line in image coordinates. **/
	public function drawLine(line:Line2D, color:Color):Batch {
		return record(DrawLine(new Line2D(line.start.copy(), line.end.copy()), color));
	}

	/** Queues the outline of an image-space rectangle. **/
	public function drawRect(bounds:Rectangle, color:Color):Batch {
		return record(DrawRectangle(copyBounds(bounds), color));
	}

	/** Queues an outlined circle. **/
	public function drawCircle(circle:Circle2D, color:Color):Batch {
		return record(Ellipse(Math.round(circle.center.x), Math.round(circle.center.y), Math.round(circle.radius), Math.round(circle.radius), color, false));
	}

	/** Queues a filled circle. **/
	public function fillCircle(circle:Circle2D, color:Color):Batch {
		return record(Ellipse(Math.round(circle.center.x), Math.round(circle.center.y), Math.round(circle.radius), Math.round(circle.radius), color, true));
	}

	/** Queues an outlined ellipse. **/
	public function drawEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):Batch {
		return record(Ellipse(Math.round(center.x), Math.round(center.y), Math.round(radiusX), Math.round(radiusY), color, false));
	}

	/** Queues a filled ellipse. **/
	public function fillEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):Batch {
		return record(Ellipse(Math.round(center.x), Math.round(center.y), Math.round(radiusX), Math.round(radiusY), color, true));
	}

	/** Queues a canvas crop. Reads the whole source rectangle and translates the batch selection. **/
	public function crop(bounds:Rectangle):Batch {
		return record(Crop(copyBounds(bounds)));
	}

	/**
		Queues an alpha-blended stamp at the given image coordinate. The source image reference is retained through commit.
	**/
	public function blit(source:Image, x:Int, y:Int):Batch {
		return record(Blit(source, x, y));
	}

	/** Queues an RGBA replacement fill using image coordinates and the active view. **/
	public function fillRect(bounds:Rectangle, color:Color):Batch {
		return record(FillRectangle({x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height}, color));
	}

	/** Queues canvas resampling and scales the batch selection with the canvas. The entire canvas is resampled. **/
	public function resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm):Batch {
		if (width < 0 || height < 0) throw new VisionError("Resize dimensions must be nonnegative.", "Image batch");
		return record(Resize(width, height, algorithm));
	}

	/** Queues an odd-sized RGB kernel with clamped borders and preserved alpha. **/
	public function convolve(kernel:Matrix2D):Batch {
		return record(Convolve(kernel.clone()));
	}

	/** Queues a horizontal pass with clamped borders, rounded RGB, and preserved alpha. **/
	public function convolveHorizontal(weights:Array<Float>):Batch {
		return axis(weights, false);
	}

	/** Queues a vertical pass with clamped borders, rounded RGB, and preserved alpha. **/
	public function convolveVertical(weights:Array<Float>):Batch {
		return axis(weights, true);
	}

	/** Draws horizontal, vertical or crossed scanlines in image coordinates. Options are captured when queued. **/
	public function crt(?options:CrtOptions):Batch return record(Filter(PixelFilters.crt(options)));

	/** Adds repeatable monochrome grain to the selected pixels. Options are captured when queued. **/
	public function grain(?options:GrainOptions):Batch return record(Filter(PixelFilters.grain(options)));

	/** Adjusts tone and color using piecewise linear RGB curves and saturation. Options are captured when queued. **/
	public function grade(options:GradeOptions):Batch return record(Filter(PixelFilters.grade(options)));

	/** Queues RGB inversion with opaque alpha. **/
	public function invert():Batch return record(Transform(Invert, 0));

	/** Queues grayscale conversion. Simple mode averages the RGB channels. **/
	public function grayscale(simple:Bool = false):Batch {
		return record(Transform(simple ? SimpleGrayscale : Grayscale, 0));
	}

	/** Queues a binary threshold against the largest RGB channel. **/
	public function threshold(level:Int):Batch return record(Transform(BlackAndWhite, level));

	/** Executes the batch once. In-place commit preserves the identity of the source. **/
	public function commit(mode:ImageCommitMode = NewImage):Image {
		checkOpen();
		closed = true;

		return execute(mode);
	}

	/** Lets the concrete backend choose how to execute the recorded commands. **/
	abstract function execute(mode:ImageCommitMode):Image;

	/** Executes the original batch against packed host pixels. **/
	function executeOnCpu(mode:ImageCommitMode):Image return CpuBatchExecutor.execute(source, commands, mode, initialView);

	/**
		Validates finite, odd-length weights, copies them, and records a one-axis convolution.
	**/
	function axis(weights:Array<Float>, vertical:Bool):Batch {
		if (weights.length == 0 || weights.length % 2 == 0)
			throw new VisionError("Filter weights must have positive odd length.", "Image batch");
		for (weight in weights)
			if (#if !static weight == null || #end !Math.isFinite(weight))
				throw new VisionError("Filter weights must be finite.", "Image batch");
		return record(ConvolveAxis(weights.copy(), vertical));
	}

	/**
		Copies an input rectangle so later caller edits do not alter the recorded bounds.
	**/
	static function copyBounds(bounds:Rectangle):Rectangle {
		return {x: bounds.x, y: bounds.y, width: bounds.width, height: bounds.height};
	}

	/**
		Appends a command to the open batch and returns the batch for chaining.
	**/
	function record(command:ImageCommand):Batch {
		checkOpen();
		commands.push(command);
		// The concrete backend passes its own type as Batch.
		return cast this;
	}

	/**
		Raises VisionError after the batch has been committed.
	**/
	function checkOpen():Void {
		if (closed) throw new VisionError("This image batch is already committed.", "Image batch");
	}
}
