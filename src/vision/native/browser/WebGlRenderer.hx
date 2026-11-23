package vision.native.browser;

#if js
import js.html.webgl.GL;
import js.html.webgl.Program;
import js.html.webgl.Shader;
import js.html.webgl.Texture;
import js.html.webgl.UniformLocation;
import js.html.webgl.WebGL2RenderingContext;
import js.lib.Uint8Array;
import vision.ds.Color;
import vision.ds.specifics.ViewRegion;
import vision.native.ImageBackend.ImageOperation;
import vision.exceptions.WebGlError;

/**
	Draws image quads and executes texture transforms in one WebGL 2 context. Display draws blend premultiplied color into the canvas. Transform draws write straight color into the caller’s framebuffer.
**/
@:noCompletion
class WebGlRenderer {
	static final VERTEX = '#version 300 es
		uniform vec4 rectangle;
		out vec2 uv;
		void main() {
			uv = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1));
			gl_Position = vec4(rectangle.xy + uv * rectangle.zw, 0.0, 1.0);
		}';
	static final FRAGMENT = '#version 300 es
		precision highp float;
		precision highp int;
		uniform sampler2D pixels;
		uniform int operation;
		uniform int threshold;
		uniform bool present;
		uniform bool masked;
		uniform sampler2D selection;
		uniform ivec2 selectionOrigin;
		in vec2 uv;
		out vec4 color;
		void main() {
			if (masked && texelFetch(selection, ivec2(gl_FragCoord.xy) - selectionOrigin, 0).a == 0.0) discard;
			vec4 rgba = texture(pixels, uv);
			if (operation == ${(ImageOperation.Invert : Int)})
				rgba = vec4(vec3(1.0) - rgba.rgb, 1.0);
			if (operation == ${(ImageOperation.SimpleGrayscale : Int)}) {
				uvec3 rgb = uvec3(round(rgba.rgb * 255.0));
				float gray = float((rgb.r + rgb.g + rgb.b) / 3u) / 255.0;
				rgba = vec4(vec3(gray), 1.0);
			}
			if (operation == ${(ImageOperation.BlackAndWhite : Int)}) {
				ivec3 rgb = ivec3(round(rgba.rgb * 255.0));
				float level = max(max(rgb.r, rgb.g), rgb.b) > threshold ? 1.0 : 0.0;
				rgba = vec4(vec3(level), 1.0);
			}
			color = present ? vec4(rgba.rgb * rgba.a, rgba.a) : rgba;
		}';

	final graphicsContext:WebGL2RenderingContext;
	final program:Program;
	final rectangle:UniformLocation;
	final operation:UniformLocation;
	final threshold:UniformLocation;
	final present:UniformLocation;
	final masked:UniformLocation;
	final selectionOrigin:UniformLocation;
	final texture:Texture;
	final maxSize:Int;
	var width = 0;
	var height = 0;

	/**
		Builds the draw program, allocates the reusable texture and configures premultiplied source-over blending.
	**/
	public function new(graphicsContext:WebGL2RenderingContext) {
		this.graphicsContext = graphicsContext;
		final vertex = compile(GL.VERTEX_SHADER, VERTEX);
		final fragment = try {
			compile(GL.FRAGMENT_SHADER, FRAGMENT);
		} catch (error:Dynamic) {
			graphicsContext.deleteShader(vertex);
			if (Std.isOfType(error, WebGlError)) throw cast(error, WebGlError);
			throw new WebGlError(Std.string(error), "WebGL shader");
		};
		program = graphicsContext.createProgram();
		graphicsContext.attachShader(program, vertex);
		graphicsContext.attachShader(program, fragment);
		graphicsContext.linkProgram(program);
		graphicsContext.deleteShader(vertex);
		graphicsContext.deleteShader(fragment);
		if (!graphicsContext.getProgramParameter(program, GL.LINK_STATUS)) {
			final message = graphicsContext.getProgramInfoLog(program);
			graphicsContext.deleteProgram(program);
			throw new WebGlError(message, "WebGL link");
		}
		rectangle = graphicsContext.getUniformLocation(program, "rectangle");
		operation = graphicsContext.getUniformLocation(program, "operation");
		threshold = graphicsContext.getUniformLocation(program, "threshold");
		present = graphicsContext.getUniformLocation(program, "present");
		masked = graphicsContext.getUniformLocation(program, "masked");
		selectionOrigin = graphicsContext.getUniformLocation(program, "selectionOrigin");
		graphicsContext.useProgram(program);
		graphicsContext.uniform1i(graphicsContext.getUniformLocation(program, "pixels"), 0);
		graphicsContext.uniform1i(graphicsContext.getUniformLocation(program, "selection"), 1);
		maxSize = graphicsContext.getParameter(GL.MAX_TEXTURE_SIZE);
		texture = createTexture();
		graphicsContext.blendFunc(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
	}

	/**
		Compiles a shader of the requested kind. On failure, deletes the shader and reports the compiler log.
	**/
	function compile(kind:Int, source:String):Shader {
		final shader = graphicsContext.createShader(kind);
		graphicsContext.shaderSource(shader, source);
		graphicsContext.compileShader(shader);
		if (!graphicsContext.getShaderParameter(shader, GL.COMPILE_STATUS)) {
			final message = graphicsContext.getShaderInfoLog(shader);
			graphicsContext.deleteShader(shader);
			throw new WebGlError(message, "WebGL shader");
		}
		return shader;
	}

	/**
		Uploads CPU RGBA pixels when the size or content changes, then draws the texture into the canvas.
	**/
	public function draw(rgba:Uint8Array, width:Int, height:Int, changed:Bool, x:Int, y:Int, canvasWidth:Int, canvasHeight:Int, invert:Bool):Void {
		if (width > maxSize || height > maxSize) throw new WebGlError("Image exceeds the WebGL texture size limit", "WebGL draw");

		graphicsContext.bindTexture(GL.TEXTURE_2D, texture);
		if (width != this.width || height != this.height) {
			graphicsContext.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, width, height, 0, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
			this.width = width;
			this.height = height;
		} else if (changed) {
			graphicsContext.texSubImage2D(GL.TEXTURE_2D, 0, 0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
		}
		presentTexture(texture, width, height, x, y, canvasWidth, canvasHeight, invert);
	}

	/**
		Creates image-owned texture storage when dimensions fit the device and the context remains available.
	**/
	public function createImageStorage(width:Int, height:Int):WebGLImageBackend {
		if (graphicsContext.isContextLost() || width <= 0 || height <= 0 || width > maxSize || height > maxSize) return null;
		return new WebGLImageBackend(this, graphicsContext, width, height);
	}

	/**
		Creates and binds a texture configured for nearest-neighbor sampling.
	**/
	@:allow(vision.native.browser.WebGLImageBackend)
	function createTexture():Texture {
		final result = graphicsContext.createTexture();
		graphicsContext.bindTexture(GL.TEXTURE_2D, result);
		graphicsContext.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.NEAREST);
		graphicsContext.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.NEAREST);
		return result;
	}

	/**
		Maps the image rectangle from canvas pixels to clip coordinates and draws using source-over blending.
	**/
	public function presentTexture(source:Texture, width:Int, height:Int, x:Int, y:Int, canvasWidth:Int, canvasHeight:Int, invert:Bool):Void {
		graphicsContext.bindFramebuffer(GL.FRAMEBUFFER, null);
		graphicsContext.viewport(0, 0, canvasWidth, canvasHeight);
		graphicsContext.enable(GL.BLEND);
		graphicsContext.useProgram(program);
		graphicsContext.uniform4f(rectangle, 2.0 * x / canvasWidth - 1, 1 - 2.0 * y / canvasHeight, 2.0 * width / canvasWidth, -2.0 * height / canvasHeight);
		render(source, invert ? (ImageOperation.Invert : Int) : 0, 0, true);
	}

	/**
		Renders a texture operation into the currently bound framebuffer. Uses the selection bounds as a scissor and the mask to skip excluded fragments.
	**/
	@:allow(vision.native.browser.WebGLImageBackend)
	function transformTexture(source:Texture, width:Int, height:Int, operation:ImageOperation, value:Int, ?region:ViewRegion, ?mask:Texture):Void {
		graphicsContext.viewport(0, 0, width, height);
		graphicsContext.disable(GL.BLEND);
		graphicsContext.useProgram(program);
		graphicsContext.uniform4f(rectangle, -1, -1, 2, 2);
		if (region != null) {
			final bounds = region.bounds;
			graphicsContext.enable(GL.SCISSOR_TEST);
			graphicsContext.scissor(bounds.x, bounds.y, bounds.width, bounds.height);
		}
		render(source, operation, value, false, region, mask);
		graphicsContext.disable(GL.SCISSOR_TEST);
	}

	/**
		Binds source and optional selection textures, sets the operation uniforms, and draws a quad as a triangle strip.
	**/
	function render(source:Texture, filter:Int, value:Int, forDisplay:Bool, ?region:ViewRegion, ?mask:Texture):Void {
		graphicsContext.activeTexture(GL.TEXTURE0);
		graphicsContext.bindTexture(GL.TEXTURE_2D, source);
		graphicsContext.uniform1i(operation, filter);
		graphicsContext.uniform1i(threshold, value);
		graphicsContext.uniform1i(present, forDisplay ? 1 : 0);
		graphicsContext.uniform1i(masked, mask == null ? 0 : 1);
		if (mask != null) {
			graphicsContext.uniform2i(selectionOrigin, region.bounds.x, region.bounds.y);
			graphicsContext.activeTexture(GL.TEXTURE1);
			graphicsContext.bindTexture(GL.TEXTURE_2D, mask);
			graphicsContext.activeTexture(GL.TEXTURE0);
		}
		graphicsContext.drawArrays(GL.TRIANGLE_STRIP, 0, 4);
	}

	/**
		Clears the canvas framebuffer with the premultiplied representation of the supplied color.
	**/
	public function clear(color:Color):Void {
		graphicsContext.bindFramebuffer(GL.FRAMEBUFFER, null);
		final alpha = color.alpha / 255;
		graphicsContext.clearColor(color.red * alpha / 255, color.green * alpha / 255, color.blue * alpha / 255, alpha);
		graphicsContext.clear(GL.COLOR_BUFFER_BIT);
	}

	/**
		Releases the reusable texture and draw program.
	**/
	public function dispose():Void {
		graphicsContext.deleteTexture(texture);
		graphicsContext.deleteProgram(program);
	}
}
#end
