package vision.exceptions;

/**
	Reports an unsupported pixel format when importing a Heaps image.
**/
class InvalidHeapsPixelFormat extends VisionException {
	/**
		Records the pixel format supplied by Heaps.
	**/
	public function new(actualFormat:Dynamic) {
		super('FrameworkImageIO.fromHeapsPixels expects pixels in ARGB format, but received ${Std.string(actualFormat)}. Convert the source pixels to ARGB before calling this method.', 'Invalid Heaps Pixel Format');
	}
}