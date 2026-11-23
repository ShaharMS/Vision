package vision.native.browser;

#if js
import js.Browser;
import js.html.webgl.Framebuffer;
import js.html.webgl.GL;
import js.html.webgl.Texture;
import js.html.webgl.WebGL2RenderingContext;
import js.lib.Uint8Array;
import vision.ds.ByteArray;
import vision.ds.Image;
import vision.ds.specifics.ViewRegion;
import vision.exceptions.WebGlError;
import vision.native.ImageBackend.DeviceImageStorage;
import vision.native.ImageBackend.ImageOperation;

/** Device storage for one Image. Its textures belong to the creating WebGL renderer. **/
@:noCompletion
class WebGLImageBackend implements DeviceImageStorage {
	static var computeRenderer:Null<WebGlRenderer>;

	/** Creates image-owned storage when a browser WebGL context is available. **/
	public static function prepare(image:Image):Bool {
		final backend = image.backend();
		if (backend.deviceStorage != null) return backend.prepareDeviceStorage();
		if (js.Syntax.code("typeof document === 'undefined'")) return false;
		if (computeRenderer == null) {
			final context = Browser.document.createCanvasElement().getContextWebGL2();
			if (context == null) return false;
			try {
				computeRenderer = new WebGlRenderer(context);
			} catch (_:Dynamic) {
				return false;
			}
		}
		final deviceImage = computeRenderer.createImageStorage(image.width, image.height);
		if (deviceImage == null) return false;
		if (!deviceImage.isAvailable() || !backend.bindDeviceStorage(deviceImage)) {
			deviceImage.dispose();
			return false;
		}
		return backend.prepareDeviceStorage();
	}

	public static function applyView(image:Image, operation:ImageOperation, value:Int):Bool {
		if (!prepare(image)) return false;
		final storage:WebGLImageBackend = cast image.backend().deviceStorage;
		if (!storage.transformRegion(operation, value, image.backend().viewRegion())) return false;
		image.backend().markDeviceWritten();
		return true;
	}

	public final owner:WebGlRenderer;
	public var texture(default, null):Texture;
	public var onDispose:Void->Void;

	final gl:WebGL2RenderingContext;
	final width:Int;
	final height:Int;
	final pixels = new BrowserPixels();
	var output:Texture;
	var framebuffer:Framebuffer;

	public function new(owner:WebGlRenderer, gl:WebGL2RenderingContext, width:Int, height:Int) {
		this.owner = owner;
		this.gl = gl;
		this.width = width;
		this.height = height;
		texture = owner.createTexture();
	}

	public function isAvailable():Bool {
		return texture != null && !gl.isContextLost();
	}

	public function upload(packed:ByteArray, offset:Int):Bool {
		pixels.updatePacked(packed, width, height, offset);
		gl.bindTexture(GL.TEXTURE_2D, texture);
		gl.texImage2D(GL.TEXTURE_2D, 0, WebGL2RenderingContext.RGBA8, width, height, 0, GL.RGBA, GL.UNSIGNED_BYTE, pixels.rgba);
		return gl.getError() == GL.NO_ERROR;
	}

	function bindTarget(target:Texture):Bool {
		if (framebuffer == null) framebuffer = gl.createFramebuffer();
		if (framebuffer == null) return false;
		gl.bindFramebuffer(GL.FRAMEBUFFER, framebuffer);
		gl.framebufferTexture2D(GL.FRAMEBUFFER, GL.COLOR_ATTACHMENT0, GL.TEXTURE_2D, target, 0);
		final complete = gl.checkFramebufferStatus(GL.FRAMEBUFFER) == GL.FRAMEBUFFER_COMPLETE;
		if (!complete) gl.bindFramebuffer(GL.FRAMEBUFFER, null);
		return complete;
	}

	public function transform(operation:ImageOperation, value:Int):Bool return transformRegion(operation, value, null);

	function transformRegion(operation:ImageOperation, value:Int, region:Null<ViewRegion>):Bool {
		if (region != null && (region.bounds.width == 0 || region.bounds.height == 0)) return true;
		var mask:Texture = null;
		if (region != null && region.mask != null) {
			final image = region.maskImage();
			final backend = image.backend();
			final current:WebGLImageBackend = cast backend.deviceStorage;
			if (current != null && current.owner != owner) backend.releaseDeviceStorage();
			if (backend.deviceStorage == null && !backend.bindDeviceStorage(owner.createImageStorage(image.width, image.height))) return false;
			if (!backend.prepareDeviceStorage()) return false;
			final selection:WebGLImageBackend = cast backend.deviceStorage;
			mask = selection.texture;
		}
		gl.activeTexture(GL.TEXTURE0);
		if (output == null) {
			output = owner.createTexture();
			if (output == null) return false;
			gl.texImage2D(GL.TEXTURE_2D, 0, WebGL2RenderingContext.RGBA8, width, height, 0, GL.RGBA, GL.UNSIGNED_BYTE, null);
		}
		if (region != null) {
			if (!bindTarget(texture)) return false;
			gl.bindTexture(GL.TEXTURE_2D, output);
			gl.copyTexSubImage2D(GL.TEXTURE_2D, 0, 0, 0, 0, 0, width, height);
		}
		if (!bindTarget(output)) return false;
		owner.transformTexture(texture, width, height, operation, value, region, mask);
		gl.bindFramebuffer(GL.FRAMEBUFFER, null);
		if (gl.getError() != GL.NO_ERROR) return false;
		final previous = texture;
		texture = output;
		output = previous;
		return true;
	}

	public function download(packed:ByteArray, offset:Int):Void {
		if (!isAvailable() || !bindTarget(texture)) throw new WebGlError("Image pixels are unavailable from WebGL", "Image readback");
		final rgba = new Uint8Array(width * height * 4);
		gl.readPixels(0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
		gl.bindFramebuffer(GL.FRAMEBUFFER, null);
		if (gl.getError() != GL.NO_ERROR) throw new WebGlError("Could not read image pixels from WebGL", "Image readback");
		var index = 0;
		while (index < rgba.length) {
			final target = offset + index;
			packed[target] = rgba[index + 3];
			packed[target + 1] = rgba[index];
			packed[target + 2] = rgba[index + 1];
			packed[target + 3] = rgba[index + 2];
			index += 4;
		}
	}

	public function dispose():Void {
		gl.deleteTexture(texture);
		gl.deleteTexture(output);
		gl.deleteFramebuffer(framebuffer);
		texture = null;
		output = null;
		framebuffer = null;
		if (onDispose != null) {
			onDispose();
			onDispose = null;
		}
	}
}
#end
