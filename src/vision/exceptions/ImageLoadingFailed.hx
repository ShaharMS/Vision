package vision.exceptions;

import vision.ds.ImageFormat;

/**
	Reports an image decoding failure for a known or requested format.
**/
class ImageLoadingFailed extends VisionException {
    /**
        Records the requested format and the decoding failure.
    **/
    public function new(type:ImageFormat, reason:String) {
        super(reason, '${formatName(type)} Loading Failed');
    }

    /**
        Formats the image format for inclusion in a decoding error.
    **/
    static function formatName(type:ImageFormat):String {
        return switch type {
            case PNG: "PNG";
            case BMP: "BMP";
            case JPEG: "JPEG";
            case WEBP: "WebP";
            case VISION: "VISION";
        };
    }
}