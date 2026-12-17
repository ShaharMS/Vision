package tests;

import haxe.Exception;
import tests.support.ExceptionAssertions;
import utest.Assert;
import vision.exceptions.MultithreadFailure;
import vision.helpers.VisionThread;
#if target.threaded
import sys.thread.Lock;
#end

/**
	Job execution and completion or failure callback behavior.
**/
@:access(vision.helpers.VisionThread)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class VisionThreadTest extends utest.Test {
	@:visionTestId("vision.helpers.VisionThread.new#capturesJobAndCount")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_new__capturesJobAndCount() {
		var first = new VisionThread(() -> {});
		var second = new VisionThread(() -> {});

		Assert.notNull(first.job);
		Assert.equals(null, first.jobDone);
		Assert.equals(false, first.relaunchEvents);
		Assert.equals(first.count + 1, second.count);
	}

	@:visionTestId("vision.helpers.VisionThread.create#startsImmediately")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_create__startsImmediately() {
		var ran = false;
		var subject = VisionThread.create(() -> ran = true);

		waitForResolution(subject);

		Assert.isTrue(ran);
		Assert.equals(true, subject.jobDone);
	}

	@:visionTestId("vision.helpers.VisionThread.start#callsOnDone")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_start__callsOnDone() {
		var ran = false;
		var doneCalls = 0;
		#if target.threaded
		final notified = new Lock();
		#end
		var subject = new VisionThread(() -> ran = true);
		subject.onDone = () -> {
			doneCalls++;
			#if target.threaded
			notified.release();
			#end
		};

		subject.start();
		#if target.threaded
		Assert.isTrue(notified.wait(2.0), "The completion callback did not run");
		#end

		Assert.isTrue(ran);
		Assert.equals(true, subject.jobDone);
		Assert.equals(1, doneCalls);
	}

	@:visionTestId("vision.helpers.VisionThread.onFailed#defaultWrapsFailure")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_onFailed__defaultWrapsFailure() {
		var subject = new VisionThread(() -> {});
		var error = ExceptionAssertions.capture(() -> subject.onFailed(new Exception("boom")));

		Assert.isTrue(Std.isOfType(error, MultithreadFailure));
		Assert.isTrue(ExceptionAssertions.messageOf(error).indexOf("Thread number #" + subject.count + " failed: boom") != -1);
	}

	@:visionTestId("vision.helpers.VisionThread.onFailed#wrapperMarksFailure")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_onFailedWrapper__marksFailureAndInvokesHandler() {
		var captured:Exception = null;
		var subject = new VisionThread(() -> {});
		subject.onFailed = error -> captured = error;

		subject.onFailedWrapper(new Exception("boom"));

		Assert.equals(false, subject.jobDone);
		Assert.notNull(captured);
		Assert.equals("boom", captured.message);
	}

	@:visionTestId("vision.helpers.VisionThread.relaunchEvents#replaysCompletedEvents")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_relaunchEvents__replaysCompletedEvents() {
		var doneCalls = 0;
		var failedCalls = 0;
		var failedPayload:Dynamic = "unset";
		var subject = new VisionThread(() -> {});
		subject.relaunchEvents = true;

		subject.jobDone = true;
		subject.onDone = () -> doneCalls++;

		subject.jobDone = false;
		subject.onFailed = error -> {
			failedCalls++;
			failedPayload = error;
		};

		Assert.equals(1, doneCalls);
		Assert.equals(1, failedCalls);
		Assert.equals(null, failedPayload);
	}

	@:visionTestId("vision.helpers.VisionThread.start#routesJobFailure")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_start__routesJobFailure() {
		var captured:Exception = null;
		var doneCalls = 0;
		#if target.threaded
		final notified = new Lock();
		#end
		var subject = new VisionThread(() -> { throw new Exception("job failure"); });
		subject.onFailed = error -> {
			captured = error;
			#if target.threaded
			notified.release();
			#end
		};
		subject.onDone = () -> doneCalls++;
		subject.start();
		#if target.threaded
		Assert.isTrue(notified.wait(2.0), "The failure callback did not run");
		#end
		Assert.equals(false, subject.jobDone);
		Assert.notNull(captured);
		Assert.equals("job failure", captured.message);
		Assert.equals(0, doneCalls);
	}

	/**
		Waits for a job outcome before checking recorded state and callbacks.
	**/
	function waitForResolution(subject:VisionThread):Void {
		#if sys
		var attempts = 0;
		while (subject.jobDone == null && attempts < 200) {
			Sys.sleep(0.01);
			attempts++;
		}
		#end
		Assert.isTrue(subject.jobDone != null);
	}
}
