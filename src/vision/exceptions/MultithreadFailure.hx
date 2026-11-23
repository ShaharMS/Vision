package vision.exceptions;

/**
	Reports that a worker failed during a multithreaded operation.
**/
class MultithreadFailure extends VisionException {
	/**
		Records the worker number and the reported failure reason.
	**/
	public function new(count:Int, reason:Dynamic) {
		super('Thread number #$count failed: $reason', 'Multithreading Failure');
	}
}
