package vision.ds.specifics;

import vision.ds.ByteArray;
import vision.ds.ImageView;
import vision.ds.Point2D;

/**
	Internal selection geometry. Primitive bounds live on ImageView. Composite variants reference other views so their membership follows later edits.
**/
@:noCompletion
enum ViewShape {
	RectangleRegion;
	EllipseRegion;
	RhombusRegion;
	Contours(rings:Array<Array<Point2D>>);
	Mask(bits:ByteArray);
	Predicate(test:(Int, Int)->Bool);
	Union(left:ImageView, right:ImageView);
	Intersection(left:ImageView, right:ImageView);
	Difference(left:ImageView, right:ImageView);
	Complement(source:ImageView);
	Translated(source:ImageView, dx:Int, dy:Int);
	Scaled(source:ImageView, scaleX:Float, scaleY:Float);
}
