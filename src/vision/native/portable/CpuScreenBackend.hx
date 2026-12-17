package vision.native.portable;

import vision.Vision;
import vision.ds.Color;
import vision.native.ScreenBackend.ScreenWindowMode;
import vision.ds.Image;
import vision.native.ScreenBackend.ScreenDriver;

/** A persistent drawing surface that needs no system window or graphics context. **/
@:noCompletion
class CpuScreenBackend implements ScreenDriver {
	var frame:Image;

	/**
		Allocates a black in-memory frame with the requested dimensions.
	**/
	public function new(width:Int, height:Int) {
		frame = new Image(width, height, Color.BLACK);
	}

	/**
		Resizes the frame. The position arguments have no effect on an in-memory surface.
	**/
	public function setBounds(x:Int, y:Int, width:Int, height:Int):Void {
		frame = resizedFrame(width, height);
	}

	/**
		Returns the existing frame at the same size, or copies overlap into a new black frame.
	**/
	function resizedFrame(width:Int, height:Int):Image {
		if (width == frame.width && height == frame.height) return frame;
		final result = new Image(width, height, Color.BLACK);
		final columns = Std.int(Math.min(width, frame.width));
		final rows = Std.int(Math.min(height, frame.height));
		for (y in 0...rows)
			for (x in 0...columns) result.setPixel(x, y, frame.getPixel(x, y));
		return result;
	}

	/**
		Replaces every pixel of the in-memory frame.
	**/
	public function clear(color:Color):Void {
		frame.fillRect(0, 0, frame.width, frame.height, color);
	}

	/**
		Blends source pixels over the frame. Computes the source rectangle that fits on the destination before iterating.
	**/
	public function draw(image:Image, x:Int, y:Int):Void {
		final left = Std.int(Math.max(0, -x));
		final top = Std.int(Math.max(0, -y));
		final right = Std.int(Math.min(image.width, frame.width - x));
		final bottom = Std.int(Math.min(image.height, frame.height - y));
		for (row in top...bottom)
			for (column in left...right)
				frame.paintPixel(x + column, y + row, image.getPixel(column, row));
	}

	/**
		Inverts a copy of the source, then draws it with the usual clipping and blending.
	**/
	public function drawInverted(image:Image, x:Int, y:Int):Void {
		draw(Vision.invert(image.clone()), x, y);
	}

	/**
		Returns an independent copy of the current frame.
	**/
	public function capture():Image return frame.clone();
	/**
		Returns false because the in-memory driver has no presentation modes.
	**/
	public function setWindowMode(mode:ScreenWindowMode):Bool return false;
	/**
		Returns true because there is no platform event loop or window close event.
	**/
	public function processEvents():Bool return true;
	/**
		Returns false for the in-memory driver.
	**/
	public function hasWindow():Bool return false;



	/**
		Drops the frame reference.
	**/
	public function dispose():Void {
		frame = null;
	}
}
