package vision.native.browser;

#if js
import vision.algorithms.TextDrawing;
import haxe.io.Bytes;
import js.Browser;
import js.Syntax;
import js.html.CanvasRenderingContext2D;
import js.html.FontFace;
import js.lib.Promise;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.specifics.TextOptions;
import vision.exceptions.TextDrawingError;
import vision.exceptions.FontLoadingError;

/**
	Subset of browser text measurements used to clip temporary rasterization.
**/
private typedef TextBounds = {
	final actualBoundingBoxLeft:Float;
	final actualBoundingBoxRight:Float;
	final actualBoundingBoxAscent:Float;
	final actualBoundingBoxDescent:Float;
}

/**
	Uses browser font loading and Canvas 2D rasterization for image text when no portable font is supplied.
**/
@:noCompletion
class BrowserText {
	/**
		Registers decoded browser font bytes under a family name and resolves once the browser installs the face.
	**/
	@:allow(vision.native)
	static function loadFont(family:String, bytes:Bytes, weight:Int, italic:Bool, ?features:String):Promise<String> {
		requireDocument();
		try {
			final font = new FontFace(family, bytes.getData(), {
				weight: Std.string(weight),
				style: italic ? "italic" : "normal",
				featureSettings: features == null ? "normal" : features
			});
			return font.load().then(loaded -> {
				Browser.document.fonts.add(loaded);
				return family;
			}).catchError(error -> Promise.reject(new FontLoadingError(family, Std.string(error))));
		} catch (error:Dynamic) {
			return Promise.reject(new FontLoadingError(family, Std.string(error)));
		}
	}

	/**
		Measures each line in the browser, rasterizes into a temporary Canvas 2D
		surface, and reads only the portion that can overlap the image. The resulting
		ink is composited over the destination using source-over alpha, with Image
		write methods enforcing the active selection.
	**/
	public static function draw(image:Image, x:Int, y:Int, text:String, options:TextOptions):Void {
		requireDocument();
		final canvas = Browser.document.createCanvasElement();
		final context = canvas.getContext2d();
		if (context == null) throw new TextDrawingError("Canvas 2D is unavailable.");
		final lines = TextDrawing.splitLines(text);
		final lineHeight = options.lineHeight == 0 ? options.size * 1.25 : options.lineHeight;
		configure(context, options);
		for (i in 0...lines.length) {
			final line = lines[i];
			if (line.length == 0) continue;
			final lineY = y + i * lineHeight;
			final bounds:TextBounds = cast context.measureText(line);
			final left = Math.floor(Math.max(0, x - bounds.actualBoundingBoxLeft - 1));
			final top = Math.floor(Math.max(0, lineY - bounds.actualBoundingBoxAscent - 1));
			final right = Math.ceil(Math.min(image.width, x + bounds.actualBoundingBoxRight + 1));
			final bottom = Math.ceil(Math.min(image.height, lineY + bounds.actualBoundingBoxDescent + 1));
			if (right <= left || bottom <= top) continue;
			canvas.width = right - left;
			canvas.height = bottom - top;
			configure(context, options);
			context.fillText(line, x - left, lineY - top);
			final pixels = context.getImageData(0, 0, canvas.width, canvas.height).data;
			var offset = 0;
			for (pixelY in top...bottom)
				for (pixelX in left...right) {
					final alpha = pixels[offset + 3] / 255;
					if (alpha > 0) {
						final background = image.getUnsafePixel(pixelX, pixelY);
						final remainder = background.alphaFloat * (1 - alpha);
						final opacity = alpha + remainder;
						image.setPixel(pixelX, pixelY, Color.fromRGBA(
							Math.round((pixels[offset] * alpha + background.red * remainder) / opacity),
							Math.round((pixels[offset + 1] * alpha + background.green * remainder) / opacity),
							Math.round((pixels[offset + 2] * alpha + background.blue * remainder) / opacity),
							Math.round(opacity * 255)));
					}
					offset += 4;
				}
		}
	}

	/**
		Applies font family, size, weight, direction, alignment and paint options to the temporary context.
	**/
	static function configure(context:CanvasRenderingContext2D, options:TextOptions):Void {
		final style = options.italic ? "italic" : "normal";
		context.font = '$style ${options.weight} ${options.size}px ${options.fontFamily}';
		context.textBaseline = "top";
		context.textAlign = options.rightToLeft ? "right" : "left";
		final direction = options.rightToLeft ? "rtl" : "ltr";
		Syntax.code("{0}.direction = {1}", context, direction);
		context.fillStyle = 'rgb(${options.color.red},${options.color.green},${options.color.blue})';
		context.globalAlpha = options.color.alphaFloat;
	}

	/**
		Raises TextDrawingError if no browser document is available for canvas rendering.
	**/
	static function requireDocument():Void {
		if (Syntax.code("typeof document === 'undefined'"))
			throw new TextDrawingError("Text drawing requires a browser document.");
	}
}
#end
