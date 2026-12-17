package vision.native.browser;

#if js
import js.lib.Promise;
import js.Syntax;

/** Tracks the one WebGPU device shared by browser screens and image storage. **/
@:noCompletion
class WebGpuDevice {
	static var sharedDevice:Null<Promise<Dynamic>>;

	/** Resolved device, or null while initialization is pending or the device is lost. **/
	public static var ready(default, null):Dynamic;

	/** Obtains a browser GPU device without changing the application’s synchronous Screen API. **/
	public static function request():Null<Promise<Dynamic>> {
		final gpu:Dynamic = Syntax.code("(typeof navigator === 'undefined' ? null : navigator.gpu)");
		if (gpu == null) return null;
		if (sharedDevice == null) {
			final pending:Promise<Dynamic> = gpu.requestAdapter();
			sharedDevice = pending.then(adapter -> adapter == null ? Promise.resolve(null) : cast adapter.requestDevice());
			sharedDevice.then(device -> {
				if (device == null) sharedDevice = null;
				else {
					ready = device;
					final lost:Promise<Dynamic> = device.lost;
					lost.then(_ -> {
						ready = null;
						sharedDevice = null;
					});
				}
			}, _ -> sharedDevice = null);
		}
		return sharedDevice;
	}
}
#end
