package vision.formats.to;

import vision.ds.Color;
import vision.ds.Image;

/**
    A container class for image saver types
**/
@:access(vision.ds.Image)
@:noCompletion class To {
    
    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}

    /** Copies the image pixels to a flat array in row order. **/
    public inline function colors(image:Image):Array<Color> {
        return image.backend().colors();
    }

    /** Copies the image pixels into rows of colors. **/
    public function colorRows(image:Image):Array<Array<Color>> {
        return [for (y in 0...image.height) [for (x in 0...image.width) image.getUnsafePixel(x, y)]];
    }

    /**
        Save an image to bytes
    **/
    public var bytes:ToBytes = new ToBytes();

    /**
        Convert an image to a specific framework's image type
    **/
    public var framework:ToFramework = new ToFramework();
}