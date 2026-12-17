package vision.ds;

/**
    The image format to encode in.
**/
enum abstract ImageFormat(Int) {

    /**
        PNG encoding
    **/
    var PNG;

    /**
        BMP encoding
    **/
    var BMP;

    /**
        JPEG encoding
    **/
    var JPEG;

    /**
        Vision image record with a header followed by packed ARGB pixels.
    **/
    var VISION;

    /** WebP image encoding. **/
    var WEBP;

    /** Matches a format name case-insensitively. An unrecognized name selects VISION. **/
    @:from public static function fromString(type:String):ImageFormat {
        return switch type.toLowerCase() {
            case "png": PNG;
            case "bmp": BMP;
            case "jpeg" | "jpg": JPEG;
            case "webp": WEBP;
            default: VISION;
        }
    }
}