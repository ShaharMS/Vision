package vision.formats.from;

import vision.formats._internal.images.FrameworkImageIO;

/**
    A class for loading images from different frameworks
**/
@:noCompletion class FromFramework {

    #if js
    /** Browser canvas and HTML image element conversions. **/
    public var js = {
        canvas: (canvas:js.html.CanvasElement) -> FrameworkImageIO.fromJsCanvas(canvas),
        image: (image:js.html.ImageElement) -> FrameworkImageIO.fromJsImage(image)
    }
    #end
    #if flixel
    /** Flixel sprite conversion. **/
    public var flixel = {
        flxsprite: (sprite:flixel.FlxSprite) -> FrameworkImageIO.fromFlxSprite(sprite)
    }
    #end
    #if flash
    /** Flash bitmap, sprite, and shape conversions. **/
    public var flash = {
        bitmapdata: (bitmapData:flash.display.BitmapData) -> FrameworkImageIO.fromBitmapData(bitmapData),
        sprite: (sprite:flash.display.Sprite) -> FrameworkImageIO.fromSprite(sprite),
        shape: (shape:flash.display.Shape) -> FrameworkImageIO.fromShape(shape)
    }
    #end
    #if openfl
    /** OpenFL bitmap, sprite, and shape conversions. **/
    public var openfl = {
        bitmapdata: (bitmapData:openfl.display.BitmapData) -> FrameworkImageIO.fromBitmapData(bitmapData),
        sprite: (sprite:openfl.display.Sprite) -> FrameworkImageIO.fromSprite(sprite),
        shape: (shape:openfl.display.Shape) -> FrameworkImageIO.fromShape(shape)
    }
    #end
    #if lime
    /** Lime image conversion. **/
    public var lime = {
        image: (image:lime.graphics.Image) -> FrameworkImageIO.fromLimeImage(image)
    }
    #end
    #if heaps
    /** Heaps pixel buffer conversion. **/
    public var heaps = {
        pixels: (pixels:hxd.Pixels) -> FrameworkImageIO.fromHeapsPixels(pixels)
    }
    #end
    #if kha
    /** Kha image conversion. **/
    public var kha = {
        image: (image:kha.Image) -> FrameworkImageIO.fromKhaImage(image)
    }
    #end
    #if (haxeui_core && (haxeui_flixel || haxeui_openfl || haxeui_heaps || haxeui_html5))
    /** HaxeUI component and backing resource conversions. **/
    public var haxeui = {
        image: (image:haxe.ui.components.Image) -> FrameworkImageIO.fromHaxeUIImage(image),
        imagedata: (imageData:haxe.ui.backend.ImageData) -> FrameworkImageIO.fromHaxeUIImageData(imageData)
    }
    #end

    /** Creates the conversion entry point exposed by ImageIO. **/
    public function new() {}
}
