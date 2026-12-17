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
	Image extension methods for iterating pixels, converting coordinates, sampling neighborhoods, and reading or writing image formats. Import with using vision.tools.ImageTools.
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
		var description = "\n";
		var previousRow = 0;
		forEachPixel(image, (x, y, color) -> {
			if (previousRow != y) {
				previousRow = y;
				description += "\n";
			}
			description += color.toString();
		});
		return description;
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
		Returns a row-major iterator over the whole image. PixelIterator yields coordinates and color for each pixel.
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
		Loads and decodes a local path synchronously, then copies the result into the supplied image. The available loader depends on the target.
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
	
	/**
		Decodes the requested image format with ImageIO and replaces the destination pixels. Creates a destination when none is supplied.
	**/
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

	/**
		Loads bytes from a URL with the active target’s loader and copies the decoded raster to the destination.
	**/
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
	/**
		Checks whether the JavaScript runtime has a document object.
	**/
	static inline function hasJsDom():Bool {
		return Syntax.code("typeof document !== 'undefined'");
	}

	/**
		Loads and decodes a file through Node and reports completion through the supplied callback.
	**/
	static function loadFromFileNode(path:String, ?image:Image, ?onComplete:Image->Void):Void {
		var complete = onComplete != null ? onComplete : function(_){ };
		if (image == null) {
			image = new Image(0, 0);
		}

		if (!path.contains("://")) {
			try {
				var fileSystem = Syntax.code("require('fs')");
				var buffer = fileSystem.readFileSync(path);
				var bytes = nodeBufferToBytes(buffer);
				var extension = getFileExtension(path);
				complete(loadFromBytes(image, bytes, extension));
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
					var extension = getFileExtension(path);
					complete(loadFromBytes(image, bytes, extension));
				} catch (e:Dynamic) {
					complete(null);
				}
			});
		}).on("error", function(_) {
			complete(null);
		});
	}

	/**
		Reads local file bytes through Node and decodes using the path extension.
	**/
	static function loadFromFileNodeSync(path:String):Image {
		if (path.contains("://")) {
			#if !vision_quiet
			throw new Unimplemented("ImageTools.loadFromURL (js node sync)");
			#end
			return new Image(0, 0);
		}
		try {
			var fileSystem = Syntax.code("require('fs')");
			var buffer = fileSystem.readFileSync(path);
			var bytes = nodeBufferToBytes(buffer);
			var extension = getFileExtension(path);
			return loadFromBytes(null, bytes, extension);
		} catch (e:Dynamic) {
			#if !vision_quiet
			throw new ImageLoadingFailed(getFileExtension(path), Std.string(e));
			#end
			return new Image(0, 0);
		}
	}

	/**
		Obtains URL bytes through the Node synchronous loading path and decodes using the URL extension.
	**/
	static function loadFromUrlNodeSync(path:String):Image {
		#if !vision_quiet
		throw new Unimplemented("ImageTools.loadFromURL (js node sync)");
		#end
		return new Image(0, 0);
	}

	/**
		Copies bytes from a Node buffer into a Haxe byte array.
	**/
	static function nodeBufferToBytes(buffer:Dynamic):ByteArray {
		var sourceBytes:Uint8Array = cast buffer;
		var bytes = haxe.io.Bytes.alloc(sourceBytes.byteLength);
		for (i in 0...sourceBytes.byteLength) {
			bytes.set(i, sourceBytes[i]);
		}
		return bytes;
	}

	/**
		Extracts the last dot-separated component and strips a query string.
	**/
	static function getFileExtension(path:String):String {
		return path.split(".").pop().split("?").shift();
	}
	#end

	/**
		Encodes the image through ImageIO in the requested file format.
	**/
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

	/**
		Writes the encoded image to a file on system targets or initiates a browser download on JavaScript.
	**/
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
		Returns a clamped-color iterator over the requested neighborhood. The circular option applies the iterator’s distance filter to the offset candidates.
	**/
	public static extern inline function getNeighborsOfPixelIter(image:Image, x:Int, y:Int, kernelSize:Int, circular:Bool = false):Iterator<Color> {
		return new NeighborsIterator(image, x, y, kernelSize, circular);
	}
}

/**
	Traverses neighboring offsets and reads edge-clamped image samples.
**/
private class NeighborsIterator {
	var radius:Int;
	var image:Image;
	var x:Int;
	var y:Int;
	var columnOffset:Int;
	var rowOffset:Int;
	var circular:Bool;

	/**
		Stores the sample center and derives the scan radius from the requested kernel size.
	**/
	public inline function new(image:Image, x:Int, y:Int, kernelSize:Int, circular:Bool = false) {
		this.image = image;
		this.radius = (kernelSize - 1) >> 1;
		this.x = x;
		this.y = y;
		this.circular = circular;
		columnOffset = -radius;
		rowOffset = -radius;
	}

	/**
		Advances the row offset, wrapping to the next column when necessary, then reads the next eligible sample.
	**/
	public inline function next():Color {
		do {
			rowOffset += 1;
			if (rowOffset > radius) {
				rowOffset = -radius;
				columnOffset += 1;
			}
		} while (circular && ({x: columnOffset, y: rowOffset} : Point2D).distanceBetweenPoints({x: radius, y: radius}) > radius);
		return image.getSafePixel(x + columnOffset, y + rowOffset);
	}

	/**
		Checks whether the current offsets remain within the scan limits.
	**/
	public inline function hasNext():Bool {
		return columnOffset <= radius && rowOffset <= radius;
	}
}
