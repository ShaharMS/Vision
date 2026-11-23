package vision.tools;

#if sys
import sys.io.File;
#end
import haxe.Http;
import vision.formats.ImageIO;
#if format
import vision.formats._internal.images.FormatImageLoader;
#end
import haxe.io.Path;
import haxe.crypto.Base64;
import haxe.io.BytesOutput;
import vision.ds.ByteArray;
import vision.exceptions.ImageLoadingFailed;
import vision.exceptions.ImageSavingFailed;
import vision.exceptions.LibraryRequired;
import vision.ds.ImageFormat;
import vision.ds.Array2D;
import vision.exceptions.Unimplemented;
import vision.exceptions.WebResponseError;
import vision.ds.ImageResizeAlgorithm;
#if js
import js.Browser;
import js.html.CanvasElement;
import vision.formats._internal.images.JsImageLoader;
import vision.formats._internal.images.JsImageExporter;
import js.Syntax;
import js.lib.Uint8Array;
#end
import haxe.ds.Vector;
import vision.ds.IntPoint2D;
import vision.ds.Point2D;
import vision.ds.Pixel;
import vision.ds.PixelIterator;
import vision.ds.Color;
import vision.ds.Image;

using vision.tools.MathTools;
using StringTools;

/**
	A class used to provide extra utilities to the `Image` class.

	Those properties are not included because they are not needed for the basic functionality of that object.

	to use those utilities, use this class at the top of you file:

		using vision.tools.ImageTools;
**/
@:access(vision.ds.Image)
class ImageTools {
	//--------------------------------------------------------------------------
	// Image convenience methods
	//--------------------------------------------------------------------------

	/**
		Gets the image as a string.

		@param image The image to format.
		@param special Uses color strings by default. Pass false to display the packed image bytes.
	**/
	public static function toString(image:Image, special:Bool = true):String {
		if (!special) {
			return Std.string(image.backend().readPixels());
		}
		var s = "\n";
		var prevY = 0;
		forEachPixel(image, (x, y, color) -> {
			if (prevY != y) {
				prevY = y;
				s += "\n";
			}
			s += color.toString();
		});
		return s;
	}

	/**
	    Iterates over each pixel from top to bottom within each column, starting at the leftmost column.
	    @param callback A function to dispatch on each pixel: Arguments contain the X & Y of the pixel, and its color.
	**/
	public static inline function forEachPixel(image:Image, callback:(x:Int, y:Int, color:Color) -> Void) {
		for (x in 0...image.width) {
			for (y in 0...image.height) {
				callback(x, y, image.getUnsafePixel(x, y));
			}
		}
	}

	/**
		Visits the pixels inside the active view in the same order as `forEachPixel`.
		Visits the entire image when no view is set.
	**/
	public static inline function forEachPixelInView(image:Image, callback:(x:Int, y:Int, color:Color) -> Void) {
		final region = image.backend().viewRegion();
		final bounds = region.bounds;
		for (x in bounds.x...bounds.x + bounds.width)
			for (y in bounds.y...bounds.y + bounds.height)
				if (region.contains(x, y)) callback(x, y, image.getUnsafePixel(x, y));
	}

	/**
	    Returns an iterator over this image's pixels.
	**/
	public static inline function iterator(image:Image):Iterator<Pixel> {
		return new PixelIterator(image);
	}

	/**
	    Returns a `Point2D` representing the center of the image
	**/
	public static inline function center(image:Image):Point2D {
		return new Point2D(image.width / 2, image.height / 2);
	}

	/**
		Converts a `Point2D` from pixel coordinates (for example, `(121, 435)`) to relative coordinates, for this image (for example, `(0.5, 0.5)`).
		@param point A `Point2D` in pixel coordinates
		@return A `Point2D` in relative coordinates, such that: `R = (Px / W, Py / H)`
	**/
	overload extern public static inline function pixelToRelative(image:Image, point:Point2D):Point2D {
		return new Point2D(point.x / image.width, point.y / image.height);
	}

	/**
		Converts pixel coordinates to relative coordinates in this image.
		@param x The horizontal coordinate in pixels.
		@param y The vertical coordinate in pixels.
		@return A `Point2D` in relative coordinates.
	**/
	overload extern public static inline function pixelToRelative(image:Image, x:Float, y:Float):Point2D {
		return new Point2D(x / image.width, y / image.height);
	}

	/**
		Converts a `Point2D` from relative coordinates (for example, `(0.5, 0.5)`) to pixel coordinates, for this image (for example, `(121, 435)`).
		@param point A `Point2D` in relative coordinates
		@return A `Point2D` in pixel coordinates, such that: `P = (Rx * W, Ry * H)`
	**/
	overload extern public static inline function relativeToPixel(image:Image, point:Point2D):Point2D {
		return new Point2D(point.x * image.width, point.y * image.height);
	}

	/**
		Converts relative coordinates to pixel coordinates in this image.
		@param x The relative horizontal coordinate.
		@param y The relative vertical coordinate.
		@return A `Point2D` in pixel coordinates.
	**/
	overload extern public static inline function relativeToPixel(image:Image, x:Float, y:Float):Point2D {
		return new Point2D(x * image.width, y * image.height);
	}

	/**
		The default algorithm to use when resizing an image by "brute force" (setting its `width`/`height` when `vision_allow_resize` is defined)
	**/
	public static var defaultResizeAlgorithm:ImageResizeAlgorithm = BilinearInterpolation;

	/**
		Gets an image from a file. 

		the given path can be an absolute path or a relative path. a URL is valid too.  

		**Note: On Non-`js` targets, this function requires the `format` library, and only supports PNG.**

		To install:  
		  
		`haxelib install format`

		@param image optional, if you don't want to create a new image instance (usage: `image.loadFromFile("path/to/image.png")`)
		@param path the path to the image file. On `js`, it can only be a relative path/a URL

		@returns the image object.
		@throws LibraryRequired Thrown when used on `sys` targets without installing & including `format`
		@throws ImageLoadingFailed Thrown when trying to load a corrupted file.
		@throws WebResponseError Thrown when a file loading attempt from a URL fails.
		@throws Unimplemented Thrown when used with unsupported file types.
	**/
	overload extern public static inline function loadFromFile(?image:Image, path:String, ?onComplete:Image->Void) {
		#if (sys && !js)
		final format = ImageFormat.fromString(Path.extension(path.split("?")[0]));
		if (format == JPEG || format == WEBP) {
			final result = path.contains("://") ? loadFromURL(image, path) : loadFromBytes(image, sys.io.File.getBytes(path), format);
			if (onComplete != null) onComplete(result);
			return;
		}
		#end
		#if (!js)
			#if format
			var func:ByteArray -> Image;
			if (path.contains("://")) {
					#if interp
					try {
						var result = loadFromURL(image, path);
						if (onComplete != null)
							onComplete(result);
					} catch (e:Dynamic) {
						#if !vision_quiet
						throw new WebResponseError(path, Std.string(e));
						#end
					}
					#else
				func = switch path.split(".").pop().split("?").shift().toUpperCase() {
					case "PNG": FormatImageLoader.png;
					case "BMP": FormatImageLoader.bmp;
					case var type: {
						#if !vision_quiet
						throw new Unimplemented('Using `ImageTools.loadFromFile` with a file of type `${type}`');
						#end
						FormatImageLoader.png; // vision_quiet gonna vision_quiet i guess lol
					}
				}
				var httpRequest = new sys.Http(path);
				httpRequest.addHeader("User-Agent", "Vision");
				httpRequest.onBytes = (data) -> {
					if(onComplete != null)
						onComplete(func(data));
				}
				httpRequest.onError = msg -> {
					#if !vision_quiet
					throw new WebResponseError(path, msg);
					#end
				}
				httpRequest.request();
					#end
			} else {
				final handle = sys.io.File.getBytes(path);
				func = switch path.split(".").pop().split("?").shift().toUpperCase() {
					case "PNG": FormatImageLoader.png;
					case "BMP": FormatImageLoader.bmp;
					case var type: {
						#if !vision_quiet
						throw new Unimplemented('Using `ImageTools.loadFromFile` with a file of type `${type}`');
						#end
						FormatImageLoader.png;
					}
				}

				if(onComplete != null)
					onComplete(func(handle));
			}
			#else
				#if !vision_quiet
				throw new LibraryRequired("format", [], "ImageTools.loadFromFile", "function");
				#end
			#end
		#else
		if (hasJsDom()) {
			JsImageLoader.loadAsync(path, image, onComplete);
		} else {
			loadFromFileNode(path, image, onComplete);
		}
		#end
	}
	
	public static function loadFromBytes(?image:Image, bytes:ByteArray, fileFormat:ImageFormat):Image {
		image = image == null ? new Image(0, 0) : image;
		image.copyImageFrom(
			switch fileFormat {
				case VISION: ImageIO.from.bytes.vision(bytes);
				case PNG: ImageIO.from.bytes.png(bytes);
				case BMP: ImageIO.from.bytes.bmp(bytes);
				case JPEG: ImageIO.from.bytes.jpeg(bytes);
				case WEBP: ImageIO.from.bytes.webp(bytes);
				default: {
					#if !vision_quiet
					throw new Unimplemented('Using `ImageTools.fromBytes` with a file of type `${fileFormat}`');
					#end
					ImageIO.from.bytes.png(bytes);
				}
			}
		);

		return image;
	}

	overload extern public static inline function loadFromFile(?image:Image, path:String):Image {
		#if js
		if (hasJsDom()) {
			return image.copyImageFrom(JsImageLoader.loadFileSync(path));
		}
		return image.copyImageFrom(loadFromFileNodeSync(path));
		#elseif sys
		return loadFromBytes(image, File.getBytes(path), Path.extension(path));
		#else
		throw new Unimplemented("Synchronous file loading on this target");
		#end
	}

	public static function loadFromURL(?image:Image, url:String):Image {
		#if js
		if (hasJsDom()) {
			return image.copyImageFrom(JsImageLoader.loadURLSync(url));
		}
		return image.copyImageFrom(loadFromUrlNodeSync(url));
		#elseif sys
		var http = new Http(url);
		var requestStatus = 2;
		http.onBytes = (data) -> {
			image = loadFromBytes(image, data, Path.extension(url.split("?")[0]));
			requestStatus = 1;
		}
		http.onError = (msg) -> {
			#if !vision_quiet
			throw new WebResponseError(url, msg);
			#end
			requestStatus = 0;
		}
		http.request();
		
		while (requestStatus == 2) {
			#if sys
			Sys.sleep(0.1);
			#end
			// This is a busy loop. Pretty bad, but there isn't really a better way.
		}
		
		if (requestStatus == 0) {
			#if !vision_quiet
			throw new WebResponseError(url, "Failed to load image");
			#end
		}
		
		return image;
		#else
		throw new Unimplemented("Synchronous URL loading on this target");
		#end
	}

	#if js
	static inline function hasJsDom():Bool {
		return Syntax.code("typeof document !== 'undefined'");
	}

	static function loadFromFileNode(path:String, ?image:Image, ?onComplete:Image->Void):Void {
		var complete = onComplete != null ? onComplete : function(_){ };
		if (image == null) {
			image = new Image(0, 0);
		}

		if (!path.contains("://")) {
			try {
				var fs = Syntax.code("require('fs')");
				var buffer = fs.readFileSync(path);
				var bytes = nodeBufferToBytes(buffer);
				var ext = getFileExtension(path);
				complete(loadFromBytes(image, bytes, ext));
			} catch (e:Dynamic) {
				#if !vision_quiet
				throw new ImageLoadingFailed(getFileExtension(path), Std.string(e));
				#end
				complete(null);
			}
			return;
		}

		var isHttps = path.startsWith("https://");
		var http = Syntax.code("require")(isHttps ? "https" : "http");
		var options:Dynamic = { headers: { "User-Agent": "Vision", "Accept-Encoding": "identity" } };
		http.get(path, options, function(res) {
			if (res.statusCode >= 300 && res.statusCode < 400 && untyped res.headers != null && untyped res.headers["location"] != null) {
				var redirect:String = untyped res.headers["location"];
				loadFromFileNode(redirect, image, onComplete);
				return;
			}
			if (res.statusCode != 200) {
				complete(null);
				return;
			}
			var chunks = [];
			untyped res.on("data", function(chunk) {
				chunks.push(chunk);
			});
			untyped res.on("end", function(_) {
				try {
					var Buffer = Syntax.code("Buffer");
					var buffer = Buffer.concat(chunks);
					var encoding:Dynamic = untyped res.headers != null ? untyped res.headers["content-encoding"] : null;
					if (encoding != null) {
						var zlib = Syntax.code("require('zlib')");
						switch (Std.string(encoding).toLowerCase()) {
							case "gzip": buffer = zlib.gunzipSync(buffer);
							case "deflate": buffer = zlib.inflateSync(buffer);
							case "br":
								if (untyped zlib.brotliDecompressSync != null) {
									buffer = zlib.brotliDecompressSync(buffer);
								}
							default:
						}
					}
					var bytes = nodeBufferToBytes(buffer);
					var ext = getFileExtension(path);
					complete(loadFromBytes(image, bytes, ext));
				} catch (e:Dynamic) {
					complete(null);
				}
			});
		}).on("error", function(_) {
			complete(null);
		});
	}

	static function loadFromFileNodeSync(path:String):Image {
		if (path.contains("://")) {
			#if !vision_quiet
			throw new Unimplemented("ImageTools.loadFromURL (js node sync)");
			#end
			return new Image(0, 0);
		}
		try {
			var fs = Syntax.code("require('fs')");
			var buffer = fs.readFileSync(path);
			var bytes = nodeBufferToBytes(buffer);
			var ext = getFileExtension(path);
			return loadFromBytes(null, bytes, ext);
		} catch (e:Dynamic) {
			#if !vision_quiet
			throw new ImageLoadingFailed(getFileExtension(path), Std.string(e));
			#end
			return new Image(0, 0);
		}
	}

	static function loadFromUrlNodeSync(path:String):Image {
		#if !vision_quiet
		throw new Unimplemented("ImageTools.loadFromURL (js node sync)");
		#end
		return new Image(0, 0);
	}

	static function nodeBufferToBytes(buffer:Dynamic):ByteArray {
		var u8:Uint8Array = cast buffer;
		var bytes = haxe.io.Bytes.alloc(u8.byteLength);
		for (i in 0...u8.byteLength) {
			bytes.set(i, u8[i]);
		}
		return bytes;
	}

	static function getFileExtension(path:String):String {
		return path.split(".").pop().split("?").shift();
	}
	#end

	public static function exportToBytes(?image:Image, format:ImageFormat):ByteArray {
		image = image == null ? new Image(0, 0) : image;
		return switch format {
			case VISION: ImageIO.to.bytes.vision(image);
			case PNG: ImageIO.to.bytes.png(image);
			case BMP: ImageIO.to.bytes.bmp(image);
			case JPEG: ImageIO.to.bytes.jpeg(image);
			case WEBP: ImageIO.to.bytes.webp(image);
			default: {
				#if !vision_quiet
				throw new Unimplemented('Using `ImageTools.toBytes` with a file of type `${format}`');
				#end
				ImageIO.to.bytes.png(image);
			}
		};
	}

	public static function exportToFile(image:Image, pathWithFileName:String, format:ImageFormat = PNG) {
		#if js
		JsImageExporter.saveToFileAsync(image, pathWithFileName, format);
		#elseif sys
		File.saveBytes(pathWithFileName, exportToBytes(image, format));
		#else
		throw new Unimplemented("Saving to a file path on this target");
		#end
	}

	/**
		Gets an `Array2D` of all neighboring pixels at `x, y`.
		
		The pixels are added to the Array2D from left to right, top to bottom.
		
		@param image The image to get the neighbors in.
		@param x The x position of the pixel.
		@param y The y position of the pixel.
		@param kernelSize the width & height of the kernel.
		@return an `Array2D` of colors
	**/
	public static inline function getNeighborsOfPixel(image:Image, x:Int, y:Int, kernelSize:Int):Array2D<Color> {
		var neighbors = new Array2D(kernelSize, kernelSize);
		var i = 0;
		for (neighbor in getNeighborsOfPixelIter(image, x, y, kernelSize)) {
			neighbors.inner[i++] = neighbor;
		}
		return neighbors;
	}

	/**
		Gets an iterator over all neighboring pixels at `x, y`.

		The pixels are iterated on from left to right, top to bottom.

		@param image The image to get the neighbors in.
		@param x The x position of the pixel.
		@param y The y position of the pixel.
		@param kernelSize the width & height of the kernel.
		@param circular Whether or not the kernel is a circle, or a square. to get more "accurate" neighbors, set this to `true`. `false` by default.
		@return an `Array2D` of colors
	**/
	public static extern inline function getNeighborsOfPixelIter(image:Image, x:Int, y:Int, kernelSize:Int, circular:Bool = false):Iterator<Color> {
		return new NeighborsIterator(image, x, y, kernelSize, circular);
	}
}

private class NeighborsIterator {
	var roundedDown:Int;
	var image:Image;
	var x:Int;
	var y:Int;
	var X:Int;
	var Y:Int;
	var circular:Bool;

	public inline function new(image:Image, x:Int, y:Int, kernelSize:Int, circular:Bool = false) {
		this.image = image;
		this.roundedDown = (kernelSize - 1) >> 1;
		this.x = x;
		this.y = y;
		this.circular = circular;
		X = -roundedDown;
		Y = -roundedDown;
	}

	public inline function next():Color {
		do {
			Y += 1;
			if (Y > roundedDown) {
				Y = -roundedDown;
				X += 1;
			}
		} while (circular && ({x: X, y: Y} : Point2D).distanceBetweenPoints({x: roundedDown, y: roundedDown}) > roundedDown);
		return image.getSafePixel(x + X, y + Y);
	}

	public inline function hasNext():Bool {
		return X <= roundedDown && Y <= roundedDown;
	}
}
