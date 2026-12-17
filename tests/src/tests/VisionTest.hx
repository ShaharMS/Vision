package tests;

import tests.support.Factories;
import tests.support.ExceptionAssertions;
import tests.support.ApproxAssertions;
import tests.support.ImageAssertions;
import utest.Assert;
import vision.Vision;
import vision.algorithms.BilateralFilter;
import vision.algorithms.Gauss;
import vision.algorithms.Sobel;
import vision.ds.Color;
import vision.ds.Image;
import vision.ds.ImageView;
import vision.exceptions.VisionError;
import vision.ds.Kernels;
import vision.ds.Matrix2D;
import vision.ds.Transform2D;
import vision.exceptions.MatrixShapeError;
import vision.exceptions.VisionException;
import vision.ds.specifics.GaussianKernelSize;

/**
	Public entry points and delegation to algorithm implementations.
**/
@:visionMaturity("semantic")
@:visionLifecycle("active")
class VisionTest extends utest.Test {
@:visionTestId("vision.Vision.crt#directions")
function test_crt__directions() {
	final image = new Image(4, 4, 0x80c86432);
	final horizontal = Vision.crt(image, {spacing: 2, strength: 0.5});
	final vertical = Vision.crt(image, {spacing: 2, strength: 0.5, direction: Vertical});
	final both = Vision.crt(image, {spacing: 2, strength: 0.5, direction: Both});
	for (y in 0...4) for (x in 0...4) {
		final dark = 0x80643219;
		final original = 0x80c86432;
		Assert.equals(original, image.getPixel(x, y));
		Assert.equals(y % 2 == 0 ? dark : original, horizontal.getPixel(x, y));
		Assert.equals(x % 2 == 0 ? dark : original, vertical.getPixel(x, y));
		Assert.equals(x % 2 == 0 || y % 2 == 0 ? dark : original, both.getPixel(x, y));
	}
	ExceptionAssertions.throwsType(() -> Vision.crt(image, {spacing: 0}), VisionError);
}

@:visionTestId("vision.Vision.grain#repeatable")
function test_grain__repeatable() {
	final image = new Image(8, 8, 0x40808080);
	final first = Vision.grain(image, {seed: 17, size: 2});
	final second = Vision.grain(image, {seed: 18, size: 2});
	ImageAssertions.imagesEqual(first, Vision.grain(image, {seed: 17, size: 2}));
	var different = false;
	for (y in 0...8) for (x in 0...8) {
		final pixel = first.getPixel(x, y);
		Assert.equals(64, pixel.alpha);
		Assert.equals(pixel.red, pixel.green);
		Assert.equals(pixel.green, pixel.blue);
		if (pixel != second.getPixel(x, y)) different = true;
	}
	Assert.isTrue(different);
	final view = ImageView.rectangle(3, 3, 2, 2);
	final batch = image.accelerate().setView(view).grain({seed: 17, size: 2});
	Assert.isTrue(batch.commit(InPlace) == image);
	Assert.equals(first.getPixel(3, 3), image.getPixel(3, 3));
	Assert.equals(0x40808080, image.getPixel(2, 3));
	ExceptionAssertions.throwsType(() -> Vision.grain(image, {size: Math.NaN}), VisionError);
}

@:visionTestId("vision.Vision.grade#curves")
function test_grade__curves() {
	final image = new Image(2, 2, 0x804080c0);
	final options:vision.ds.specifics.GradeOptions = {
		curve: [{x: 0, y: 1}, {x: 1, y: 0}],
		redCurve: [{x: 0, y: 0}, {x: 1, y: 0.5}]
	};
	final batch = image.accelerate().grade(options).grain({amount: 0}).crt({strength: 0});
	options.redCurve[1].y = 1;
	Assert.equals(0x80607f3f, batch.commit().getPixel(0, 0));
	ImageAssertions.imagesEqual(image, Vision.grade(image, {}));
	Assert.equals(0x80777777, Vision.grade(image, {saturation: 0}).getPixel(0, 0));
	ExceptionAssertions.throwsType(() -> Vision.grade(image, {curve: [{x: 0, y: 1}, {x: 0, y: 0}]}), VisionError);
}

@:visionTestId("vision.Vision.combine#weightedMutation")
@:visionMaturity("semantic")
@:visionLifecycle("active")
@:visionRequires("image_fixture")
function test_combine__weightedMutation() {
var base = new Image(1, 1, Color.fromRGBA(20, 40, 60));
var overlay = new Image(1, 1, Color.fromRGBA(220, 140, 100));

var result = Vision.combine(base, overlay, 25);

Assert.isTrue(result == base);
ImageAssertions.pixelEquals(result, 0, 0, Color.fromRGBA(70, 65, 70));
}

@:visionTestId("vision.Vision.gaussianBlur#fastDelegatesToGauss")
@:visionMaturity("semantic")
@:visionLifecycle("active")
@:visionRequires("image_fixture")
function test_gaussianBlur__fastDelegatesToGauss() {
var fixture = Factories.gradientImage(8, 8);
var expected = Gauss.fastBlur(fixture.clone(), GaussianKernelSize.X5, 1);
var actual = Vision.gaussianBlur(fixture.clone(), 1, GaussianKernelSize.X5, true);

ImageAssertions.imagesEqual(expected, actual);
}

@:visionTestId("vision.Vision.bilateralDenoise#delegatesToBilateralFilter")
@:visionMaturity("semantic")
@:visionLifecycle("active")
@:visionRequires("image_fixture")
function test_bilateralDenoise__delegatesToBilateralFilter() {
var fixture = Factories.gradientImage(8, 8);
var expected = BilateralFilter.filter(fixture.clone(), 0.8, 50);
var actual = Vision.bilateralDenoise(fixture.clone(), 0.8, 50);

ImageAssertions.imagesEqual(expected, actual);
}

@:visionTestId("vision.Vision.sobelEdgeDetection#delegatesToSobel")
@:visionMaturity("semantic")
@:visionLifecycle("active")
@:visionRequires("image_fixture")
function test_sobelEdgeDetection__delegatesToSobel() {
var fixture = Factories.whiteLineImage(8, 8);
var expected = Sobel.detectEdges(fixture.clone(), 100);
var actual = Vision.sobelEdgeDetection(fixture.clone(), 100);

ImageAssertions.imagesEqual(expected, actual);
}

@:visionTestId("vision.Vision.simpleImageSimilarity#identityAndSymmetry")
@:visionMaturity("semantic")
@:visionLifecycle("active")
@:visionRequires("image_fixture")
function test_simpleImageSimilarity__identityAndSymmetry() {
var first = Factories.gradientImage(8, 8);
var second = Factories.checkerboardImage(8, 8, 2);

var identical = Vision.simpleImageSimilarity(first, first.clone());
var forward = Vision.simpleImageSimilarity(first, second);
var backward = Vision.simpleImageSimilarity(second, first);

Assert.isTrue(Math.abs(identical - 1) < 0.000001);
Assert.isTrue(Math.abs(forward - backward) < 0.000001);
Assert.isTrue(forward < 1);
}

	@:visionTestId("vision.Vision.convolve#rectangularOrientation")
	function test_convolve__rectangularOrientation() {
		var image = new Image(2, 2, Color.fromRGBA(12, 34, 56, 78));
		image.setPixel(1, 0, Color.fromRGBA(40, 50, 60, 180));
		image.setPixel(0, 1, Color.fromRGBA(100, 110, 120, 200));
		var result = Vision.convolve(image, Matrix2D.fromRows([[0, 0, 2]]));

		ImageAssertions.pixelEquals(result, 0, 0, Color.fromRGBA(80, 100, 120, 78));
		ImageAssertions.pixelEquals(result, 1, 0, Color.fromRGBA(80, 100, 120, 180));
		ImageAssertions.pixelEquals(image, 0, 0, Color.fromRGBA(12, 34, 56, 78));
	}

	@:visionTestId("vision.Vision.convolve#zeroSumAndClipping")
	function test_convolve__zeroSumAndClipping() {
		var image = new Image(3, 3, Color.fromRGBA(20, 50, 120));
		image.setPixel(1, 1, Color.fromRGBA(40, 10, 255));
		var result = Vision.convolve(image, Kernels.laplacianNegative());
		ImageAssertions.pixelEquals(result, 1, 1, Color.fromRGBA(80, 0, 255));
		ExceptionAssertions.throwsType(() -> Vision.convolve(image, Matrix2D.fromRows([[1, 1]])), MatrixShapeError);
	}

	@:visionTestId("vision.Vision.convolve#presets")
	function test_convolve__presets() {
		var image = new Image(2, 2, Color.fromRGBA(19, 73, 201, 47));
		ImageAssertions.imagesEqual(image, Vision.convolve(image));
		ImageAssertions.imagesEqual(image, Vision.convolve(image, Kernels.boxBlur()));
		ImageAssertions.imagesEqual(image, Vision.convolve(image, Kernels.gaussian(5, 1)));
		ImageAssertions.imagesEqual(image, Vision.convolve(image, Kernels.unsharpMasking()));
		var kernel = Kernels.sharpen();
		kernel.set(1, 1, 0);
		Assert.equals(5.0, Kernels.sharpen().get(1, 1));
		ApproxAssertions.equalsFloat(1, Kernels.gaussian(3, 1e-200).get(1, 1));
	}

	@:visionTestId("vision.Vision.affineTransform#requiresAffine")
	function test_affineTransform__requiresAffine() {
		var image = Factories.gradientImage(3, 3);
		var affine = Transform2D.fromRows([2, 0, 0], [0, 2, 0], [0, 0, 2]);
		ImageAssertions.imagesEqual(image, Vision.affineTransform(image, affine));
		var projective = Transform2D.fromRows([1, 0, 0], [0, 1, 0], [0.25, 0, 1]);
		ExceptionAssertions.throwsType(() -> Vision.affineTransform(image, projective), VisionException);
	}

	@:visionTestId("vision.Vision.projectiveTransform#homogeneousScale")
	function test_projectiveTransform__homogeneousScale() {
		var image = Factories.gradientImage(3, 3);
		var map = Transform2D.fromRows([1, 0, 0], [0, 1, 0], [0.25, 0, 1]);
		var scaled = Transform2D.fromMatrix(map.toMatrix().multiplyWithScalar(-2));
		ImageAssertions.imagesEqual(Vision.projectiveTransform(image, map), Vision.projectiveTransform(image, scaled));
		var horizon = Transform2D.fromRows([1, 0, 0], [0, 1, 0], [1, 0, -1]);
		ExceptionAssertions.throwsType(() -> Vision.projectiveTransform(image, horizon), VisionException);
	}
}
