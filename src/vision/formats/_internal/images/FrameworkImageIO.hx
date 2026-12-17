package vision.formats._internal.images;

import vision.ds.Image;
import vision.ds.ByteArray;
import vision.exceptions.InvalidHeapsPixelFormat;
#if js
import vision.native.browser.CanvasRenderer;
#end

/**
	Copies pixel data between Vision rasters and graphics framework objects. Each adapter is compiled only with its target integration.
**/
@:access(vision.ds.Image)
class FrameworkImageIO {
    #if flixel
	/**
		Copies the sprite’sprite RGB pixel data. Returns an empty raster of the sprite size when its pixel buffer is unavailable.
	**/
	public static function fromFlxSprite(sprite:flixel.FlxSprite):Image {
		var image = new Image(Std.int(sprite.width), Std.int(sprite.height));
		if (sprite.pixels == null) {
			lime.utils.Log.warn("FrameworkImageIO.fromFlxSprite() - The given sprite'sprite bitmapData is null. An empty image is returned. Is the given FlxSprite not added?");
			return image;
		}
		for (x in 0...Std.int(sprite.width)) {
			for (y in 0...Std.int(sprite.height)) {
				image.setPixel(x, y, sprite.pixels.getPixel(x, y));
			}
		}
		return image;
	}

	/**
		Creates a Flixel sprite and writes RGB pixels to its graphic.
	**/
	public static function toFlxSprite(image:Image):flixel.FlxSprite {
		var sprite = new flixel.FlxSprite(0, 0);
		sprite.makeGraphic(image.width, image.height, 0x00ffffff);
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				sprite.pixels.setPixel(x, y, image.getPixel(x, y));
			}
		}
		return sprite;
	}
	#end

	#if (openfl || flash)
	/**
		Copies ARGB pixels from Flash or OpenFL BitmapData into a new raster.
	**/
	public static function fromBitmapData(bitmapData:flash.display.BitmapData):Image {
		var image = new Image(bitmapData.width, bitmapData.height);
		for (x in 0...bitmapData.width) {
			for (y in 0...bitmapData.height) {
				image.setPixel(x, y, bitmapData.getPixel32(x, y));
			}
		}
		return image;
	}

	/**
		Creates transparent-capable BitmapData and writes the source ARGB pixels.
	**/
	public static function toBitmapData(image:Image):flash.display.BitmapData {
		var bitmapData = new flash.display.BitmapData(image.width, image.height, true, 0x00000000);
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				bitmapData.setPixel32(x, y, image.getPixel(x, y));
			}
		}
		return bitmapData;
	}

	/**
		Rasterizes a Flash display sprite into a temporary bitmap and imports its pixels.
	**/
	public static function fromSprite(sprite:flash.display.Sprite):Image {
		var bitmapData = new flash.display.BitmapData(Std.int(sprite.width), Std.int(sprite.height));
		bitmapData.draw(sprite);
		return fromBitmapData(bitmapData);
	}

	/**
		Creates a Flash sprite with the exported bitmap as its child.
	**/
	public static function toSprite(image:Image):flash.display.Sprite {
		final bitmapData = toBitmapData(image);
		var sprite = new flash.display.Sprite();
		sprite.addChild(new flash.display.Bitmap(bitmapData));
		return sprite;
	}

	/**
		Rasterizes a Flash shape into a temporary bitmap and imports its pixels.
	**/
	public static function fromShape(shape:flash.display.Shape):Image {
		var bitmapData = new flash.display.BitmapData(Std.int(shape.width), Std.int(shape.height));
		bitmapData.draw(shape);
		return fromBitmapData(bitmapData);
	}
	/**
		Creates a Flash shape filled by the image’sprite exported bitmap.
	**/
	public static function toShape(image:Image):flash.display.Shape {
		final shape = new flash.display.Shape();
		shape.graphics.beginBitmapFill(toBitmapData(image));
		shape.graphics.drawRect(0, 0, image.width, image.height);
		shape.graphics.endFill();
		return shape;
	}
	#end

	#if lime
	/**
		Copies pixels from a Lime image into a new raster.
	**/
	public static function fromLimeImage(limeImage:lime.graphics.Image):Image {
		var image = new Image(limeImage.width, limeImage.height);
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				image.setPixel(x, y, limeImage.getPixel(x, y));
			}
		}
		return image;
	}

	/**
		Creates a Lime image and copies the current pixel values.
	**/
	public static function toLimeImage(image:Image):lime.graphics.Image {
		var limeImage = new lime.graphics.Image(image.width, image.height);
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				limeImage.setPixel(x, y, image.getPixel(x, y));
			}
		}
		return limeImage;
	}
	#end

	#if kha
	/**
		Copies pixel values read through Kha’sprite image coordinate accessor.
	**/
	public static function fromKhaImage(khaImage:kha.Image):Image {
		var image = new Image(khaImage.width, khaImage.height);
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				image.setPixel(x, y, khaImage.at(x, y));
			}
		}
		return image;
	}
	#end

	#if heaps
	/**
		Copies Heaps pixels from an ARGB raster. Raises InvalidHeapsPixelFormat for other layouts unless quiet mode is enabled.
	**/
	public static function fromHeapsPixels(pixels:hxd.Pixels):Image {
		var image = new Image(pixels.width, pixels.height);
		switch pixels.format {
			case ARGB:
			default:
				#if !vision_quiet
					throw new InvalidHeapsPixelFormat(pixels.format);
				#end
		}
		for (x in 0...pixels.width) {
			for (y in 0...pixels.height) {
				image.setPixel(x, y, pixels.getPixel(x, y));
			}
		}
		return image;
	}

	/**
		Allocates a Heaps ARGB pixel buffer and copies the full Vision image into it.
	**/
	public static function toHeapsPixels(image:Image):hxd.Pixels {
		var pixels = hxd.Pixels.alloc(image.width, image.height, ARGB);
		for (x in 0...image.width) {
			for (y in 0...pixels.height) {
				pixels.setPixel(x, y, image.getPixel(x, y));
			}
		}
		return pixels;
	}
	#end
	#if js
	/**
		Reads a Canvas 2D raster into a new image. Zero-sized canvases return an empty raster.
	**/
	public static function fromDomCanvas(canvas:js.html.CanvasElement):Image {
		final image = new Image(canvas.width, canvas.height);
		if (canvas.width == 0 || canvas.height == 0)
			return image;

		copyCanvasPixels(image, canvas.getContext2d().getImageData(0, 0, canvas.width, canvas.height));
		return image;
	}

	/**
		Converts Canvas 2D ImageData from RGBA channel order and writes in-bounds pixels into the destination image. The caller supplies compatible dimensions.
	**/
	public static function copyCanvasPixels(image:Image, data:js.html.ImageData):Void {
		final pixels = data.data;
		for (y in 0...data.height)
			for (x in 0...data.width) {
				final index = (y * data.width + x) * 4;
				image.setUnsafePixel(x, y, vision.ds.Color.fromRGBA(pixels[index], pixels[index + 1], pixels[index + 2], pixels[index + 3]));
			}
	}

	/**
		Creates a Canvas 2D surface and draws the source image into it.
	**/
	public static function toDomCanvas(image:Image):js.html.CanvasElement {
		final canvas = js.Browser.document.createCanvasElement();
		canvas.width = image.width;
		canvas.height = image.height;
		final renderer = new CanvasRenderer(canvas, false);
		renderer.draw(image);
		renderer.dispose();
		return canvas;
	}

	#end

	#if (js && !nodejs)
	public static function fromJsCanvas(canvas:vision.ds.JsCanvas):Image return fromDomCanvas(canvas);
	public static function toJsCanvas(image:Image):vision.ds.JsCanvas return toDomCanvas(image);

	// A browser may still be decoding our data URL during a synchronous round trip.
	static final pendingImages = new js.lib.WeakMap<{url:String, canvas:js.html.CanvasElement}>();

	/**
		Draws a loaded HTML image into a temporary canvas and imports the rendered raster.
	**/
	public static function fromJsImage(image:vision.ds.JsImage):Image {
		final pending = pendingImages.get(image);
		if (pending != null && pending.url == image.src && pending.canvas.width == image.width && pending.canvas.height == image.height)
			return fromDomCanvas(pending.canvas);
		if (image.width == 0 || image.height == 0) return new Image(image.width, image.height);
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = image.width;
		canvas.height = image.height;
		canvas.getContext2d().drawImage(image, 0, 0);
		return fromDomCanvas(canvas);
	}

	/**
		Creates an HTML image element with a data URL rendered from the source pixels.
	**/
	public static function toJsImage(image:Image):vision.ds.JsImage {
		var canvas = toDomCanvas(image);
		var htmlImage = js.Browser.document.createImageElement();
		htmlImage.width = canvas.width;
		htmlImage.height = canvas.height;
		final url = canvas.toDataURL();
		pendingImages.set(htmlImage, {url: url, canvas: canvas});
		function release(_:js.html.Event) {
			pendingImages.delete(htmlImage);
			htmlImage.removeEventListener("load", release);
			htmlImage.removeEventListener("error", release);
		}
		htmlImage.addEventListener("load", release);
		htmlImage.addEventListener("error", release);
		htmlImage.src = url;
		return htmlImage;
	}
	#else
	public static function fromJsCanvas(canvas:vision.ds.JsCanvas):Image return canvas.copy();
	public static function toJsCanvas(image:Image):vision.ds.JsCanvas return new vision.native.ImageHandles.JsCanvasHandle(image);
	public static function fromJsImage(element:vision.ds.JsImage):Image return element.copy();
	public static function toJsImage(image:Image):vision.ds.JsImage return new vision.native.ImageHandles.JsImageHandle(image);
	#end

	#if (haxeui_core && (haxeui_flixel || haxeui_openfl || haxeui_heaps || haxeui_html5))
	/**
		Imports the HaxeUI component’sprite resource using its compiled backend adapter.
	**/
	public static function fromHaxeUIImage(image:haxe.ui.components.Image):Image {
		#if haxeui_flixel
			return fromFlxSprite(image.resource);
		#elseif haxeui_openfl
			return fromBitmapData(image.resource);
		#elseif haxeui_heaps
			return fromHeapsPixels(image.resource);
		#else
			return fromJsImage(image.resource);
		#end
	}

	/**
		Creates a sized HaxeUI component and populates it with an exported backend resource.
	**/
	public static function toHaxeUIImage(image:Image):haxe.ui.components.Image {
		var component = new haxe.ui.components.Image();
		component.width = image.width;
		component.height = image.height;
		#if haxeui_flixel
			component.resource = toFlxSprite(image);
		#elseif haxeui_openfl
			component.resource = toBitmapData(image);
		#elseif haxeui_heaps
			component.resource = toHeapsPixels(image);
		#else
			component.resource = toJsImage(image);
		#end
		return component;
	}

	/**
		Imports the underlying HaxeUI resource using its compiled backend adapter.
	**/
	public static function fromHaxeUIImageData(image:haxe.ui.backend.ImageData):Image {
		#if haxeui_flixel
			return fromFlxSprite(image);
		#elseif haxeui_openfl
			return fromBitmapData(image);
		#elseif haxeui_heaps
			return fromHeapsPixels(image);
		#else
			return fromJsImage(image);
		#end
	}

	/**
		Exports the raster as the image data type required by the active HaxeUI backend.
	**/
	public static function toHaxeUIImageData(image:Image):haxe.ui.backend.ImageData {
		#if haxeui_flixel
			return toFlxSprite(image);
		#elseif haxeui_openfl
			return fromBitmapData(image);
		#elseif haxeui_heaps
			return toHeapsPixels(image);
		#else
			return toJsImage(image);
		#end
	}
	#end
}
