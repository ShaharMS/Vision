package vision.formats.to;

import vision.ds.ByteArray;
import vision.ds.Image;
import vision.formats._internal.VisionImage;
#if format
import vision.formats._internal.images.FormatImageExporter;
#elseif js
import vision.formats._internal.images.JsImageExporter;
#end
import vision.ds.PixelFormat;
import vision.exceptions.LibraryRequired;
import vision.formats._internal.Jpeg;
import vision.formats._internal.Webp;
import vision.formats._internal.images.webp.WebpAnimation;
import vision.ds.ImageAnimation;

/**
    A class for saving images to bytes
**/
@:access(vision.ds.Image)
@:noCompletion class ToBytes {
    
    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}

    /** Writes Vision dimensions and pixels. The active selection is excluded. **/
    public function vision(image:Image):ByteArray return VisionImage.write(image);

    /** Exports a copy of the raw pixels in the requested color format. **/
    public inline function pixels(image:Image, colorFormat:PixelFormat = ARGB):ByteArray {
        return PixelFormat.convertPixelFormat(image.backend().exportPixels(), ARGB, colorFormat);
    }

    /**
        Exports an image to `PNG` bytes

        @param image The image to export
        @return The bytes of the exported image
        @throws ImageSavingFailed If something goes wrong (for example, the image is invalid or device is out of memory)
        @throws LibraryRequired if used without installing & including `format` on non-`js` targets
    **/
    public function png(image:Image):ByteArray {
        #if format
        return FormatImageExporter.png(image);
        #elseif js
        return JsImageExporter.saveToBytesSync(image, "image/png");
        #else
        throw new LibraryRequired("format", [], "vision.formats.to.ToBytes.png", "function");
        #end
    }

    /**
        Exports an image to `BMP` bytes
        
        @param image The image to export
        @return The bytes of the exported image
        @throws ImageSavingFailed If something goes wrong (for example, the image is invalid or device is out of memory)
        @throws LibraryRequired if used without installing & including `format` on non-`js` targets
    **/
    public function bmp(image:Image):ByteArray {
        #if format
        return FormatImageExporter.bmp(image);
        #elseif js
        return JsImageExporter.saveToBytesSync(image, "image/bmp");
        #else
        throw new LibraryRequired("format", [], "vision.formats.to.ToBytes.bmp", "function");
        #end
    }

    /**
        Encodes an image as an 8-bit sequential JPEG. The alpha channel is discarded.

        @param image The image to encode
        @param quality JPEG quality from 1 to 100
        @return The complete JPEG file
        @throws ImageSavingFailed If the image or quality is invalid
    **/
    public function jpeg(image:Image, quality:Int = 90):ByteArray {
        return Jpeg.write(image, quality);
    }

    /**
        Encodes four-component Adobe CMYK JPEG from packed ink samples.

        @param inks Interleaved C, M, Y, K bytes in row order, with zero meaning no ink
        @param width The image width in pixels
        @param height The image height in pixels
        @param quality JPEG quality from 1 to 100
        @return The complete sequential JPEG file
        @throws ImageSavingFailed If the sample count, dimensions, or quality are invalid
    **/
    public function jpegCmyk(inks:ByteArray, width:Int, height:Int, quality:Int = 90):ByteArray {
        return Jpeg.writeCmyk(inks, width, height, quality);
    }

    /**
        Encodes a still lossless WebP image.

        @param image The image to encode, including alpha
        @return The complete WebP file
        @throws ImageSavingFailed If the image cannot be encoded
    **/
    public function webp(image:Image):ByteArray {
        return Webp.write(image);
    }
    /**
        Encodes full-canvas animation frames as lossless WebP.

        @param animation The frames, durations, and loop count
        @return The complete WebP file
        @throws ImageSavingFailed If the frames or timing are invalid
    **/
    public function webpAnimation(animation:ImageAnimation):ByteArray {
        return WebpAnimation.write(animation);
    }

}
