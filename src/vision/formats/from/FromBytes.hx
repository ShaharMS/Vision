package vision.formats.from;

import vision.exceptions.LibraryRequired;
import vision.ds.Image;
import vision.formats._internal.VisionImage;
#if format
import vision.formats._internal.images.FormatImageLoader;
#elseif js
import vision.formats._internal.images.JsImageLoader;
#end
import vision.formats._internal.Jpeg;
import vision.formats._internal.Webp;
import vision.formats._internal.images.webp.WebpAnimation;
import vision.ds.ImageAnimation;
import vision.ds.ByteArray;
import vision.native.ImageBackend;

/**
    A class for loading images from bytes.
**/
@:noCompletion class FromBytes {

    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}

    /** Reads a Vision image, including legacy headers. **/
    public function vision(bytes:ByteArray):Image return VisionImage.read(bytes);

    /** Creates an image from packed ARGB pixels. Infers the height if omitted. **/
    public inline function argb(bytes:ByteArray, width:Int, ?height:Int):Image {
        return cast ImageBackend.fromPixels(bytes, width, height);
    }

    /**
        Loads an image from `PNG` bytes

        @param bytes The image's bytes 
        @throws ImageLoadingFailed if the loaded image is not a PNG
        @throws ImageLoadingFailed if the PNG has incorrect header data
        @throws LibraryRequired On targets without a browser decoder when `format` is unavailable
        @return the loaded image
    **/
    public function png(bytes:ByteArray):Image {
        #if format
        return FormatImageLoader.png(bytes);
        #elseif js
        return JsImageLoader.loadBytesSync(bytes, "image/png");
        #else
        throw new LibraryRequired("format", [], "vision.formats.from.FromBytes.png", "function");    
        #end
    }

    /**
        Loads an image from `BMP` bytes

        @param bytes The image's bytes 
        @throws ImageLoadingFailed if the loaded image is not a BMP
        @throws ImageLoadingFailed if the BMP has incorrect header data, and reports it has more bytes than it should.
        @throws LibraryRequired On targets without a browser decoder when `format` is unavailable
        @return the loaded image
    **/
    public function bmp(bytes:ByteArray):Image {
        #if format
        return FormatImageLoader.bmp(bytes);
        #elseif js
        return JsImageLoader.loadBytesSync(bytes, "image/bmp");
        #else
        throw new LibraryRequired("format", [], "vision.formats.from.FromBytes.bmp", "function");    
        #end
        
    }

    /**
        Decodes an 8-bit sequential or progressive JPEG image from bytes.
        CMYK and Adobe YCCK are converted to RGB without applying ICC profiles.

        @param bytes The complete JPEG file
        @return An opaque image with the decoded pixels
        @throws ImageLoadingFailed If the file is invalid or uses unsupported JPEG coding
    **/
    public function jpeg(bytes:ByteArray):Image {
        return Jpeg.read(bytes);
    }

    /**
        Decodes a lossless or lossy still WebP image.

        @param bytes The complete WebP file
        @return The decoded image, including alpha
        @throws ImageLoadingFailed If the file is invalid, unsupported on this build, or animated
    **/
    public function webp(bytes:ByteArray):Image {
        return Webp.read(bytes);
    }
    /**
        Decodes animated WebP with lossless or lossy frames.

        @param bytes The complete animated WebP file
        @return The animation composited on a transparent canvas
        @throws ImageLoadingFailed If the container or any frame is invalid or unsupported
    **/
    public function webpAnimation(bytes:ByteArray):ImageAnimation {
        return WebpAnimation.read(bytes);
    }

}
