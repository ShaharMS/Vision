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

	final gl:WebGL2RenderingContext;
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

	public function new(gl:WebGL2RenderingContext) {
		this.gl = gl;
		final vertex = compile(GL.VERTEX_SHADER, VERTEX);
		final fragment = try {
			compile(GL.FRAGMENT_SHADER, FRAGMENT);
		} catch (error:Dynamic) {
			gl.deleteShader(vertex);
			if (Std.isOfType(error, WebGlError)) throw cast(error, WebGlError);
			throw new WebGlError(Std.string(error), "WebGL shader");
		};
		program = gl.createProgram();
		gl.attachShader(program, vertex);
		gl.attachShader(program, fragment);
		gl.linkProgram(program);
		gl.deleteShader(vertex);
		gl.deleteShader(fragment);
		if (!gl.getProgramParameter(program, GL.LINK_STATUS)) {
			final message = gl.getProgramInfoLog(program);
			gl.deleteProgram(program);
			throw new WebGlError(message, "WebGL link");
		}
		rectangle = gl.getUniformLocation(program, "rectangle");
		operation = gl.getUniformLocation(program, "operation");
		threshold = gl.getUniformLocation(program, "threshold");
		present = gl.getUniformLocation(program, "present");
		masked = gl.getUniformLocation(program, "masked");
		selectionOrigin = gl.getUniformLocation(program, "selectionOrigin");
		gl.useProgram(program);
		gl.uniform1i(gl.getUniformLocation(program, "pixels"), 0);
		gl.uniform1i(gl.getUniformLocation(program, "selection"), 1);
		maxSize = gl.getParameter(GL.MAX_TEXTURE_SIZE);
		texture = createTexture();
		gl.blendFunc(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
	}

	function compile(kind:Int, source:String):Shader {
		final shader = gl.createShader(kind);
		gl.shaderSource(shader, source);
		gl.compileShader(shader);
		if (!gl.getShaderParameter(shader, GL.COMPILE_STATUS)) {
			final message = gl.getShaderInfoLog(shader);
			gl.deleteShader(shader);
			throw new WebGlError(message, "WebGL shader");
		}
		return shader;
	}

	public function draw(rgba:Uint8Array, width:Int, height:Int, changed:Bool, x:Int, y:Int, canvasWidth:Int, canvasHeight:Int, invert:Bool):Void {
		if (width > maxSize || height > maxSize) throw new WebGlError("Image exceeds the WebGL texture size limit", "WebGL draw");

		gl.bindTexture(GL.TEXTURE_2D, texture);
		if (width != this.width || height != this.height) {
			gl.texImage2D(GL.TEXTURE_2D, 0, GL.RGBA, width, height, 0, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
			this.width = width;
			this.height = height;
		} else if (changed) {
			gl.texSubImage2D(GL.TEXTURE_2D, 0, 0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, rgba);
		}
		presentTexture(texture, width, height, x, y, canvasWidth, canvasHeight, invert);
	}

	public function createImageStorage(width:Int, height:Int):WebGLImageBackend {
		if (gl.isContextLost() || width <= 0 || height <= 0 || width > maxSize || height > maxSize) return null;
		return new WebGLImageBackend(this, gl, width, height);
	}

	@:allow(vision.native.browser.WebGLImageBackend)
	function createTexture():Texture {
		final result = gl.createTexture();
		gl.bindTexture(GL.TEXTURE_2D, result);
		gl.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MIN_FILTER, GL.NEAREST);
		gl.texParameteri(GL.TEXTURE_2D, GL.TEXTURE_MAG_FILTER, GL.NEAREST);
		return result;
	}

	public function presentTexture(source:Texture, width:Int, height:Int, x:Int, y:Int, canvasWidth:Int, canvasHeight:Int, invert:Bool):Void {
		gl.bindFramebuffer(GL.FRAMEBUFFER, null);
		gl.viewport(0, 0, canvasWidth, canvasHeight);
		gl.enable(GL.BLEND);
		gl.useProgram(program);
		gl.uniform4f(rectangle, 2.0 * x / canvasWidth - 1, 1 - 2.0 * y / canvasHeight, 2.0 * width / canvasWidth, -2.0 * height / canvasHeight);
		render(source, invert ? (ImageOperation.Invert : Int) : 0, 0, true);
	}

	@:allow(vision.native.browser.WebGLImageBackend)
	function transformTexture(source:Texture, width:Int, height:Int, operation:ImageOperation, value:Int, ?region:ViewRegion, ?mask:Texture):Void {
		gl.viewport(0, 0, width, height);
		gl.disable(GL.BLEND);
		gl.useProgram(program);
		gl.uniform4f(rectangle, -1, -1, 2, 2);
		if (region != null) {
			final bounds = region.bounds;
			gl.enable(GL.SCISSOR_TEST);
			gl.scissor(bounds.x, bounds.y, bounds.width, bounds.height);
		}
		render(source, operation, value, false, region, mask);
		gl.disable(GL.SCISSOR_TEST);
	}

	function render(source:Texture, filter:Int, value:Int, forDisplay:Bool, ?region:ViewRegion, ?mask:Texture):Void {
		gl.activeTexture(GL.TEXTURE0);
		gl.bindTexture(GL.TEXTURE_2D, source);
		gl.uniform1i(operation, filter);
		gl.uniform1i(threshold, value);
		gl.uniform1i(present, forDisplay ? 1 : 0);
		gl.uniform1i(masked, mask == null ? 0 : 1);
		if (mask != null) {
			gl.uniform2i(selectionOrigin, region.bounds.x, region.bounds.y);
			gl.activeTexture(GL.TEXTURE1);
			gl.bindTexture(GL.TEXTURE_2D, mask);
			gl.activeTexture(GL.TEXTURE0);
		}
		gl.drawArrays(GL.TRIANGLE_STRIP, 0, 4);
	}

	public function clear(color:Color):Void {
		gl.bindFramebuffer(GL.FRAMEBUFFER, null);
		final alpha = color.alpha / 255;
		gl.clearColor(color.red * alpha / 255, color.green * alpha / 255, color.blue * alpha / 255, alpha);
		gl.clear(GL.COLOR_BUFFER_BIT);
	}

	public function dispose():Void {
		gl.deleteTexture(texture);
		gl.deleteProgram(program);
	}
}
#end
