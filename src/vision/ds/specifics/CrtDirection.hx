package vision.ds.specifics;

/** Orientation of the dark lines in a CRT pattern. **/
enum CrtDirection {
	/** Lines run along rows. **/
	Horizontal;
	/** Lines run along columns. **/
	Vertical;
	/** Crossed lines with the same peak darkness as a single line. **/
	Both;
}
