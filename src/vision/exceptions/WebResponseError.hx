package vision.exceptions;

/**
	Reports a failure when loading data from a web address.
**/
class WebResponseError extends VisionException {
    /**
        Records the requested address and the reported failure.
    **/
    public function new(address:String, message:String) {
        super('Website $address returned an error message - $message', 'Web Response Error');
		error = message;
    }

    /**
        The website-returned error message.
    **/
    public var error:String;
}