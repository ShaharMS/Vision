package vision.native.browser;

#if js
import js.lib.Int32Array;
import js.lib.Float32Array;
import vision.algorithms.PixelFilters;
import vision.algorithms.PixelFilters.PixelFilter;
import vision.ds.ByteArray;
import vision.ds.Image;
import vision.ds.specifics.ViewRegion;
import vision.native.ImageBackend.DeviceImageStorage;
import vision.native.ImageBackend.ImageOperation;
import vision.native.portable.CpuImage;

private typedef PixelTransform = {
	final operation:Null<ImageOperation>;
	final value:Int;
	final region:Null<ViewRegion>;
	final filter:Null<PixelFilter>;
}

/**
	Owns WebGPU textures for a browser image. GPU jobs update the resident
	texture. A bounded journal makes the same edits replayable for synchronous
	CPU reads and after device loss, without waiting on a browser promise.
**/
@:noCompletion
class WebGpuImageBackend implements DeviceImageStorage {
	// Shader operation IDs following the four ImageOperation values.
	static inline final CRT = 5;
	static inline final GRAIN = 6;
	static inline final GRADE = 7;

	static var pipelineDevice:Dynamic;
	static var pipeline:Dynamic;
	final device:Dynamic;
	final width:Int;
	final height:Int;
	final pixels = new BrowserPixels();
	var packed:Null<ByteArray>;
	var baseOffset = 0;
	final transforms:Array<PixelTransform> = [];
	final parameters:Dynamic;
	public var texture(default, null):Dynamic;
	var scratch:Dynamic;

	/** Creates GPU storage only once a browser device is ready. **/
	public static function prepare(image:Image):Bool {
		final device = WebGpuDevice.ready;
		if (device == null || image.width <= 0 || image.height <= 0
			|| image.width > device.limits.maxTextureDimension2D || image.height > device.limits.maxTextureDimension2D)
			return false;
		final backend = image.backend();
		final existing = backend.deviceStorage;
		if (existing != null) return (existing is WebGpuImageBackend) && backend.prepareDeviceStorage();
		try {
			final storage = new WebGpuImageBackend(device, image.width, image.height);
			if (backend.bindDeviceStorage(storage)) return backend.prepareDeviceStorage();
			storage.dispose();
		} catch (_:Dynamic) {}
		return false;
	}

	/** Queues a transform in the image’s current rectangular selection. **/
	public static function applyView(image:Image, operation:Null<ImageOperation>, value:Int, ?filter:PixelFilter):Bool {
		final backend = image.backend();
		final region = backend.viewRegion();
		if (operation == Grayscale || (region != null && region.mask != null) || !prepare(image)) return false;
		final storage:WebGpuImageBackend = cast backend.deviceStorage;
		if (!storage.transformRegion(operation, value, region, filter)) return false;
		backend.markDeviceWritten();
		return true;
	}

	/** Allocates interchangeable source and destination textures for compute passes. **/
	function new(device:Dynamic, width:Int, height:Int) {
		this.device = device;
		this.width = width;
		this.height = height;
		if (pipelineDevice != device) {
			final shader = device.createShaderModule({code: '
				@group(0) @binding(0) var source: texture_2d<f32>;
				@group(0) @binding(1) var destination: texture_storage_2d<rgba8unorm, write>;
				@group(0) @binding(2) var<uniform> parameters: array<vec4i, 258>;

				fn noise(p: vec2u, seed: u32) -> f32 {
					var n = (p.x * 0x1f123bb5u) ^ (p.y * 0x5f356495u) ^ (seed * 0x9e3779b9u);
					n = (n ^ (n >> 16u)) * 0x7feb352du;
					n = (n ^ (n >> 15u)) * 0x846ca68bu;
					return f32((n ^ (n >> 16u)) >> 8u) / 8388607.5 - 1.0;
				}

				fn grain(p: vec2f, seed: u32) -> f32 {
					let cell = vec2u(floor(p));
					let t = smoothstep(vec2f(0), vec2f(1), fract(p));
					let a = mix(noise(cell, seed), noise(cell + vec2u(1, 0), seed), t.x);
					let b = mix(noise(cell + vec2u(0, 1), seed), noise(cell + vec2u(1, 1), seed), t.x);
					return mix(a, b, t.y);
				}

				@compute @workgroup_size(8, 8) fn main(@builtin(global_invocation_id) identifier: vec3u) {
					let relative = vec2i(identifier.xy);
					let bounds = parameters[0];
					let operation = parameters[1].x;
					let threshold = parameters[1].y;
					if (any(relative >= bounds.zw)) { return; }
					let position = relative + bounds.xy;
					let pixel = textureLoad(source, position, 0);
					let rgb = vec3i(round(pixel.rgb * 255.0));
					let controls = bitcast<vec2f>(parameters[1].zw);
					let weights = vec3f(0.2126, 0.7152, 0.0722);
					var adjusted = rgb;
					var alpha = 1.0;
					switch operation {
						case ${(ImageOperation.Invert : Int)}: { adjusted = vec3i(255) - rgb; }
						case ${(ImageOperation.SimpleGrayscale : Int)}: { adjusted = vec3i((rgb.r + rgb.g + rgb.b) / 3); }
						case ${(ImageOperation.BlackAndWhite : Int)}: { adjusted = vec3i(select(0, 255, max(max(rgb.r, rgb.g), rgb.b) > threshold)); }
						case ${CRT}: {
							let waves = 0.5 + 0.5 * cos(vec2f(position) * (6.28318530718 / controls.x));
							let line = max(select(0.0, waves.y, threshold != 1), select(0.0, waves.x, threshold != 0));
							adjusted = vec3i(floor(vec3f(rgb) * (1.0 - controls.y * line) + 0.5));
							alpha = pixel.a;
						}
						case ${GRAIN}: {
							let luma = dot(pixel.rgb, weights);
							let delta = controls.x * 4.0 * luma * (1.0 - luma) * grain(vec2f(position) / controls.y, bitcast<u32>(threshold));
							adjusted = vec3i(floor(clamp(pixel.rgb + delta, vec3f(0), vec3f(1)) * 255.0 + 0.5));
							alpha = pixel.a;
						}
						case ${GRADE}: {
							let color = vec3f(bitcast<f32>(parameters[2 + rgb.r].x), bitcast<f32>(parameters[2 + rgb.g].y), bitcast<f32>(parameters[2 + rgb.b].z));
							let saturated = mix(vec3f(dot(color, weights)), color, controls.x);
							adjusted = vec3i(floor(mix(pixel.rgb, clamp(saturated, vec3f(0), vec3f(1)), controls.y) * 255.0 + 0.5));
							alpha = pixel.a;
						}
						default: {}
					}
					textureStore(destination, position, vec4f(vec3f(adjusted) / 255.0, alpha));
				}
			'});
			pipeline = device.createComputePipeline({layout: "auto", compute: {module: shader, entryPoint: "main"}});
			pipelineDevice = device;
		}
		parameters = device.createBuffer({size: 258 * 16, usage: 0x48});
		texture = allocate();
		scratch = allocate();
	}

	/** Reports whether this storage still belongs to the active browser device. **/
	public function isAvailable():Bool return texture != null && device == WebGpuDevice.ready;

	/** Uploads the CPU pixels and starts a fresh replay history. **/
	public function upload(packed:ByteArray, offset:Int):Bool {
		if (!isAvailable()) return false;
		pixels.updatePacked(packed, width, height, offset);
		device.queue.writeTexture({texture: texture}, pixels.rgba, {bytesPerRow: width * 4}, {width: width, height: height});
		this.packed = packed;
		baseOffset = offset;
		transforms.resize(0);
		return true;
	}

	/** Reproduces the GPU transforms on the current packed CPU pixels. **/
	public function download(output:ByteArray, offset:Int):Void {
		if (packed == null) return;
		if (packed != output || baseOffset != offset) output.blit(offset, packed, baseOffset, width * height * 4);
		replay(output, offset, width, height, transforms);
		packed = output;
		baseOffset = offset;
		transforms.resize(0);
	}

	/** Saves the CPU base and its pending edits for a future synchronous Screen capture. **/
	public function snapshot():Void->Image {
		final original = new ByteArray(width * height * 4);
		original.blit(0, packed, baseOffset, original.length);
		final history = transforms.copy();
		final columns = width, rows = height;
		return () -> {
			replay(original, 0, columns, rows, history);
			return Image.loadFromBytes(original, columns, rows);
		};
	}

	/** Queues a transform over the complete image. **/
	public function transform(operation:ImageOperation, value:Int):Bool return transformRegion(operation, value, null);

	/** Dispatches only the selected rectangle and copies untouched pixels through when necessary. **/
	function transformRegion(operation:Null<ImageOperation>, value:Int, region:Null<ViewRegion>, ?filter:PixelFilter):Bool {
		if (!isAvailable() || operation == Grayscale || (operation == null && filter == null)) return false;
		final column = region == null ? 0 : region.bounds.x;
		final row = region == null ? 0 : region.bounds.y;
		final columns = region == null ? width : region.bounds.width;
		final rows = region == null ? height : region.bounds.height;
		if (columns == 0 || rows == 0) return true;
		final values = new Int32Array([column, row, columns, rows, operation == null ? 0 : (operation : Int), value, 0, 0]);
		// Slots 0 and 1 hold bounds and controls. The optional RGB table starts in slot 2.
		if (filter != null) {
			final controls = new Float32Array(values.buffer);
			switch filter {
				case Crt(direction, spacing, strength):
					values[4] = CRT;
					values[5] = switch direction { case Horizontal: 0; case Vertical: 1; case Both: 2; };
					controls[6] = spacing;
					controls[7] = strength;
				case Grain(amount, size, seed):
					values[4] = GRAIN;
					values[5] = seed;
					controls[6] = amount;
					controls[7] = size;
				case Grade(red, green, blue, saturation, strength):
					values[4] = GRADE;
					controls[6] = saturation;
					controls[7] = strength;
					final table = new Float32Array(256 * 4);
					for (i in 0...256) {
						table[4 * i] = red[i];
						table[4 * i + 1] = green[i];
						table[4 * i + 2] = blue[i];
					}
					device.queue.writeBuffer(parameters, 32, table);
			}
		}
		device.queue.writeBuffer(parameters, 0, values);
		final bind = device.createBindGroup({layout: pipeline.getBindGroupLayout(0), entries: [
			{binding: 0, resource: texture.createView()}, {binding: 1, resource: scratch.createView()},
			{binding: 2, resource: {buffer: parameters}}
		]});
		final encoder = device.createCommandEncoder();
		if (region != null)
			encoder.copyTextureToTexture({texture: texture}, {texture: scratch}, {width: width, height: height});
		final pass = encoder.beginComputePass();
		pass.setPipeline(pipeline);
		pass.setBindGroup(0, bind);
		pass.dispatchWorkgroups(Math.ceil(columns / 8.0), Math.ceil(rows / 8.0));
		pass.end();
		device.queue.submit([encoder.finish()]);
		final previous = texture;
		texture = scratch;
		scratch = previous;
		transforms.push({operation: operation, value: value, region: region, filter: filter});
		if (transforms.length >= 64) download(packed, baseOffset);
		return true;
	}

	/** Releases GPU resources and any backing references. **/
	public function dispose():Void {
		if (texture == null) return;
		texture.destroy();
		scratch.destroy();
		parameters.destroy();
		texture = null;
		scratch = null;
		packed = null;
		pixels.rgba = null;
		transforms.resize(0);
	}

	/** Checks that the texture can be shared directly with a screen on the same device. **/
	public inline function belongsTo(candidate:Dynamic):Bool return candidate == device && isAvailable();

	inline function allocate():Dynamic {
		return device.createTexture({size: {width: width, height: height}, format: "rgba8unorm", usage: 0x0f});
	}

	/** Applies journal entries in caller order using the same color rules as the portable backend. **/
	static function replay(packed:ByteArray, offset:Int, width:Int, height:Int, history:Array<PixelTransform>):Void {
		for (edit in history) {
			final region = edit.region;
			final x0 = region == null ? 0 : region.bounds.x;
			final y0 = region == null ? 0 : region.bounds.y;
			final x1 = region == null ? width : x0 + region.bounds.width;
			final y1 = region == null ? height : y0 + region.bounds.height;
			for (y in y0...y1) for (x in x0...x1) {
				final pixel = offset + (y * width + x) * 4;
				final original = vision.ds.Color.fromRGBA(packed[pixel + 1], packed[pixel + 2], packed[pixel + 3], packed[pixel]);
				final result = edit.filter == null ? CpuImage.transformColor(original, edit.operation, edit.value)
					: PixelFilters.apply(edit.filter, x, y, original);
				packed[pixel] = result.alpha;
				packed[pixel + 1] = result.red;
				packed[pixel + 2] = result.green;
				packed[pixel + 3] = result.blue;
			}
		}
	}
}
#end
