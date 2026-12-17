package vision.ds.specifics;

/** Scanline pattern for Vision.crt and the corresponding batch command. **/
@:structInit
class CrtOptions {
	/** Line orientation. Defaults to Horizontal. **/
	public var direction:CrtDirection = Horizontal;
	/** Distance between dark lines in image pixels. Minimum 2, default 3. **/
	public var spacing:Float = 3;
	/** Maximum fractional reduction in RGB, from 0 to 1. Defaults to 0.3. **/
	public var strength:Float = 0.3;
}
