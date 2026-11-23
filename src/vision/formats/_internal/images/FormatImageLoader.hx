package vision.formats._internal.images;
#if format
import haxe.io.BytesInput;
import vision.ds.Image;
import vision.exceptions.ImageLoadingFailed;
import vision.ds.ByteArray;
import format.png.Reader as PngReader;
import format.png.Tools as PngTools;
import format.bmp.Reader as BmpReader;
import format.bmp.Tools as BmpTools;

/**
	Reads PNG and BMP with the optional format library and copies the decoded pixels into Vision storage.
**/
@:access(vision.ds.Image)
class FormatImageLoader {
    
    /**
        Reads PNG headers and pixel data, then converts the extracted channel order to packed ARGB. Invalid input raises ImageLoadingFailed unless quiet mode returns a fallback raster.
    **/
    public static function png(bytes:ByteArray):Image {
        try {
            var reader = new PngReader(new BytesInput(bytes));
            var data = reader.read();
            var header = PngTools.getHeader(data);
            var pixels = PngTools.extract32(data);
            PngTools.reverseBytes(pixels);
            var image = new Image(header.width, header.height);
            try {
                image.backend().replacePixels(pixels);
                return image;
            } catch (e) {
                #if !vision_quiet 
                throw new ImageLoadingFailed(PNG, e.message); 
                #else
                return image;
                #end
            }
        } catch (e:haxe.Exception) {
            #if !vision_quiet 
            throw new ImageLoadingFailed(PNG, e.message); 
            #end
        }
        #if vision_quiet
        return new Image(1, 1);
        #end
    }

    /**
        Reads the BMP header and ARGB raster through format. Invalid input raises ImageLoadingFailed unless quiet mode returns a fallback raster.
    **/
    public static function bmp(bytes:ByteArray):Image {
        try {
            var reader = new BmpReader(new haxe.io.BytesInput(bytes));
            var data = reader.read();
            var pixels = BmpTools.extractARGB(data);
            var header = data.header;
            var image = new Image(header.width, header.height);
            try {
                image.backend().replacePixels(pixels);
                return image;
            } catch (e) {
                #if !vision_quiet 
                throw new ImageLoadingFailed(BMP, e.message);
                #else
                return image;
                #end
            }
        } catch (e:haxe.Exception) {
            #if !vision_quiet
            throw new ImageLoadingFailed(BMP, e.message);
            #end
        }
        #if vision_quiet
        return new Image(1, 1);
        #end
    }
}

#end