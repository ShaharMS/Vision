package vision.exceptions;

/**
	Reports a named feature that lacks an implementation.
**/
class Unimplemented extends VisionException {
	/**
		Records the name of the requested feature.
	**/
	public function new(name:String) {
		super('$name is not yet implemented', "Unimplemented Method");
	}
}
