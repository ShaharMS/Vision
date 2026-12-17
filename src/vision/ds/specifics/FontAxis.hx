package vision.ds.specifics;

/** A variable font’s axis in the font’s design units. **/
typedef FontAxis = {
	/** Four-character OpenType axis tag, such as `wght` or `wdth`. **/
	final tag:String;
	/** Lowest design coordinate accepted by the font. **/
	final minimum:Float;
	/** Coordinate used when the caller has not selected this axis. **/
	final defaultValue:Float;
	/** Highest design coordinate accepted by the font. **/
	final maximum:Float;
	/** Whether the font recommends hiding this axis in a general-purpose editor. **/
	final hidden:Bool;
}
