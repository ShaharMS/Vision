package tests.support;

import vision.ds.Color;
import vision.ds.Image;

/**
	Small test images with predictable colors and patterns.
**/
class Factories {
	/**
		Allocates a uniform image. Defaults to transparent black.
	**/
	public static function blankImage(width:Int = 100, height:Int = 100, color:Color = 0x00000000):Image {
		return new Image(width, height, color);
	}

	/**
		Allocates an opaque black image.
	**/
	public static function blackImage(width:Int = 100, height:Int = 100):Image {
		return new Image(width, height, 0xFF000000);
	}

	/**
		Builds an opaque gradient with red varying by column, green by row, and blue by their combined position.
	**/
	public static function gradientImage(width:Int = 100, height:Int = 100):Image {
		var image = new Image(width, height);
		for (y in 0...height) {
			for (x in 0...width) {
				var red = Std.int((x / width) * 255);
				var green = Std.int((y / height) * 255);
				var blue = Std.int(((x + y) / (width + height)) * 255);
				image.setPixel(x, y, Color.fromRGBA(red, green, blue, 255));
			}
		}
		return image;
	}

	/**
		Alternates opaque black and white square cells of the requested size.
	**/
	public static function checkerboardImage(width:Int = 8, height:Int = 8, cellSize:Int = 2):Image {
		var image = new Image(width, height);
		for (y in 0...height) {
			for (x in 0...width) {
				var light = (Std.int(x / cellSize) + Std.int(y / cellSize)) % 2 == 0;
				image.setPixel(x, y, light ? 0xFFFFFFFF : 0xFF000000);
			}
		}
		return image;
	}

	/**
		Draws a white row on opaque black, using row one when the image has at least two rows.
	**/
	public static function whiteLineImage(width:Int = 8, height:Int = 8):Image {
		var image = new Image(width, height, 0xFF000000);
		var y = height > 1 ? 1 : 0;
		for (x in 0...width) image.setPixel(x, y, 0xFFFFFFFF);
		return image;
	}
}
