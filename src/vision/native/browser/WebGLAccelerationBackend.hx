package vision.native.browser;

#if js
import vision.ds.Image;
import vision.native.ImageBackend;
import vision.ds.specifics.ImageCommitMode;
import vision.native.ImageBackend.ImageOperation;
import vision.native.portable.CpuAccelerationBackend;

/**
	Commits inversion, simple grayscale and threshold batches synchronously on WebGL 2.
	Selection bounds restrict fragment processing and complex regions use cached masks.
	Each selected pass copies untouched pixels on the GPU before rendering.

	CPU FALLBACK. Other operations, weighted grayscale, exposed bytes or unavailable
	WebGL send the entire batch to the CPU. Procedural views are rasterized in Haxe.
	Reading GPU pixels synchronizes device edits. Batch view changes never change the
	source image's view.
**/
class WebGLAccelerationBackend extends CpuAccelerationBackend {
	/** Queues inversion. WebGL supports it in selected transform batches. **/
	override public function invert():WebGLAccelerationBackend {
		super.invert();
		return this;
	}

	/** Simple grayscale can run on WebGL. Weighted grayscale uses the CPU. **/
	override public function grayscale(simple:Bool = false):WebGLAccelerationBackend {
		super.grayscale(simple);
		return this;
	}

	/** Queues thresholding. WebGL supports it in selected transform batches. **/
	override public function threshold(level:Int):WebGLAccelerationBackend {
		super.threshold(level);
		return this;
	}

	/**
		Checks the entire queue for supported transforms, then executes on a working GPU image. If the queue or graphics context cannot be used, executes the original batch on the CPU.
	**/
	override function execute(mode:ImageCommitMode):Image {
		if (commands.length == 0) return super.execute(mode);
		for (command in commands) switch command {
			case SelectView(_):
			case Transform(operation, _) if (operation != Grayscale):
			default: return super.execute(mode);
		}
		final result = source.clone().setView(initialView);
		if (!WebGLImageBackend.prepare(result)) return super.execute(mode);
		for (command in commands) switch command {
			case SelectView(view): result.setView(view);
			case Transform(operation, value):
				if (!WebGLImageBackend.applyView(result, operation, value)) return super.execute(mode);
			default:
		}
		if (mode == InPlace) {
			source.backend().takePixelsFrom(result.backend());
			return source;
		}
		return result.removeView();
	}
}
#end
