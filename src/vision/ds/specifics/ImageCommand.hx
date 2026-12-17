package vision.ds.specifics;

import vision.ds.Line2D;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.ds.Color;
import vision.ds.ImageResizeAlgorithm;
import vision.ds.Matrix2D;
import vision.ds.Rectangle;
import vision.native.ImageBackend.ImageOperation;

/**
	Records a deferred image operation and its arguments in batch order. SelectView changes the selection for later commands, while crop and resize change the batch canvas.
**/
@:noCompletion
enum ImageCommand {
	SelectView(view:Null<ImageView>);
	Clear(color:Color);
	SetPixel(x:Int, y:Int, color:Color);
	DrawLine(line:Line2D, color:Color);
	DrawRectangle(bounds:Rectangle, color:Color);
	Ellipse(x:Int, y:Int, radiusX:Int, radiusY:Int, color:Color, fill:Bool);
	Crop(bounds:Rectangle);
	Blit(source:Image, x:Int, y:Int);
	FillRectangle(bounds:Rectangle, color:Color);
	Resize(width:Int, height:Int, algorithm:ImageResizeAlgorithm);
	Convolve(kernel:Matrix2D);
	ConvolveAxis(weights:Array<Float>, vertical:Bool);
	Filter(filter:vision.algorithms.PixelFilters.PixelFilter);
	Transform(operation:ImageOperation, value:Int);
}
