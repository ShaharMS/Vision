package vision.formats._internal.images;

import haxe.io.Path;
import vision.exceptions.WebResponseError;
import vision.exceptions.ImageLoadingFailed;
import js.lib.Promise;
import js.Browser;
import js.html.URL;
import js.lib.Uint8Array;
import js.html.Blob;
import vision.ds.ByteArray;
import vision.ds.Image;

using StringTools;

/**
	Uses browser image elements and a temporary canvas to decode image resources.
**/
class JsImageLoader {
    
    /**
        Loads a browser image resource and copies canvas pixels after its load event. The callback receives the supplied image or a newly allocated raster if source is null.
    **/
    public static function loadAsync(path:String, source:Image, callback:(Image) -> Void) {
        var imageElement = js.Browser.document.createImageElement();
		imageElement.src = path;
		imageElement.crossOrigin = "Anonymous";
		imageElement.onload = () -> {
			var canvas = js.Browser.document.createCanvasElement();

			canvas.width = imageElement.width;
			canvas.height = imageElement.height;

			canvas.getContext2d().drawImage(imageElement, 0, 0);

			if (source == null) source = new Image(imageElement.width, imageElement.height);

			var imageData = canvas.getContext2d().getImageData(0, 0, source.width, source.height);

			FrameworkImageIO.copyCanvasPixels(source, imageData);

			callback(source);
		}
    }

	/**
		Legacy browser image loading path. It waits for the image load event while requesting frames. A browser main thread cannot deliver those events while it remains in this loop.
	**/
	public static function loadURLSync(url:String):Image {
		var imageElement = Browser.document.createImageElement();
	
		imageElement.src = url;

		var promiseStatus = 2;
		var promise = new Promise<js.html.ImageElement>((resolve, reject) -> {
			imageElement.onload = () -> {
				resolve(imageElement);
				promiseStatus = 1;
			};
			imageElement.onerror = (e) -> {
				reject(e);
				promiseStatus = 0;
			};
		});

		while (promiseStatus == 2) {
			Browser.window.requestAnimationFrame(null);
		}

		URL.revokeObjectURL(url);

		if (promiseStatus == 0) {
			throw new WebResponseError(imageElement.src, "Failed to load image");
		}

		var canvas = Browser.document.createCanvasElement();
		canvas.width = imageElement.width;
		canvas.height = imageElement.height;
		canvas.getContext2d().drawImage(imageElement, 0, 0);
		var imageData = canvas.getContext2d().getImageData(0, 0, imageElement.width, imageElement.height);
		
		var visionImage = new Image(imageElement.width, imageElement.height);
		FrameworkImageIO.copyCanvasPixels(visionImage, imageData);

		return visionImage;
	}

	/**
		Wraps the encoded bytes in a Blob and passes its object URL to the synchronous URL path.
	**/
	public static function loadBytesSync(bytes:ByteArray, fileType:String):Image {
		var blob = new Blob([Uint8Array.from(bytes)], { type: fileType });
		var url = URL.createObjectURL(blob);
		return loadURLSync(url);
	}

	/**
		Normalizes a local path to a file URL before passing it to the synchronous URL path.
	**/
	public static function loadFileSync(filePath:String):Image {
		if (!filePath.startsWith("file:///")) {
			filePath = Path.normalize(filePath);
			filePath = "file:///" + filePath;
		}

		return loadURLSync(filePath);
	}
	
}