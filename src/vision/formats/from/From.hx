package vision.formats.from;

import vision.ds.Color;
import vision.ds.Image;
import vision.native.ImageBackend;

/**
    A container class for image loader types
**/
@:noCompletion class From {
    
    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}

    /** Creates an image from rows of colors, with the first row determining its width. **/
    public inline function colorRows(rows:Array<Array<Color>>):Image {
        return cast ImageBackend.fromColors(rows);
    }

    /**
        Load an image from bytes
    **/
    public var bytes:FromBytes = new FromBytes();

    /**
        Convert an image from a specific framework's image type to `vision.ds.Image`
    **/
    public var framework:FromFramework = new FromFramework();

}