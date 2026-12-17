package vision.formats.to;

import vision.ds.Image;
import vision.formats._internal.images.FrameworkImageIO;

/**
    A class for saving images to different frameworks
**/
@:noCompletion class ToFramework {
    /** Canvas and image conversions backed by pixel snapshots outside the browser. **/
    public var js = {
        canvas: (image:Image) -> FrameworkImageIO.toJsCanvas(image),
        image: (image:Image) -> FrameworkImageIO.toJsImage(image)
    }
    #if flixel
    /** Flixel sprite conversion. **/
    public var flixel = {
        flxsprite: (image:Image) -> FrameworkImageIO.toFlxSprite(image)
    }
    #end
    #if flash
    /** Flash bitmap, sprite, and shape conversions. **/
    public var flash = {
        bitmapdata: (image:Image) -> FrameworkImageIO.toBitmapData(image),
        sprite: (image:Image) -> FrameworkImageIO.toSprite(image),
        shape: (image:Image) -> FrameworkImageIO.toShape(image)
    }
    #end
    #if openfl
    /** OpenFL bitmap, sprite, and shape conversions. **/
    public var openfl = {
        bitmapdata: (image:Image) -> FrameworkImageIO.toBitmapData(image),
        sprite: (image:Image) -> FrameworkImageIO.toSprite(image),
        shape: (image:Image) -> FrameworkImageIO.toShape(image)
    }
    #end
    #if lime
    /** Lime image conversion. **/
    public var lime = {
        image: (image:Image) -> FrameworkImageIO.toLimeImage(image)
    }
    #end
    #if heaps
    /** Heaps pixel buffer conversion. **/
    public var heaps = {
        pixels: (image:Image) -> FrameworkImageIO.toHeapsPixels(image)
    }
    #end
    #if kha
    /** Kha image conversion. **/
    public var kha = {
        image: (image:Image) -> FrameworkImageIO.toKhaImage(image)
    }
    #end
    #if (haxeui_core && (haxeui_flixel || haxeui_openfl || haxeui_heaps || haxeui_html5))
    /** HaxeUI component and backing resource conversions. **/
    public var haxeui = {
        image: (image:Image) -> FrameworkImageIO.toHaxeUIImage(image),
        imagedata: (image:Image) -> FrameworkImageIO.toHaxeUIImageData(image)
    }
    #end

    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}
}