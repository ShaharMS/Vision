package vision.helpers;

import vision.exceptions.MultithreadFailure;
import haxe.Exception;

/**
	Runs a job and records completion for callback delivery. Threaded targets start a system thread. JavaScript invokes the job inside a Promise executor, and other targets call it directly.
**/
class VisionThread {
	static var COUNT:Int = 0;

	var underlying:#if js js.lib.Promise<Bool> #elseif (target.threaded) sys.thread.Thread #else Dynamic #end;

	/**
	 * The currently assigned job. should be a function with 0 parameters and no return type (`Void` `->` `Void`)
	 */
	public var job:Void -> Void;

	/**
	 * Dispatches when the job fails
	 */
	public var onFailed(default, set):Exception->Void;

	/**
	 * Dispatches when the job is done
	 */
	public var onDone(default, set):Void->Void;

	/**
	 * |Value|Status|
	 * |---|:---:|
	 * |`true`|After the job is done|
	 * |`false`|After the job has failed|
	 * |`null`|Before/During the job|
	 */
	public var jobDone(default, null):Null<Bool>;

	/**
	 * Makes `Done` and `Failed` events relaunch when set.
	 */
	public var relaunchEvents:Bool = false;

	/**
	 * The `ID` of the thread. useful for debugging when the thread fails.
	 */
	public final count:Int;

	/**
		Stores the job, assigns a diagnostic ID, and initializes completion and failure handlers.
	**/
	public function new(job:Void->Void) {
		this.job = job;
		count = COUNT++;
		onFailed = (error:Exception) -> {
			throw new MultithreadFailure(count, error);
		};
		onDone = () -> {};
	}

	/**
		Runs the assigned job according to the target. Records its outcome before notifying the corresponding callback.
	**/
	public function start() {
		#if js
		underlying = new js.lib.Promise((resolve, reject) -> {
			try {
				job();
				jobDone = true;
				onDone();
				resolve(true);
			} catch (error) {
				try {
					onFailedWrapper(error);
					resolve(false);
				} catch (failure) {
					reject(failure);
				}
			}
		});
		#elseif (target.threaded)
		underlying = sys.thread.Thread.create(() -> {
			try {
				job();
				jobDone = true;
				onDone();
			} catch (e) {
				onFailedWrapper(e);
			}
		});
		#else
		try {
			job();
			jobDone = true;
			onDone();
		} catch (e) {
			onFailedWrapper(e);
		}
		#end
	}

	/**
		Marks the job failed before forwarding the error to the failure callback.
	**/
	function onFailedWrapper(error) {
		jobDone = false;
		onFailed(error);
	}

	/**
		Creates and starts a job runner, then returns it.
	**/
	public static function create(job:Void->Void):VisionThread {
		var runner = new VisionThread(job);
		runner.start();
		return runner;
	}

	/**
		Installs the failure handler. With event relaunch enabled and a recorded outcome, calls the supplied handler immediately with null.
	**/
	function set_onFailed(value:Exception->Void):Exception->Void {
		if (relaunchEvents && jobDone != null)
			value(null);

		return onFailed = value;
	}

	/**
		Installs the completion handler. With event relaunch enabled and a recorded outcome, calls the supplied handler immediately.
	**/
	function set_onDone(value:() -> Void):() -> Void {
		if (relaunchEvents && jobDone != null)
			value();

		return onDone = value;
	}
}
