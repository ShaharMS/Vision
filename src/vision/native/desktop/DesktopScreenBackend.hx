package vision.native.desktop;

#if ((cpp && !cppia && (windows || mac || vision_vulkan)) || (windows && hl && vision_hashlink_screen))
import vision.ds.Color;
import vision.ds.Image;
import vision.exceptions.ScreenError;
import vision.native.portable.CpuScreenBackend;

/** Shares device compositing and the portable fallback across desktop windows. **/
@:noCompletion
class DesktopScreenBackend extends CpuScreenBackend {
	/**
		Clears the frame through the image acceleration batch and presents the result.
	**/
	override public function clear(color:Color):Void {
		frame.accelerate().clear(color).commit(InPlace);
		presentFrame();
	}

	/**
		Attempts device compositing first. If unavailable, draws through the CPU driver before presenting.
	**/
	override public function draw(image:Image, x:Int, y:Int):Void {
		if (!DesktopImageStorage.composite(frame, image, x, y, false)) super.draw(image, x, y);
		presentFrame();
	}

	/**
		Composites inversion on the GPU for images without views. Uses the portable inversion and draw path for other images.
	**/
	override public function drawInverted(image:Image, x:Int, y:Int):Void {
		if (!image.hasView() && DesktopImageStorage.composite(frame, image, x, y, true)) presentFrame();
		else super.drawInverted(image, x, y);
	}

	/**
		Submits the current frame and raises ScreenError when the platform presentation call fails.
	**/
	function presentFrame():Void {
		if (!present()) throw new ScreenError("Could not present the desktop frame");
	}

	/**
		Platform hook for displaying the current frame. This shared implementation returns false until overridden.
	**/
	public function present():Bool return false;

	/**
		Releases device storage before discarding the inherited frame.
	**/
	override public function dispose():Void {
		if (frame != null) frame.backend().releaseDeviceStorage();
		super.dispose();
	}
}
#end
