package tests;

#if vision_browser_tests
import haxe.io.Bytes;
import tests.support.ExceptionAssertions;
import utest.Assert;
import utest.Async;
import vision.ds.Color;
import vision.ds.Image;
import vision.native.browser.BrowserText;
import vision.exceptions.FontLoadingError;
import vision.exceptions.TextDrawingError;
import vision.exceptions.VisionError;

/**
	Browser text rendering, clipping and typed error behavior.
**/
@:visionMaturity("semantic")
@:visionLifecycle("active")
class TextDrawingTest extends utest.Test {
	@:visionTestId("vision.ds.Image.drawText#mixedDirection")
	function test_drawText__mixedDirection() {
		final ltr = new Image(240, 54);
		final rtl = new Image(240, 54);
		final text = "abc العربية 123";
		ltr.drawText(10, 4, text, {size: 24, color: Color.WHITE});
		rtl.drawText(230, 4, text, {size: 24, color: Color.WHITE, rightToLeft: true});
		Assert.isTrue(ltr.toArray().filter(color -> color.alpha > 0).length > 100);
		Assert.isTrue(rtl.toArray().filter(color -> color.alpha > 0).length > 100);
		Assert.isFalse(ltr.exportToBytes().compare(rtl.exportToBytes()) == 0);
	}

	/** Checks that Canvas uses the requested pixel size when it constructs the font shorthand. **/
	@:visionTestId("vision.ds.Image.drawText#browserFontSize")
	function test_drawText__browserFontSize() {
		final small = new Image(180, 50);
		final large = new Image(180, 50);
		small.drawText(0, 0, "MMMM", {size: 10, fontFamily: "monospace"});
		large.drawText(0, 0, "MMMM", {size: 30, fontFamily: "monospace"});
		final smallArea = small.toArray().filter(color -> color.alpha > 0).length;
		final largeArea = large.toArray().filter(color -> color.alpha > 0).length;
		Assert.isTrue(smallArea > 0 && largeArea > smallArea * 3);
	}

	@:visionTestId("vision.ds.Image.drawText#invalidSize")
	function test_drawText__throwsTypedError() {
		final image = new Image(20, 20);
		final error = ExceptionAssertions.capture(() -> image.drawText(0, 0, "Text", {size: 0}));
		Assert.isTrue(Std.isOfType(error, TextDrawingError));
		Assert.isTrue(Std.isOfType(error, VisionError));
	}

	@:access(vision.native.browser.BrowserText)
	@:visionTestId("vision.native.browser.BrowserText.loadFont#invalidFont")
	function test_loadFont__rejectsInvalidFont(async:Async) {
		BrowserText.loadFont("Invalid Example", Bytes.ofString("invalid font"), 400, false).then(_ -> {
			Assert.fail("Invalid font loaded.");
			async.done();
		}, error -> {
			Assert.isTrue(Std.isOfType(error, FontLoadingError));
			Assert.isTrue(Std.isOfType(error, VisionError));
			async.done();
		});
	}

	@:visionTestId("vision.ds.Image.drawText#clipping")
	function test_drawText__clipping() {
		final image = new Image(48, 50, Color.BLUE);
		final ink = Color.fromRGBA(255, 0, 0, 128);
		image.drawText(-4, -2, "MMMM\nMMMM", {size: 22, color: ink, lineHeight: 24});
		var upper = 0;
		var lower = 0;
		for (y in 0...image.height)
			for (x in 0...image.width) {
				final color = image.getPixel(x, y);
				Assert.equals(255, color.alpha);
				Assert.isTrue(color.red <= 128);
				if (color.red == 0) continue;
				if (y < 22) upper++; else lower++;
			}
		Assert.isTrue(upper > 10);
		Assert.isTrue(lower > 10);
	}
}
#end
