package vision.ds.specifics;

import vision.ds.Line2D;
import vision.ds.Point2D;
import vision.ds.Circle2D;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.ds.ImageResizeAlgorithm;
import vision.ds.Matrix2D;
import vision.ds.Rectangle;

/**
	Shared signatures for concrete platform image batches. Every target supports
	each command and returns its own batch type from every recording method.
	See the concrete backend's documentation for GPU support and CPU fallbacks.
**/
interface AccelerationBackend<Self> {
	/**
		Queues a snapshot of an image-space selection for subsequent commands.
		Null selects the whole current canvas; an empty region selects no pixels.
		Later edits to the passed view do not alter this batch. Selection changes
		remain local to the batch and preserve the source image's live view.
	**/
	function setView(view:Null<ImageView>):Self;
	/**
		Queues a whole-canvas selection for subsequent commands, as `setView(null)`.
		Earlier commands retain their selection; the source image's view is unchanged.
	**/
	function removeView():Self;
	/** Draws horizontal, vertical or crossed scanlines in image coordinates. Returns this batch. **/
	function crt(?options:CrtOptions):Self;
	/** Adds repeatable monochrome grain to the selected pixels. Returns this batch. **/
	function grain(?options:GrainOptions):Self;
	/** Adjusts tone and color using piecewise linear RGB curves and saturation. Returns this batch. **/
	function grade(options:GradeOptions):Self;
	/**
		Queues a replacement color for every pixel in the active selection.
	**/
	function clear(color:Color):Self;
	/**
		Queues a checked pixel replacement in image coordinates.
	**/
	function setPixel(x:Int, y:Int, color:Color):Self;
	/**
		Queues a line from one endpoint to the other.
	**/
	function drawLine(line:Line2D, color:Color):Self;
	/**
		Queues an outline around the supplied rectangle.
	**/
	function drawRect(bounds:Rectangle, color:Color):Self;
	/**
		Queues the outline of a circle in image coordinates.
	**/
	function drawCircle(circle:Circle2D, color:Color):Self;
	/**
		Queues a filled circle in image coordinates.
	**/
	function fillCircle(circle:Circle2D, color:Color):Self;
	/**
		Queues an ellipse outline from its center and radii in pixels.
	**/
	function drawEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):Self;
	/**
		Queues a filled ellipse from its center and radii in pixels.
	**/
	function fillEllipse(center:Point2D, radiusX:Float, radiusY:Float, color:Color):Self;
	/**
		Queues extraction of a rectangular canvas and translates the active selection into its new coordinates.
	**/
	function crop(bounds:Rectangle):Self;
	/**
		Queues drawing a source image with its top-left corner at the destination coordinate.
	**/
	function blit(source:Image, x:Int, y:Int):Self;
	/**
		Queues filling the rectangle where it overlaps the canvas and the active selection.
	**/
	function fillRect(bounds:Rectangle, color:Color):Self;
	/**
		Queues resampling of the full canvas and scales the active selection to the new dimensions.
	**/
	function resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm):Self;
	/**
		Queues weighted RGB sampling with a two-dimensional kernel. Destination writes follow the view, while samples may come from outside it.
	**/
	function convolve(kernel:Matrix2D):Self;
	/**
		Queues a kernel pass whose weights run left to right across a row.
	**/
	function convolveHorizontal(weights:Array<Float>):Self;
	/**
		Queues a kernel pass whose weights run top to bottom across a column.
	**/
	function convolveVertical(weights:Array<Float>):Self;
	/**
		Queues reversal of the selected RGB intensities.
	**/
	function invert():Self;
	/**
		Queues grayscale conversion. Simple mode averages the channels. The default uses a weighted brightness estimate.
	**/
	function grayscale(simple:Bool = false):Self;
	/**
		Queues conversion of selected pixels to white when the largest RGB channel exceeds level and black otherwise.
	**/
	function threshold(level:Int):Self;
	/**
		Executes the queued operations synchronously. The mode determines whether to update the source or return another image.
	**/
	function commit(mode:ImageCommitMode = NewImage):Image;
}
