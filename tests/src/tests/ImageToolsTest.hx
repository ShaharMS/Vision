package tests;

import tests.support.ExceptionAssertions;
import tests.support.ApproxAssertions;
import tests.support.CollectionAssertions;
import tests.support.ManualFixtures;
import tests.support.Factories;
import tests.support.ImageAssertions;
import utest.Assert;
import vision.exceptions.LibraryRequired;
import vision.ds.Color;
import vision.ds.Point2D;
import vision.ds.Image;
import vision.ds.ImageFormat;
import vision.ds.ImageResizeAlgorithm;
import vision.tools.ImageTools;
#if sys
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

using vision.tools.ImageTools;

/**
	Image extension methods, neighborhood sampling and file or byte conversion.
**/
@:access(vision.tools.ImageTools)
@:visionMaturity("semantic")
@:visionLifecycle("active")
class ImageToolsTest extends utest.Test {
	static var tempFileCounter:Int = 0;

	/**
		Builds a raster with distinguishable neighbor values.
	**/
	function labeledImage():Image {
		var image = new Image(3, 3, 0x00000000);
		var colors = [
			[0xFF000011, 0xFF000022, 0xFF000033],
			[0xFF000044, 0xFF000055, 0xFF000066],
			[0xFF000077, 0xFF000088, 0xFF000099]
		];
		for (y in 0...3) {
			for (x in 0...3) {
				image.setPixel(x, y, colors[y][x]);
			}
		}
		return image;
	}

	/**
		Collects iterator samples into an array for order checks.
	**/
	function neighborValues(iterator:Iterator<Color>):Array<Color> {
		return [for (value in iterator) value];
	}

	#if sys
	/**
		Supplies a temporary path and cleans it up after the test action.
	**/
	function withTempVisionPath(prefix:String, run:String->Void):Void {
		var tempRoot = Sys.getEnv("TEMP");
		if (tempRoot == null || tempRoot == "") {
			tempRoot = Sys.getEnv("TMP");
		}
		if (tempRoot == null || tempRoot == "") {
			tempRoot = Sys.getCwd();
		}

		var directory = Path.join([tempRoot, "vision-manual-utest"]);
		if (!FileSystem.exists(directory)) {
			FileSystem.createDirectory(directory);
		}

		tempFileCounter += 1;
		var path = Path.join([directory, prefix + "-" + tempFileCounter + ".vision"]);
		var error:Dynamic = null;
		try {
			run(path);
		} catch (caught:Dynamic) {
			error = caught;
		}
		if (FileSystem.exists(path)) {
			FileSystem.deleteFile(path);
		}
		if (error != null) {
			throw error;
		}
	}
	#end

	@:visionTestId("vision.tools.ImageTools.defaultResizeAlgorithm#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_defaultResizeAlgorithm__default() {
		Assert.equals(ImageResizeAlgorithm.BilinearInterpolation, ImageTools.defaultResizeAlgorithm);
	}

	@:visionTestId("vision.tools.ImageTools.loadFromFile#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_loadFromFile__default() {
		#if sys
		withTempVisionPath("load-from-file", function(path) {
			var source = labeledImage();
			File.saveBytes(path, ImageTools.exportToBytes(source, ImageFormat.VISION));
			var result = ImageTools.loadFromFile(new Image(0, 0), path);
			ImageAssertions.hasDimensions(result, 3, 3);
			ImageAssertions.pixelEquals(result, 0, 0, 0xFF000011);
			ImageAssertions.pixelEquals(result, 1, 1, 0xFF000055);
			ImageAssertions.pixelEquals(result, 2, 2, 0xFF000099);
		});
		#else
		Assert.pass();
		#end
	}

	@:visionTestId("vision.tools.ImageTools.loadFromURL#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	@:Ignored("requires network fixture")
	function ignored_test_loadFromURL__default() {
		Assert.pass();
	}

	@:visionTestId("vision.tools.ImageTools.exportToFile#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_exportToFile__default() {
		#if sys
		withTempVisionPath("export-to-file", function(path) {
			var source = Factories.gradientImage(3, 3);
			var expected = ImageTools.exportToBytes(source, ImageFormat.VISION);
			ImageTools.exportToFile(source, path, ImageFormat.VISION);
			Assert.isTrue(FileSystem.exists(path));
			CollectionAssertions.bytes(expected.toArray(), File.getBytes(path));
		});
		#else
		Assert.pass();
		#end
	}

	@:visionTestId("vision.tools.ImageTools.loadFromBytes#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_loadFromBytes__default() {
		var source = labeledImage();
		var result = ImageTools.loadFromBytes(new Image(0, 0), ImageTools.exportToBytes(source, ImageFormat.VISION), ImageFormat.VISION);
		ImageAssertions.hasDimensions(result, 3, 3);
		ImageAssertions.pixelEquals(result, 2, 2, 0xFF000099);
	}

	@:visionTestId("vision.tools.ImageTools.loadFromBytes#legacyVisionHeader")
	function test_loadFromBytes__legacyVisionHeader() {
		final bytes = haxe.io.Bytes.ofHex("0200010000000100000000ff112233ff445566");
		final image = ImageTools.loadFromBytes(new Image(0, 0), bytes, ImageFormat.VISION);
		ImageAssertions.hasDimensions(image, 2, 1);
		ImageAssertions.pixelEquals(image, 1, 0, 0xff445566);
		final stored = vision.formats.ImageIO.from.bytes.vision(bytes);
		Assert.equals(1, stored.getView().x);
		Assert.equals(1, stored.getView().width);
	}

	@:visionTestId("vision.tools.ImageTools.loadFromBytes#tiny")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_loadFromBytes__tiny() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageTools.loadFromBytes(new Image(0, 0), new vision.ds.ByteArray(0), ImageFormat.PNG), LibraryRequired);
		#elseif (python || cs)
		Assert.pass();
		#else
		var source = Factories.checkerboardImage(2, 2, 1);
		var bytes = ImageTools.exportToBytes(source, ImageFormat.PNG);
		var result = ImageTools.loadFromBytes(new Image(0, 0), bytes, ImageFormat.PNG);
		ImageAssertions.hasDimensions(result, 2, 2);
		ImageAssertions.pixelEquals(result, 0, 0, 0xFFFFFFFF);
		ImageAssertions.pixelEquals(result, 1, 0, 0xFF000000);
		#end
	}

	@:visionTestId("vision.tools.ImageTools.loadFromBytes#checkerboard")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_loadFromBytes__checkerboard() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageTools.loadFromBytes(new Image(0, 0), new vision.ds.ByteArray(0), ImageFormat.BMP), LibraryRequired);
		#else
		var source = Factories.checkerboardImage(4, 4, 1);
		var bytes = ImageTools.exportToBytes(source, ImageFormat.BMP);
		var result = ImageTools.loadFromBytes(new Image(0, 0), bytes, ImageFormat.BMP);
		ImageAssertions.hasDimensions(result, 4, 4);
		ImageAssertions.pixelEquals(result, 0, 1, 0xFF000000);
		ImageAssertions.pixelEquals(result, 1, 1, 0xFFFFFFFF);
		#end
	}

	@:visionTestId("vision.tools.ImageTools.exportToBytes#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_exportToBytes__default() {
		var image = labeledImage();
		ImageAssertions.imagesEqual(image, ImageTools.loadFromBytes(null, ImageTools.exportToBytes(image, ImageFormat.VISION), ImageFormat.VISION));
	}

	@:visionTestId("vision.tools.ImageTools.exportToBytes#tiny")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_exportToBytes__tiny() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageTools.exportToBytes(labeledImage(), ImageFormat.PNG), LibraryRequired);
		#elseif (python || cs)
		Assert.pass();
		#else
		var result = ImageTools.exportToBytes(Factories.gradientImage(3, 3), ImageFormat.PNG);
		CollectionAssertions.bytes([137, 80, 78, 71], result.getBytes(0, 4));
		#end
	}

	@:visionTestId("vision.tools.ImageTools.exportToBytes#checkerboard")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_exportToBytes__checkerboard() {
		#if (!format && !js)
		ExceptionAssertions.throwsType(() -> ImageTools.exportToBytes(labeledImage(), ImageFormat.BMP), LibraryRequired);
		#else
		var result = ImageTools.exportToBytes(Factories.checkerboardImage(4, 4, 1), ImageFormat.BMP);
		CollectionAssertions.bytes([66, 77], result.getBytes(0, 2));
		#end
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixel#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixel__default() {
		var result = ImageTools.getNeighborsOfPixel(labeledImage(), 1, 1, 3);
		CollectionAssertions.nestedValues([
			[0xFF000044, 0xFF000077, 0xFF000022],
			[0xFF000055, 0xFF000088, 0xFF000033],
			[0xFF000066, 0xFF000099, 0xFF000033]
		], result.to2DArray());
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixel#tiny")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixel__tiny() {
		var result = ImageTools.getNeighborsOfPixel(labeledImage(), 0, 0, 3);
		CollectionAssertions.nestedValues([
			[0xFF000011, 0xFF000044, 0xFF000011],
			[0xFF000011, 0xFF000044, 0xFF000022],
			[0xFF000022, 0xFF000055, 0xFF000033]
		], result.to2DArray());
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixel#checkerboard")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixel__checkerboard() {
		var result = ImageTools.getNeighborsOfPixel(Factories.checkerboardImage(4, 4, 1), 1, 1, 3);
		CollectionAssertions.nestedValues([
			[0xFF000000, 0xFFFFFFFF, 0xFF000000],
			[0xFFFFFFFF, 0xFF000000, 0xFFFFFFFF],
			[0xFF000000, 0xFFFFFFFF, 0xFF000000]
		], result.to2DArray());
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixelIter#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixelIter__default() {
		CollectionAssertions.values([
			0xFF000044,
			0xFF000077,
			0xFF000022,
			0xFF000055,
			0xFF000088,
			0xFF000033,
			0xFF000066,
			0xFF000099,
			0xFF000033
		], neighborValues(ImageTools.getNeighborsOfPixelIter(labeledImage(), 1, 1, 3)));
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixelIter#tiny")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixelIter__tiny() {
		CollectionAssertions.values([
			0xFF000011,
			0xFF000044,
			0xFF000011,
			0xFF000011,
			0xFF000044,
			0xFF000022,
			0xFF000022,
			0xFF000055,
			0xFF000033
		], neighborValues(ImageTools.getNeighborsOfPixelIter(labeledImage(), 0, 0, 3)));
	}

	@:visionTestId("vision.tools.ImageTools.getNeighborsOfPixelIter#checkerboard")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_getNeighborsOfPixelIter__checkerboard() {
		CollectionAssertions.values([
			0xFF000000,
			0xFFFFFFFF,
			0xFF000000,
			0xFFFFFFFF,
			0xFF000000,
			0xFFFFFFFF,
			0xFF000000,
			0xFFFFFFFF,
			0xFF000000
		], neighborValues(ImageTools.getNeighborsOfPixelIter(Factories.checkerboardImage(4, 4, 1), 1, 1, 3)));
	}

	@:visionTestId("vision.tools.ImageTools.forEachPixel#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_forEachPixel__default() {
		var visited:Array<{x:Int, y:Int, color:Color}> = [];
		ManualFixtures.coordinateImage(2, 2).forEachPixel((x, y, color) -> visited.push({x: x, y: y, color: color}));
		var expected = [
			{x: 0, y: 0},
			{x: 0, y: 1},
			{x: 1, y: 0},
			{x: 1, y: 1}
		];
		Assert.equals(expected.length, visited.length);
		for (index in 0...expected.length) {
			Assert.equals(expected[index].x, visited[index].x);
			Assert.equals(expected[index].y, visited[index].y);
			ImageAssertions.colorEquals(ManualFixtures.coordinateColor(expected[index].x, expected[index].y), visited[index].color);
		}
	}

	@:visionTestId("vision.tools.ImageTools.forEachPixelInView#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_forEachPixelInView__default() {
		var instance = ManualFixtures.coordinateImage(4, 4);
		instance.setView(ManualFixtures.rectangleView(1, 1, 2, 1));
		var visited = [];
		instance.forEachPixelInView((x, y, color) -> visited.push('$x,$y'));
		CollectionAssertions.values(['1,1', '2,1'], visited);
	}

	@:visionTestId("vision.tools.ImageTools.iterator#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_iterator__default() {
		var count = 0;
		for (_ in ManualFixtures.coordinateImage(3, 2).iterator()) {
			count++;
		}
		Assert.equals(6, count);
	}

	@:visionTestId("vision.tools.ImageTools.center#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_center__default() {
		var center = ManualFixtures.coordinateImage(4, 3).center();
		ApproxAssertions.equalsFloat(2, center.x);
		ApproxAssertions.equalsFloat(1.5, center.y);
	}

	@:visionTestId("vision.tools.ImageTools.pixelToRelative#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_pixelToRelative__default() {
		var result = ManualFixtures.coordinateImage(4, 4).pixelToRelative(new Point2D(2, 1));
		ApproxAssertions.equalsFloat(0.5, result.x);
		ApproxAssertions.equalsFloat(0.25, result.y);
	}

	@:visionTestId("vision.tools.ImageTools.relativeToPixel#default")
	@:visionMaturity("semantic")
	@:visionLifecycle("active")
	function test_relativeToPixel__default() {
		var result = ManualFixtures.coordinateImage(4, 4).relativeToPixel(new Point2D(0.5, 0.25));
		ApproxAssertions.equalsFloat(2, result.x);
		ApproxAssertions.equalsFloat(1, result.y);
	}
}
