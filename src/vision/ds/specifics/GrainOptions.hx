package vision.ds.specifics;

/** Repeatable monochrome grain for Vision.grain and image batches. **/
@:structInit
class GrainOptions {
	/** Peak midtone change as a fraction of the channel range, from 0 to 1. Default 0.08. **/
	public var amount:Float = 0.08;
	/** Noise sample spacing in image pixels. Minimum 1, default 1. **/
	public var size:Float = 1;
	/** Seed for the spatial pattern. Use a frame number to vary it over time. Default 0. **/
	public var seed:Int = 0;
}
