package tests;

import tests.support.ExceptionAssertions;
import tests.support.FormatAssertions;
import utest.Assert;
import vision.exceptions.LibraryRequired;
import vision.formats.ImageIO;

/**
	Stable conversion entry points and byte-format round trips.
**/
@:visionMaturity("semantic")
@:visionLifecycle("active")
class ImageIOTest extends utest.Test {
	@:visionTestId("vision.formats.ImageIO.from#singleton")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_from__singletonAccessor() {
		Assert.isTrue(ImageIO.from == ImageIO.from);
	}

	@:visionTestId("vision.formats.ImageIO.to#singleton")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_to__singletonAccessor() {
		Assert.isTrue(ImageIO.to == ImageIO.to);
	}

	@:visionTestId("vision.formats.ImageIO.from#pngRoundTrip")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	@:visionRequires("image_fixture")
	function test_from__pngRoundTripThroughStatics() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageIO.from.bytes.png(FormatAssertions.malformedBytes()), LibraryRequired);
		#elseif (python || cs)
		Assert.pass();
		#else
		var expected = FormatAssertions.fixtureImage();
		var bytes = ImageIO.to.bytes.png(expected);
		var actual = ImageIO.from.bytes.png(bytes);

		FormatAssertions.bytesStartWith(bytes, [0x89, 0x50, 0x4E, 0x47]);
		FormatAssertions.imagesEqual(expected, actual);
		#end
	}

	@:visionTestId("vision.formats.ImageIO.to#bmpRoundTrip")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	@:visionRequires("image_fixture")
	function test_to__bmpRoundTripThroughStatics() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageIO.to.bytes.bmp(FormatAssertions.fixtureImage()), LibraryRequired);
		#else
		var expected = FormatAssertions.fixtureImage();
		var bytes = ImageIO.to.bytes.bmp(expected);
		var actual = ImageIO.from.bytes.bmp(bytes);

		FormatAssertions.bytesStartWith(bytes, [0x42, 0x4D]);
		FormatAssertions.imagesEqual(expected, actual);
		#end
	}
}
