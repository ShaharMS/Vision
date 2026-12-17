package vision.native.browser;

#if js
import js.html.CanvasElement;
import js.lib.Int32Array;
import js.lib.Promise;
import js.Syntax;
import vision.ds.Color;
import vision.ds.Image;

/**
	A persistent WebGPU canvas raster. Drawing blends source textures into an
	offscreen texture, then a second pass copies that texture to the canvas.
	The persistent texture keeps the drawn contents across browser frames.
**/
@:noCompletion
class WebGpuScreen {
	// GPUTextureUsage and GPUBufferUsage bit masks from the WebGPU specification.
	static inline var COPY_SOURCE = 0x01;
	static inline var COPY_DESTINATION = 0x02;
	static inline var TEXTURE_BINDING = 0x04;
	static inline var RENDER_ATTACHMENT = 0x10;
	static inline var BUFFER_COPY_DESTINATION = 0x08;
	static inline var BUFFER_UNIFORM = 0x40;
	static inline var TEXTURE_FORMAT = "rgba8unorm";

	static final vertex = "
		@vertex fn vertexMain(@builtin(vertex_index) index: u32) -> @builtin(position) vec4f {
			var points = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
			return vec4f(points[index], 0.0, 1.0);
		}
		@group(0) @binding(0) var source: texture_2d<f32>;
	";

	public final canvas:CanvasElement;
	final device:Dynamic;
	final context:Dynamic;
	final format:String;
	final composite:Dynamic;
	final presentation:Dynamic;
	final parameters:Dynamic;
	final placement = new Int32Array(4);
	final pixels = new BrowserPixels();
	var raster:Dynamic;
	var source:Dynamic;
	var sourceWidth = 0;
	var sourceHeight = 0;
	var disposed = false;


	/** Records the formats and pipelines for compositing and presentation. **/
	public function new(canvas:CanvasElement, device:Dynamic) {
		this.canvas = canvas;
		this.device = device;
		context = Syntax.code("{0}.getContext('webgpu')", canvas);
		if (context == null) throw "The canvas has no WebGPU context.";
		format = Syntax.code("navigator.gpu.getPreferredCanvasFormat()");
		context.configure({device: device, format: format, alphaMode: "premultiplied"});
		presentation = pipeline(vertex + "
			@fragment fn fragmentMain(@builtin(position) position: vec4f) -> @location(0) vec4f {
				return textureLoad(source, vec2i(position.xy), 0);
			}", {format: format});
		composite = pipeline(vertex + "
			@group(0) @binding(1) var<uniform> placement: vec4i;
			@fragment fn fragmentMain(@builtin(position) position: vec4f) -> @location(0) vec4f {
				let color = textureLoad(source, vec2i(position.xy) - placement.xy, 0);
				let inverted = placement.z != 0;
				let rgb = select(color.rgb, vec3f(1.0) - color.rgb, inverted);
				let opacity = select(color.a, 1.0, inverted);
				return vec4f(rgb * opacity, opacity);
			}", {
			format: TEXTURE_FORMAT,
			blend: {
				color: {operation: "add", srcFactor: "one", dstFactor: "one-minus-src-alpha"},
				alpha: {operation: "add", srcFactor: "one", dstFactor: "one-minus-src-alpha"}
			}
		});
		parameters = device.createBuffer({size: 16, usage: BUFFER_COPY_DESTINATION | BUFFER_UNIFORM});
	}

	/** Checks the device limits before configuring a raster or source texture. **/
	public function fits(width:Int, height:Int):Bool {
		return width > 0 && height > 0 && width <= device.limits.maxTextureDimension2D && height <= device.limits.maxTextureDimension2D;
	}

	/** Reallocates the raster, preserves the overlapping region, and initializes exposed pixels to black. **/
	public function resize(width:Int, height:Int):Void {
		if (raster != null && width == canvas.width && height == canvas.height) return;
		final previous = raster;
		final previousWidth = canvas.width, previousHeight = canvas.height;
		canvas.width = width;
		canvas.height = height;
		raster = texture(width, height, COPY_SOURCE | COPY_DESTINATION | TEXTURE_BINDING | RENDER_ATTACHMENT);
		final encoder = device.createCommandEncoder();
		pass(encoder, raster, "clear", Color.BLACK).end();
		if (previous != null) encoder.copyTextureToTexture({texture: previous}, {texture: raster}, {
			width: width < previousWidth ? width : previousWidth,
			height: height < previousHeight ? height : previousHeight
		});
		present(encoder);
		if (previous != null) previous.destroy();
	}

	/** Replaces the current raster with a premultiplied clear color. **/
	public function clear(color:Color):Void {
		final encoder = device.createCommandEncoder();
		pass(encoder, raster, "clear", color).end();
		present(encoder);
	}

	/** Uploads a source when needed and composites only the visible intersection. **/
	public function draw(image:Image, x:Int, y:Int, invert:Bool):Void {
		final width = image.width, height = image.height;
		final changed = pixels.update(image, width, height);
		if (source == null || sourceWidth != width || sourceHeight != height) {
			if (source != null) source.destroy();
			source = texture(width, height, COPY_DESTINATION | TEXTURE_BINDING);
			sourceWidth = width;
			sourceHeight = height;
		}
		if (changed) device.queue.writeTexture({texture: source}, pixels.rgba, {bytesPerRow: width * 4}, {width: width, height: height});
		drawTexture(source, width, height, x, y, invert);
	}

	/** Returns a source texture already resident on this screen’s GPU device. **/
	public function resident(image:Image):Null<WebGpuImageBackend> {
		final backend = image.backend();
		final storage = Std.downcast(backend.deviceStorage, WebGpuImageBackend);
		return storage != null && storage.belongsTo(device) && backend.prepareDeviceStorage() ? storage : null;
	}

	/** Composites a resident image texture without a transfer through CPU memory. **/
	public function drawTexture(source:Dynamic, width:Int, height:Int, x:Int, y:Int, invert:Bool):Void {
		final left = x < 0 ? 0 : x, top = y < 0 ? 0 : y;
		final right = Std.int(Math.min(canvas.width, x + width * 1.0));
		final bottom = Std.int(Math.min(canvas.height, y + height * 1.0));
		if (right <= left || bottom <= top) return;
		placement[0] = x;
		placement[1] = y;
		placement[2] = invert ? 1 : 0;
		device.queue.writeBuffer(parameters, 0, placement);
		final group = device.createBindGroup({layout: composite.getBindGroupLayout(0), entries: [
			{binding: 0, resource: source.createView()},
			{binding: 1, resource: {buffer: parameters}}
		]});
		final encoder = device.createCommandEncoder();
		final drawing = pass(encoder, raster, "load", Color.TRANSPARENT_COLOR);
		drawing.setScissorRect(left, top, right - left, bottom - top);
		drawing.setPipeline(composite);
		drawing.setBindGroup(0, group);
		drawing.draw(3);
		drawing.end();
		present(encoder);
	}

	/** Releases browser and device resources owned by this screen. **/
	public function dispose():Void {
		if (disposed) return;
		disposed = true;
		context.unconfigure();
		if (source != null) source.destroy();
		if (raster != null) raster.destroy();
		parameters.destroy();
		pixels.rgba = null;
	}

	/** Returns a notice when the browser resets or loses this graphics device. **/
	public function onLost(callback:Void->Void):Void {
		final result:Promise<Dynamic> = device.lost;
		result.then(_ -> {
			if (!disposed) callback();
		});
	}

	/** Creates a texture-copy pipeline for the specified fragment output. **/
	function pipeline(code:String, target:Dynamic):Dynamic {
		final module = device.createShaderModule({code: code});
		return device.createRenderPipeline({
			layout: "auto",
			vertex: {module: module, entryPoint: "vertexMain"},
			fragment: {module: module, entryPoint: "fragmentMain", targets: [target]}
		});
	}

	inline function texture(width:Int, height:Int, usage:Int):Dynamic {
		return device.createTexture({size: {width: width, height: height}, format: TEXTURE_FORMAT, usage: usage});
	}

	function pass(encoder:Dynamic, target:Dynamic, operation:String, color:Color):Dynamic {
		final opacity = color.alpha / 255.0;
		return encoder.beginRenderPass({colorAttachments: [{
			view: target.createView(),
			loadOp: operation,
			storeOp: "store",
			clearValue: {r: color.red / 255.0 * opacity, g: color.green / 255.0 * opacity, b: color.blue / 255.0 * opacity, a: opacity}
		}]});
	}

	/** Draws the retained raster into the current browser presentation texture. **/
	function present(encoder:Dynamic):Void {
		final group = device.createBindGroup({layout: presentation.getBindGroupLayout(0), entries: [{binding: 0, resource: raster.createView()}]});
		final drawing = pass(encoder, context.getCurrentTexture(), "clear", Color.TRANSPARENT_COLOR);
		drawing.setPipeline(presentation);
		drawing.setBindGroup(0, group);
		drawing.draw(3);
		drawing.end();
		device.queue.submit([encoder.finish()]);
	}
}
#end
