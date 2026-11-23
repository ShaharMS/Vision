package vision.exceptions;

import vision.ds.ImageFormat;

/**
	Reports an image encoding failure for the requested output format.
**/
class ImageSavingFailed extends VisionException {
    /**
        Records the output format and the encoding failure.
    **/
    public function new(type:ImageFormat, reason:String) {
        super(reason, '${formatName(type)} Saving Failed');
    }

    /**
        Formats the image format for inclusion in an encoding error.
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