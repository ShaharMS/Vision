package vision.native.portable;

using vision.tools.ImageTools;

import vision.algorithms.PixelFilters;
import vision.Vision;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.ds.Matrix2D;
import vision.ds.specifics.ImageCommand;
import vision.ds.specifics.ImageCommitMode;
import vision.exceptions.VisionError;

/** Executes ordered batch commands using packed CPU pixels. **/
@:noCompletion
class CpuBatchExecutor {
	/**
		Applies queued commands in order to a working copy of the source. Selection
		commands change the working view. Crop translates that view and resize scales
		it. A new-image commit returns the working raster without a view. An in-place
		commit copies the completed pixels back only after checking the dimensions,
		and keeps the original selection attached to the source.
	**/
	public static function execute(source:Image, commands:Array<ImageCommand>, mode:ImageCommitMode, initialView:Null<ImageView>):Image {
		var result = source.clone().setView(initialView);
		for (command in commands) switch command {
			case SelectView(view): result.setView(view);
			case Clear(color):
				result.forEachPixelInView((x, y, _) -> result.setUnsafePixel(x, y, color));
			case SetPixel(x, y, color):
				result.setPixel(x, y, color);
			case DrawLine(line, color):
				result.drawLine2D(line, color);
			case DrawRectangle(bounds, color):
				result.drawRect(bounds.x, bounds.y, bounds.width, bounds.height, color);
			case Ellipse(x, y, radiusX, radiusY, color, fill):
				if (fill) result.fillEllipse(x, y, radiusX, radiusY, color);
				else result.drawEllipse(x, y, radiusX, radiusY, color);
			case Crop(bounds):
				final selection = result.getView();
				result = result.getImagePortion(bounds).setView(selection == null ? null : selection.translate(-bounds.x, -bounds.y));
			case Blit(image, x, y):
				result.stamp(x, y, image);
			case FillRectangle(bounds, color):
				result.fillRect(bounds.x, bounds.y, bounds.width, bounds.height, color);
			case Resize(width, height, algorithm):
				result = result.resize(width, height, algorithm);
			case Convolve(kernel):
				result = Vision.convolve(result, kernel);
			case ConvolveAxis(weights, vertical):
				final rows = vertical ? [for (weight in weights) [weight]] : [weights];
				result = Vision.convolve(result, Matrix2D.fromRows(rows));
			case Filter(filter):
				result.forEachPixelInView((x, y, pixel) -> result.setUnsafePixel(x, y, PixelFilters.apply(filter, x, y, pixel)));
			case Transform(operation, value):
				CpuImage.apply(result, operation, value);
		}
		if (mode == NewImage) return result.removeView();
		if (result.width != source.width || result.height != source.height)
			throw new VisionError("An in-place batch must retain its original dimensions.", "Image batch");
		source.backend().copyFrom(result.backend());
		return source;
	}
}
