package vision.ds;

import vision.exceptions.UnknownPixelFormat;

/** Describes the channel order of packed RGB or RGBA bytes. RGB and BGR inputs advance three bytes per pixel. Formats with alpha advance four. **/
enum abstract PixelFormat(Int) from Int to Int {
    /** 0xAARRGGBB **/ var ARGB;
    /** 0xRRGGBBAA **/ var RGBA;
    /** 0xAABBGGRR **/ var ABGR;
    /** 0xBBGGRRAA **/ var BGRA;
    /** 0x00RRGGBB **/ var RGB;
    /** 0x00BBGGRR **/ var BGR;



    /**
        Takes bytes of pixel format `from`, and turns them into bytes of pixel format `to`.
        @param bytes the bytes to manipulate
        @param from the current pixel format
        @param to the desired pixel format

        @returns the same, manipulated, pixel format
        @throws UnknownPixelFormat if either `to` or `from` are invalid.
    **/
    public static function convertPixelFormat(bytes:ByteArray, from:PixelFormat, ?to:PixelFormat = ARGB):ByteArray {

        if (from == to) return bytes;

        var byteOffset = 0;
        while (byteOffset < bytes.length) {
            var red   = if (from == RGBA || from == RGB) bytes[byteOffset] else if (from == ARGB) bytes[byteOffset + 1] else if (from == BGR || from == BGRA) bytes[byteOffset + 2] else if (from == ABGR) bytes[byteOffset + 3] else throw new UnknownPixelFormat();
            var green = if (from == BGR || from == BGRA || from == RGB || from == RGBA) bytes[byteOffset + 1] else if (from == ABGR || from == ARGB) bytes[byteOffset + 2] else throw new UnknownPixelFormat();
            var blue  = if (from == BGR || from == BGRA) bytes[byteOffset] else if (from == ABGR) bytes[byteOffset + 1] else if (from == RGB || from == RGBA) bytes[byteOffset + 2] else if (from == ARGB) bytes[byteOffset + 3] else throw new UnknownPixelFormat();
            var alpha = if (from == ARGB || from == ABGR) bytes[byteOffset] else if (from == RGBA || from == BGRA) bytes[byteOffset + 3] else -1;
            
            var redIndex   = if (to == RGBA || to == RGB) byteOffset else if (to == ARGB) byteOffset + 1 else if (to == BGR || to == BGRA) byteOffset + 2 else if (to == ABGR) byteOffset + 3 else throw new UnknownPixelFormat();
            var greenIndex = if (to == BGR || to == BGRA || to == RGB || to == RGBA) byteOffset + 1 else if (to == ABGR || to == ARGB) byteOffset + 2 else throw new UnknownPixelFormat();
            var blueIndex  = if (to == BGR || to == BGRA) byteOffset else if (to == ABGR) byteOffset + 1 else if (to == RGB || to == RGBA) byteOffset + 2 else if (to == ARGB) byteOffset + 3 else throw new UnknownPixelFormat();
            var alphaIndex = if (to == ARGB || to == ABGR) byteOffset else if (to == RGBA || to == BGRA) byteOffset + 3 else -1;

            bytes[redIndex] = red;
            bytes[greenIndex] = green;
            bytes[blueIndex] = blue;
            if (alphaIndex != -1) bytes[alphaIndex] = alpha;

            if ((from : Int) > 3) byteOffset += 3;
            else byteOffset += 4;
        }

        return bytes;
    }
}