package vision.ds;

using vision.tools.ImageTools;

import vision.formats.ImageIO;
import vision.native.ImageBackend;
import vision.ds.ByteArray;
import vision.exceptions.Unimplemented;
import vision.algorithms.BilinearInterpolation as Bilinear; // Avoid naming collisions with ImageResizeAlgorithm
import vision.algorithms.BicubicInterpolation as Bicubic; // Avoid naming collisions with ImageResizeAlgorithm
import vision.algorithms.CatmullRomInterpolation as CatmullRom;
import vision.algorithms.MitchellNetravaliInterpolation as MitchellNetravali;
import vision.algorithms.LanczosInterpolation as Lanczos;
import vision.ds.Color;
import vision.ds.Rectangle;
import vision.ds.ImageView;
import vision.ds.ImageResizeAlgorithm;
import vision.ds.specifics.TextOptions;
import vision.exceptions.OutOfBounds;
import vision.tools.ImageTools;
using vision.tools.MathTools;
using vision.tools.ArrayTools;

/**
	Represents a 2D image as a matrix of colors. Pixel storage and platform operations are handled by its backend.
**/
@:transitive
abstract Image(ImageBackend) {
	/**
		Returns mutable ARGB pixel bytes. Exposing them materializes and releases graphics backing.
	**/
	public var underlying(get, #if vision_allow_resize set #else never #end):ByteArray;

	inline function get_underlying() {
		return this.bytes();
	}

	#if vision_allow_resize
	inline function set_underlying(bytes:ByteArray) {
		this = ImageBackend.fromPixels(bytes, width, height);
		return bytes;
	}
	#end

	/** Whether this source image has available device storage owned by its native image backend. **/
	public var isGpuBacked(get, never):Bool;

	inline function get_isGpuBacked():Bool {
		return this.isGpuBacked;
	}

	/**
		Begins a batch of operations on this image. Calling `commit()` blocks
		until the selected implementation finishes the batch. The current view is
		snapshotted immediately: later edits to the live image view do not affect this
		batch. Queue `setView()` or `removeView()` on the returned batch to change the
		selection used by subsequent commands without changing this image's view.

		Each queued selection is snapshotted at the time of the call. Coordinates
		remain in image space. A new-image commit returns an image without a view;
		an in-place commit preserves this image's live selection. See the concrete
		acceleration class for each operation's execution and fallback behavior.

		@return A new synchronous batch targeting this image.
	**/
	public inline function accelerate():ImageAcceleration return new ImageAcceleration(cast this);

	@:allow(vision.native)
	inline function backend():ImageBackend return this;


	/**
		The width of the image.
	**/
	public var width(get, #if vision_allow_resize set #else never #end):Int;

	inline function get_width() {
		return this.width;
	}

	#if vision_allow_resize
	inline function set_width(value:Int) {
		resize(value, height);
		return width;
	}
	#end

	/**
		The height of the image.
	**/
	public var height(get, #if vision_allow_resize set #else never #end):Int;

	inline function get_height()
		return this.height;

	#if vision_allow_resize
	inline function set_height(value:Int) {
		resize(width, value);
		return height;
	}
	#end

	/**
		The active selection in image coordinates, or null for the whole image.
		Shared views reflect geometry and mask edits immediately. Empty views select no pixels.
	**/
	public var view(get, set):Null<ImageView>;

	inline function get_view():Null<ImageView> return this.getView();
	inline function set_view(view:Null<ImageView>):Null<ImageView> { this.setView(view); return view; }

	/**
		Creates a new image of the given size. Once is created, the image cannot be resized.

		@param width The width of the image.
		@param height The height of the image.
		@param color The color to fill the image with. if unspecified, the image is transparent.
	**/
	public inline function new(width:Int, height:Int, color:Color = 0x00000000) {
		this = ImageBackend.allocate(width, height, color);
	}


	//--------------------------------------------------------------------------
	// Pixels
	//--------------------------------------------------------------------------



	//--------------------------------------------------------------------------
	// Getters
	//--------------------------------------------------------------------------



	/**
		Gets the color of the pixel at the given coordinates.

		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@throws OutOfBounds if the coordinates are outside the bounds of the image.
		@return The color of the pixel at the given coordinates.
	**/
	public inline function getPixel(x:Int, y:Int):Color {
		if (!hasPixel(x, y)) {
			#if !vision_quiet
			throw new OutOfBounds(cast this, new IntPoint2D(x, y));
			#else
			return getSafePixel(x, y);
			#end
		}
		return this.readColor(y * width + x);
	}

	/**
		Gets the color of the pixel at the given coordinates.

		Coordinates outside the bounds of the image are allowed, and will return the color of the closest pixel.

		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@return The color of the pixel at the given coordinates.
	**/
	public inline function getSafePixel(x:Int, y:Int):Color {
		return getPixel(x.clamp(0, width - 1), y.clamp(0, height - 1));
	}

	@:allow(vision)
	inline function getUnsafePixel(x:Int, y:Int):Color {
		return this.readColor(y * width + x);
	}

	/**
		Gets the color of the pixel at the given coordinates.
		These coordinates can also be of type `Float`, in which case
		the value returned should be an interpolation of the surrounding, physical pixels.

	*This Operation is safe - Out of bound coordinates won't throw an error, and will instead use the closest pixel.**

		### How Does This Work?

		Lets say we want the pixel at `(0.5, 0.5)`:
		```
		(0,0)   (1,0)                                     
														 
			  ·     < Y (0.5)                      
														 
		(0,1)   (1,1)                                     
			  ^                                           
			X (0.5)                                        
		```

		First, we're going to calculate the actual fraction - the means, extracting the numbers after the decimal point:

			final xFraction = x - Std.int(x);
			final yFraction = y - Std.int(y);


		Then, we just multiply each of the surrounding pixel's value by it's distance from the initial X value (using `xFraction` and `yFraction`):

			final pixelsBeforeYMultiplier = 1 - yFraction, pixelsAfterYMultiplier = yFraction;
			final pixelsBeforeXMultiplier = 1 - xFraction, pixelsAfterXMultiplier = xFraction;
			final bottomLayer = pixelsBeforeYMultiplier * (pixelsBeforeXMultiplier * getPixel(Std.int(x), Std.int(y)) + pixelsAfterXMultiplier * getPixel(Std.int(x) + 1, Std.int(y)));
			final topLayer = pixelsAfterYMultiplier * (pixelsBeforeXMultiplier * getPixel(Std.int(x), Std.int(y) + 1) + pixelsAfterXMultiplier * getPixel(Std.int(x) + 1, Std.int(y) + 1));


		And add the two layers to get the result:


			var finalColor:Color = Std.int(bottomLayer + topLayer);


		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@return The color of the pixel at the given coordinates.
	**/
	public inline function getFloatingPixel(x:Float, y:Float):Color {

		if (!hasPixel(Math.ceil(x), Math.ceil(y)) || !hasPixel(Math.floor(x), Math.floor(y))) {
			x = x.boundFloat(0, width - 1);
			y = y.boundFloat(0, height - 1);
		}
		final yFraction = y - Std.int(y), xFraction = x - Std.int(x);
		final red =  Std.int((1 - yFraction) * ((1 - xFraction) * getPixel(Std.int(x), Std.int(y)).red + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y)).red) + yFraction * ((1 - xFraction) * getSafePixel(Std.int(x), Std.int(y) + 1).red + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y) + 1).red));
		final green =  Std.int((1 - yFraction) * ((1 - xFraction) * getPixel(Std.int(x), Std.int(y)).green + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y)).green) + yFraction * ((1 - xFraction) * getSafePixel(Std.int(x), Std.int(y) + 1).green + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y) + 1).green));
		final blue =  Std.int((1 - yFraction) * ((1 - xFraction) * getPixel(Std.int(x), Std.int(y)).blue + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y)).blue) + yFraction * ((1 - xFraction) * getSafePixel(Std.int(x), Std.int(y) + 1).blue + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y) + 1).blue));
		final alpha =  Std.int((1 - yFraction) * ((1 - xFraction) * getPixel(Std.int(x), Std.int(y)).alpha + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y)).alpha) + yFraction * ((1 - xFraction) * getSafePixel(Std.int(x), Std.int(y) + 1).alpha + xFraction * getSafePixel(Std.int(x) + 1, Std.int(y) + 1).alpha));
		return Color.fromRGBA(red, green, blue, alpha);
	}

	

	//--------------------------------------------------------------------------
	// Setters
	//--------------------------------------------------------------------------



	/**
		Sets the color of the pixel at the given coordinates.

		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.
		@param color The color to set the pixel to.

		@throws OutOfBounds if the coordinates are outside the bounds of the image.
	**/
	public inline function setPixel(x:Int, y:Int, color:Color) {
		if (!hasPixel(x, y)) {
			#if vision_quiet
			#else
			throw new OutOfBounds(cast this, new IntPoint2D(x, y));
			#end
		} else {
			if (hasView()) {
				if (hasPixelInView(x, y)) {
					this.writeColor(y * width + x, color);
				}
			} else {
				this.writeColor(y * width + x, color);
			}
		}	
		
	}

	public inline function setSafePixel(x:Int, y:Int, color:Color) {
		x = x.clamp(0, width - 1);
		y = y.clamp(0, height - 1);
		if (hasView()) {
			if (hasPixelInView(x, y)) {
				this.writeColor(y * width + x, color);
			}
		} else {
			this.writeColor(y * width + x, color);
		}
	}

	public inline function setFloatingPixel(x:Float, y:Float, color:Color) {
		if (!hasPixel(Math.ceil(x), Math.ceil(y)) || !hasPixel(Math.floor(x), Math.floor(y))) {
			setFloatingPixel(x.boundFloat(0, width - 1), y.boundFloat(0, height - 1), color);
			return;
		}
		final yFraction = y - Std.int(y), xFraction = x - Std.int(x);

		// (0, 0) strength: (1 - xFraction, 1 - yFraction)
		// (0, 1) strength: (1 - xFraction,     yFraction)
		// (1, 0) strength: (	 xFraction, 1 - yFraction)
		// (1, 1) strength: (	 xFraction,     yFraction)
		setPixel(x.floor(), y.floor(), Color.fromRGBAFloat(((1 - xFraction) + (1 - yFraction)) / 2 * color.redFloat, ((1 - xFraction) + (1 - yFraction)) / 2 * color.greenFloat, ((1 - xFraction) + (1 - yFraction)) / 2 * color.blueFloat, color.alphaFloat));
		if (!y.isInt()) setPixel(x.floor(), y.ceil() , Color.fromRGBAFloat(((1 - xFraction) + (    yFraction)) / 2 * color.redFloat, ((1 - xFraction) + (    yFraction)) / 2 * color.greenFloat, ((1 - xFraction) + (    yFraction)) / 2 * color.blueFloat, color.alphaFloat));
		if (!x.isInt()) setPixel(x.ceil() , y.floor(), Color.fromRGBAFloat(((    xFraction) + (1 - yFraction)) / 2 * color.redFloat, ((    xFraction) + (1 - yFraction)) / 2 * color.greenFloat, ((    xFraction) + (1 - yFraction)) / 2 * color.blueFloat, color.alphaFloat));
		if (!x.isInt() && !y.isInt()) setPixel(x.ceil() , y.ceil() , Color.fromRGBAFloat(((    xFraction) + (    yFraction)) / 2 * color.redFloat, ((    xFraction) + (    yFraction)) / 2 * color.greenFloat, ((    xFraction) + (    yFraction)) / 2 * color.blueFloat, color.alphaFloat));
	}

	@:allow(vision)
	inline function setUnsafePixel(x:Int, y:Int, color:Color) {
		this.writeColor(y * width + x, color);
	}



	//--------------------------------------------------------------------------
	// Painters
	//--------------------------------------------------------------------------



	/**
		Sets the color of a pixel, but doesn't completely overwrite the pixel:

		- if the color of the new pixel is the same as the old pixel, the old pixel is kept.
		- if the alpha of the new pixel is 0, the old pixel is kept.
		- if the alpha of the new pixel is 255, the new pixel is kept.
		- if the alpha of the new pixel is between 0 and 255, the new pixel is blended with the old pixel.

		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.
		@param color The color to set the pixel to. Pay attention to the alpha value.
		@throws OutOfBounds if the coordinates are outside the bounds of the image.
	**/
	public inline function paintPixel(x:Int, y:Int, color:Color) {
		if (x < 0 || x >= width || y < 0 || y >= height) {
			#if !vision_quiet
			throw new OutOfBounds(cast this, new IntPoint2D(x, y));
			#end
		} else if (color.alphaFloat == 1) {
			setPixel(x, y, color);
		} 
		var oldColor = getPixel(x, y);
		if (oldColor.alphaFloat == 0) {
			setPixel(x, y, color);
		} else {
			var oldColor = getPixel(x, y);
			var newColor = Color.fromRGBAFloat(
				color.redFloat * color.alphaFloat + oldColor.redFloat * (1 - color.alphaFloat),
				color.greenFloat * color.alphaFloat + oldColor.greenFloat * (1 - color.alphaFloat), 
				color.blueFloat * color.alphaFloat + oldColor.blueFloat * (1 - color.alphaFloat), 
				oldColor.alphaFloat + (1 - oldColor.alphaFloat) * color.alphaFloat
			);
			setPixel(x, y, newColor);
		}
	}

	public inline function paintFloatingPixel(x:Float, y:Float, color:Color) {
		if (x < 0 || x >= width || y < 0 || y >= height) {
			paintFloatingPixel(x.boundFloat(0, width - 1), y.boundFloat(0, height - 1), color);
		} else if (x.isInt() && y.isInt()) {
			paintPixel(x.floor(), y.floor(), color);
		} else {
			
			final yFraction = y - Std.int(y), xFraction = x - Std.int(x);

			// (0, 0) strength: (1 - xFraction, 1 - yFraction)
			// (0, 1) strength: (1 - xFraction,     yFraction)
			// (1, 0) strength: (	 xFraction, 1 - yFraction)
			// (1, 1) strength: (	 xFraction,     yFraction)
			final ix = x.floor(), iy = y.floor();
			for (posX in [0, 1]) {
				if (posX == 1 && x == ix) continue;
				for (posY in [0, 1]) {
					if (posY == 1 && y == iy) continue;
					var oldColor = getPixel(ix + posX, iy + posY);
					color.alphaFloat = ((if (posX == 0) 1 - xFraction else xFraction) + (if (posY == 0) 1 - yFraction else yFraction)) / 2;
					var newColor = Color.fromRGBAFloat(
						color.redFloat * color.alphaFloat + oldColor.redFloat * (1 - color.alphaFloat),
						color.greenFloat * color.alphaFloat + oldColor.greenFloat * (1 - color.alphaFloat), 
						color.blueFloat * color.alphaFloat + oldColor.blueFloat * (1 - color.alphaFloat), 
						oldColor.alphaFloat + (1 - oldColor.alphaFloat) * color.alphaFloat
					);
					setPixel(ix + posX, iy + posY, newColor);
				}
			}
			
		}
	}

	public inline function paintSafePixel(x:Int, y:Int, color:Int) {
		paintPixel(x.clamp(0, width - 1), y.clamp(0, height - 1), color);
	}

	@:allow(vision)
	inline function paintUnsafePixel(x:Int, y:Int, color:Color) {
		var oldColor = getUnsafePixel(x, y);
		var newColor = Color.fromRGBAFloat(
			color.redFloat * color.alphaFloat + oldColor.redFloat * (1 - color.alphaFloat),
			color.greenFloat * color.alphaFloat + oldColor.greenFloat * (1 - color.alphaFloat), 
			color.blueFloat * color.alphaFloat + oldColor.blueFloat * (1 - color.alphaFloat), 
			oldColor.alphaFloat + (1 - oldColor.alphaFloat) * color.alphaFloat
		);
		setUnsafePixel(x, y, newColor);
		
	}

	//--------------------------------------------------------------------------
	// Checks
	//--------------------------------------------------------------------------



	/**
		Checks if the given coordinates are within the bounds of the image.

		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@return True if the coordinates are within the bounds of the image.
	**/
	public inline function hasPixel(x:Float, y:Float):Bool {
		return (x >= 0 && y >= 0 && x < width && y < height);
	}

	//

	//--------------------------------------------------------------------------
	// Copying & Pasting
	//--------------------------------------------------------------------------

	/**
		Moves the pixel at `(fromX, fromY)` to `(toX, toY)` and resets the color at `(fromX, fromY)`.

		@param fromX The x-coordinate of the pixel to move.
		@param fromY The y-coordinate of the pixel to move.
		@param toX The x-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param toY The y-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param oldPixelResetColor After moving the pixel, the color of the pixel at `(fromX, fromY)` resets to `0x00000000`. To change that color, set this parameter
	**/
	public function movePixel(fromX:Int, fromY:Int, toX:Int, toY:Int, oldPixelResetColor:Color) {
		setPixel(toX, toY, getPixel(fromX, fromY));
		setPixel(fromX, fromY, oldPixelResetColor);
	}

	/**
		Moves the pixel at `(fromX, fromY)` to `(toX, toY)` and resets the color at `(fromX, fromY)`. Values outside teh bounds of `this` image are allowed.

		@param fromX The x-coordinate of the pixel to move.
		@param fromY The y-coordinate of the pixel to move.
		@param toX The x-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param toY The y-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param oldPixelResetColor After moving the pixel, the color of the pixel at `(fromX, fromY)` resets to `0x00000000`. To change that color, set this parameter
	**/
	public function moveSafePixel(fromX:Int, fromY:Int, toX:Int, toY:Int, oldPixelResetColor:Color) {
		setSafePixel(toX, toY, getSafePixel(fromX, fromY));
		setSafePixel(fromX, fromY, oldPixelResetColor);
	}

	/**
		Moves the pixel at `(fromX, fromY)` to `(toX, toY)` and resets the color at `(fromX, fromY)`. Fractional values are allowed.
		
		This Operation is safe - Out of bound coordinates won't throw an error, and will instead use the closest pixel.

		@param fromX The x-coordinate of the pixel to move.
		@param fromY The y-coordinate of the pixel to move.
		@param toX The x-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param toY The y-coordinate of the pixel to set to the color of `(fromX, fromY)` to.
		@param oldPixelResetColor After moving the pixel, the color of the pixel at `(fromX, fromY)` resets to `0x00000000`. To change that color, set this parameter
	**/
	public function moveFloatingPixel(fromX:Float, fromY:Float, toX:Float, toY:Float, oldPixelResetColor:Color) {
		setFloatingPixel(toX, toY, getFloatingPixel(fromX, fromY));
		setFloatingPixel(fromX, fromY, oldPixelResetColor);
	}

	@:allow(vision)
	function moveUnsafePixel(fromX:Int, fromY:Int, toX:Int, toY:Int, oldPixelResetColor:Color) {
		setUnsafePixel(toX, toY, getUnsafePixel(fromX, fromY));
		setUnsafePixel(fromX, fromY, oldPixelResetColor);
	}

	/**
		Copies a pixel from the given image to this image.

		@param image The image to copy the pixel from.
		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@throws OutOfBounds if the given coordinates are outside the bounds of one or both of the images
		@return The color of the pixel at the given coordinates.
	**/
	public inline function copyPixelFrom(image:Image, x:Int, y:Int):Color {
		final c = image.getPixel(x, y);
		setPixel(x, y, c);
		return c;
	}

	/**
		Copies a pixel from this image to the given image.

		@param image The image to copy the pixel to.
		@param x The x coordinate of the pixel.
		@param y The y coordinate of the pixel.

		@throws OutOfBounds if the given coordinates are outside the bounds of one or both of the images
		@return The color of the pixel at the given coordinates.
	**/
	public inline function copyPixelTo(image:Image, x:Int, y:Int):Color {
		return image.copyPixelFrom(cast this, x, y);
	}

	/**
	    Copies an image's graphics data, while retaining this image's `ImageView`

		@param image The image to copy data from
		@returns This image
	**/
	public inline function copyImageFrom(image:Image):Image {
		var currentView = getView();
		this = image.backend().copy();
		setView(currentView);
		return cast this;
	}

	/**
		Returns a portion of the image, specified by a rectangle.

		@param rect The rectangle specifying the portion of the image to return.

		@throws OutOfBounds if the portion of the image to get is outside the bounds of the original image.
		@return A new image containing the specified portion of the original image.
	**/
	public inline function getImagePortion(rect:Rectangle):Image {
		var subImage = new Image(rect.width, rect.height, 0);
		for (x in rect.x...rect.x + rect.width) {
			for (y in rect.y...rect.y + rect.height) {
				subImage.setPixel(x - rect.x, y - rect.y, getPixel(x, y));
			}
		}
		return subImage;
	}

	/**
		Sets a portion of the image, specified by a rectangle, to another image.

		@param rect The rectangle specifying the portion of the image to set.
		@param image The image to set the portion of the image to.

		@throws OutOfBounds if the portion of the image to set is outside the bounds of the original image.
	**/
	public inline function setImagePortion(rect:Rectangle, image:Image) {
		for (x in rect.x...rect.x + rect.width) {
			for (y in rect.y...rect.y + rect.height) {
				setPixel(x, y, image.getPixel(x - rect.x, y - rect.y));
			}
		}
	}

	

	//--------------------------------------------------------------------------
	// Graphics Drawing Methods
	//--------------------------------------------------------------------------



	/**
		Draws a line from (x1, y1) to (x2, y2) using the given color.
	**/
	public inline function drawLine(x1:Int, y1:Int, x2:Int, y2:Int, color:Color) {
		var dx = Math.abs(x2 - x1);
		var dy = Math.abs(y2 - y1);
		var sx = (x1 < x2) ? 1 : -1;
		var sy = (y1 < y2) ? 1 : -1;
		var err = dx - dy;
		var safety = 0;
		while (true && safety++ < 10000) {
			setSafePixel(x1, y1, color);
			if (x1 == x2 && y1 == y2)
				break;
			var e2 = 2 * err;
			if (e2 > -dy) {
				err -= dy;
				x1 += sx;
			}
			if (e2 < dx) {
				err += dx;
				y1 += sy;
			}
		}
	}

	/**
		Draws an intine line specified by a Ray2D object.

	*Notice** - The (0, 0) point is **not** the same is `image.getPixel(0, 0)`,
		but rather the bottom left corner of the image - `image.getPixel(0, image.height - 1)`.

		This "vertical flip" is done to match the way the ray is draw on the cartesian plane.

		@param line The line to draw.
		@param color The color to draw the line with.

		@see Ray2D
	**/
	public inline function drawRay2D(line:Ray2D, color:Color) {
		var p1:IntPoint2D;
		var p2:IntPoint2D;
		if (line.slope == 0) {
			p1 = new IntPoint2D(0, Std.int(line.point.y));
			p2 = new IntPoint2D(width - 1, Std.int(line.point.y));
		} else {
			p1 = IntPoint2D.fromPoint2D(line.getPointAtY(0));
			p2 = IntPoint2D.fromPoint2D(line.getPointAtY(height - 1));
		}
		var x1 = p1.x, y1 = p1.y, x2 = p2.x, y2 = p2.y;
		var dx = Math.abs(x2 - x1);
		var dy = Math.abs(y2 - y1);
		var sx = (x1 < x2) ? 1 : -1;
		var sy = (y1 < y2) ? 1 : -1;
		var err = dx - dy;

		var safetyNet = 0;
		while (true && safetyNet++ <= 10000) {
			if (hasPixel(x1, y1)) {
				setPixel(x1, y1, color);
			}
			if (x1 == x2 && y1 == y2)
				break;
			var e2 = 2 * err;
			if (e2 > -dy) {
				err -= dy;
				x1 += sx;
			}
			if (e2 < dx) {
				err += dx;
				y1 += sy;
			}
		}
	}

	/**
		Draws a `Line2D` object using the given color.

		If the line segment is not completely within the image, 
		it doesn't throw an error, but just draws the part of the 
		line segment that is within the image.

		@param line The line segment to draw.
		@param color The color to draw the line segment with.

		@see Line2D
	**/
	public inline function drawLine2D(line:Line2D, color:Color) {
		var p1 = IntPoint2D.fromPoint2D(line.start);
		var p2 = IntPoint2D.fromPoint2D(line.end);
		var x1 = p1.x, y1 = p1.y, x2 = p2.x, y2 = p2.y;
		var dx = Math.abs(x2 - x1);
		var dy = Math.abs(y2 - y1);
		var sx = (x1 < x2) ? 1 : -1;
		var sy = (y1 < y2) ? 1 : -1;
		var err = dx - dy;
		while (true) {
			if (hasPixel(x1, y1)) {
				setPixel(x1, y1, color);
			}
			if (x1 == x2 && y1 == y2)
				break;
			var e2 = 2 * err;
			if (e2 > -dy) {
				err -= dy;
				x1 += sx;
			}
			if (e2 < dx) {
				err += dx;
				y1 += sy;
			}
		}
	}

	/**
		Sets a rectangle of pixels to the given color, essentially filling it with the given color.

		@param rect The rectangle to fill: The fill starts at (x, y) and extends to (x + width, y + height), not including the endpoints.
		@param color The color to fill that rectangular portion with.
	**/
	public inline function fillRect(x:Int, y:Int, width:Int, height:Int, color:Color) {
		final region = this.viewRegion();
		final bounds = region.bounds;
		final left = Std.int(Math.max(bounds.x, x));
		final top = Std.int(Math.max(bounds.y, y));
		final right = Std.int(Math.min(bounds.x + bounds.width, x * 1.0 + width));
		final bottom = Std.int(Math.min(bounds.y + bounds.height, y * 1.0 + height));
		for (column in left...right)
			for (row in top...bottom)
				if (region.contains(column, row)) this.writeColor(row * this.width + column, color);
	}

	/**
		Draws a rectangular outline of the given color.

		This function is a shortcut for just doing repeated calls to drawLine.

		@param rect The rectangle to draw the outline of.
		@param color The color to draw the outline with.
	**/
	public inline function drawRect(x:Int, y:Int, width:Int, height:Int, color:Color) {
		drawLine(x, y, x + width, y, color);
		drawLine(x + width, y, x + width, y + height, color);
		drawLine(x + width, y + height, x, y + height, color);
		drawLine(x, y + height, x, y, color);
	}

	/**
		Draws a curved line specified by a line and one control point.

		This method draws a quadratic Bezier curve.

		@param line The line to draw.
		@param control The control point of the curve.
		@param color The color to draw the line with.
		@param accuracy The number of iterations to use when drawing the curve. the higher the number, the more iterations are used, and the more accurate the curve is. for example, accuracy of 100 will draw the curve with 100 iterations, and will draw 100 points on the curve. **default is 1000**

		@see Line2D
	**/
	public inline function drawQuadraticBezier(line:Line2D, control:IntPoint2D, color:Color, accuracy:Float = 1000) {
		function bezier(t:Float, p0:IntPoint2D, p1:IntPoint2D, p2:IntPoint2D):IntPoint2D {
			var t2 = t * t;
			var t3 = t2 * t;
			return new Point2D(p0.x * (1 - t) * (1 - t)
				+ p1.x * 2 * t * (1 - t)
				+ p2.x * t * t,
				p0.y * (1 - t) * (1 - t)
				+ p1.y * 2 * t * (1 - t)
				+ p2.y * t * t);
		}

		var p0 = IntPoint2D.fromPoint2D(line.start);
		var p1 = IntPoint2D.fromPoint2D(control);
		var p2 = IntPoint2D.fromPoint2D(line.end);
		var i = 0.;
		var step = 1 / accuracy;
		while (i <= 1) {
			var p = bezier(i, p0, p1, p2);
			if (hasPixel(p.x, p.y)) {
				setPixel(p.x, p.y, color);
			}
			i += step;
		}
		if (hasPixel(p0.x, p0.y)) setPixel(p0.x, p0.y, color);
		if (hasPixel(p2.x, p2.y)) setPixel(p2.x, p2.y, color);
	}

	/**
		Draws a curved line specified by a line and two control points.

		This method draws a cubic Bezier curve.

		@param line The line to draw.
		@param control1 The first control point of the curve.
		@param control2 The second control point of the curve.
		@param color The color to draw the curve with.
		@param accuracy The number of iterations to use when drawing the curve. The higher the number, the more iterations are used, and the more accurate the curve is. For example: accuracy of 100 will draw the curve with 100 iterations, and will draw 100 points on the curve. **default is 1000**

		@see Line2D
	**/
	public inline function drawCubicBezier(line:Line2D, control1:IntPoint2D, control2:IntPoint2D, color:Color, ?accuracy:Float = 1000) {
		inline function bezier(t:Float, p0:IntPoint2D, p1:IntPoint2D, p2:IntPoint2D, p3:IntPoint2D):IntPoint2D {
			var cX = 3 * (p1.x - p0.x),
				bX = 3 * (p2.x - p1.x) - cX,
				aX = p3.x - p0.x - cX - bX;

			var cY = 3 * (p1.y - p0.y),
				bY = 3 * (p2.y - p1.y) - cY,
				aY = p3.y - p0.y - cY - bY;

			var x = (aX * Math.pow(t, 3)) + (bX * Math.pow(t, 2)) + (cX * t) + p0.x;
			var y = (aY * Math.pow(t, 3)) + (bY * Math.pow(t, 2)) + (cY * t) + p0.y;

			return new IntPoint2D(Std.int(x), Std.int(y));
		}

		var p0 = IntPoint2D.fromPoint2D(line.start);
		var p3 = IntPoint2D.fromPoint2D(line.end);
		var p1 = IntPoint2D.fromPoint2D(control1);
		var p2 = IntPoint2D.fromPoint2D(control2);
		var i = 0.;
		var step = 1 / accuracy;
		while (i <= 1) {
			var p = inline bezier(i, p0, p1, p2, p3);
			if (hasPixel(p.x, p.y)) {
				setPixel(p.x, p.y, color);
			}
			i += step;
		}
		if (hasPixel(p0.x, p0.y)) setPixel(p0.x, p0.y, color);
		if (hasPixel(p3.x, p3.y)) setPixel(p3.x, p3.y, color);
	}

	/**
		Draws text into this image, clipped to its bounds and active view.

		Pass a font from `Font.fromBytes()` in `options.font` to draw on any
		target. Load the desired weight and style as a separate face. On browser
		pages, omitting the font uses the browser's text engine.

		![Portable rendering of Latin ligatures, Arabic and Hebrew, and a bold italic face](https://spacebubble.io/vision/docs/portable-drawText.png)

		@param x The left edge of each line, or the right edge for right-to-left text
		@param y The top of the first line
		@param text The text to draw, with optional line breaks
		@param options Optional font, direction, color, and line spacing
		@throws TextDrawingError If the options are invalid or a portable font is required
	**/
	public function drawText(x:Int, y:Int, text:String, ?options:TextOptions):Void {
		if (text.length == 0 || width == 0 || height == 0) return;
		ImageBackend.drawText(cast this, x, y, text, options == null ? {} : options);
	}

	/**
	 	Fills a circle with the given color:

		- The center of the circle is at (X, Y)
		- The radius of the circle is r
		- Anti-aliasing will not be used.

		@param x The x coordinate of the center of the circle.
		@param y The y coordinate of the center of the circle.
		@param r The radius of the circle.
		@param color The color to draw the circle with.
	**/
	public inline function fillCircle(X:Int, Y:Int, r:Int, color:Color) {
		var points:Array<IntPoint2D> = [];
		var x = -r, y = 0, err = 2 - 2 * r;
		do {
			points.push(new IntPoint2D(X + x, Y - y));
			points.push(new IntPoint2D(X - x, Y + y));
			points.push(new IntPoint2D(X - y, Y - x));
			points.push(new IntPoint2D(X + y, Y + x));
			r = err;
			if (r <= y) {
				err += ++y * 2 + 1;
			}
			if (r > x || err > y) {
				err += ++x * 2 + 1;
			}
		} while (x < 0);

		var values:Array<Array<Int>> = [];
		for (p in points) {
			if (values[p.x] == null) values[p.x] = [];
			values[p.x].push(p.y);
		}

		for (y in 0...values.length) {
			if (values[y] == null) continue;
			var min:Int = values[y].min();
			var max:Int = values[y].max();
			for (i in min...max + 1) setPixel(i, y, color);
		}
	}

	/**
		Draws a circle of the given color:

		- The center of the circle is at (X, Y)
		- The radius of the circle is r
		- Anti-aliasing will not be used.

		@param x The x coordinate of the center of the circle.
		@param y The y coordinate of the center of the circle.
		@param r The radius of the circle.
		@param color The color to draw the circle with.
	**/
	public inline function drawCircle(X:Int, Y:Int, r:Int, color:Color) {
		var x = -r, y = 0, err = 2 - 2 * r;
		do {
			setPixel(X + x, Y - y, color);
			setPixel(X - x, Y + y, color);
			setPixel(X - y, Y - x, color);
			setPixel(X + y, Y + x, color);
			r = err;
			if (r <= y) {
				err += ++y * 2 + 1;
			}
			if (r > x || err > y) {
				err += ++x * 2 + 1;
			}
		} while (x < 0);
	}

	/**
		Fills an ellipse with the given color without anti-aliasing.

		@param centerX The x coordinate of the center of the ellipse.
		@param centerY The y coordinate of the center of the ellipse.
		@param radiusX The horizontal radius of the ellipse.
		@param radiusY The vertical radius of the ellipse.
		@param color The color to fill the ellipse with.
	**/
	public inline function fillEllipse(centerX:Int, centerY:Int, radiusX:Int, radiusY:Int, color:Color) {
		var perimeter = Math.PI * (3 * (radiusX + radiusY) - Math.sqrt((3 * radiusX + radiusY) * (radiusX + 3 * radiusY)));
		var step = Math.PI * 2 / perimeter;
		var rads = 0.;

		var previousX = -1, previousY = -1;

		while (rads <= Math.PI * 2) {
			var x = centerX + (Math.cos(rads) * radiusX).round();
			drawLine(x, centerY - (Math.sin(rads) * radiusY).round(), x, centerY + (Math.sin(rads) * radiusY).round(), color);
			rads += step;
		}
		// 2 Passes of same lines to resolve empyt lines forming.
	}

	/**
		Draws an ellipse of the given color:

		- The center of the ellipse is at (X, Y)
		- The radius of the ellipse is determined at each angle using `cos(angle) * radiusX + sin(angle) * radiusY`
		- Anti-aliasing will not be used.  


		@param centerX The x coordinate of the center of the ellipse.
		@param centerY The y coordinate of the center of the ellipse.
		@param radiusX The x radius of the ellipse.
		@param radiusY The y radius of the ellipse.
		@param color The color to draw the ellipse with.
	**/
	public inline function drawEllipse(centerX:Int, centerY:Int, radiusX:Int, radiusY:Int, color:Color) {
		var perimeter = Math.PI * (3 * (radiusX + radiusY) - Math.sqrt((3 * radiusX + radiusY) * (radiusX + 3 * radiusY)));
		var step = Math.PI * 2 / perimeter;
		var rads = 0.;

		var previousX = -1, previousY = -1;
		while (rads <= Math.PI * 2) {
			var x = Math.cos(rads) * radiusX + centerX;
			var y = Math.sin(rads) * radiusY + centerY;
			if (previousX != -1 && Math.sqrt(Math.pow(previousX - x, 2) + Math.pow(previousY - y, 2)) > 1) {
				drawLine(previousX, previousY, x.round(), y.round(), color);
			} else {
				setPixel(x.round(), y.round(), color);
			}
			
			previousX = x.round();
			previousY = y.round();

			rads += step;
		}
	}

	/**
		Fills the four-connected region matching the color at `position`.
		Writes are clipped to the active image view.

		@param position The position to start filling at.
		@param color The color to fill with.
	**/
	public function fillColor(position:IntPoint2D, color:Color):Void {
		#if vision_quiet
		if (!hasPixel(position.x, position.y)) return;
		#end
		final original = getPixel(position.x, position.y);
		if (original != color) floodFill(position, color, pixel -> pixel == original);
	}

	/**
		Fills the four-connected region starting at `position` and stops at
		pixels of `borderColor` and the image edges. Writes are clipped to the active image view.

		@param position The position to start filling at.
		@param color The color to fill with.
		@param borderColor The color that bounds the fill.
	**/
	public function fillUntilColor(position:IntPoint2D, color:Color, borderColor:Color):Void {
		if (hasPixel(position.x, position.y)) floodFill(position, color, pixel -> pixel != borderColor);
	}

	function floodFill(position:IntPoint2D, color:Color, shouldFill:Color->Bool):Void {
		final imageWidth = width;
		final pixelCount = imageWidth * height;
		final visited = new ByteArray(pixelCount);
		final pending = [position.y * imageWidth + position.x];

		while (pending.length > 0) {
			final index:Int = pending.pop();
			if (visited[index] != 0) continue;
			visited[index] = 1;

			final x = index % imageWidth;
			final y = Std.int(index / imageWidth);
			if (!shouldFill(getUnsafePixel(x, y))) continue;
			setPixel(x, y, color);

			if (x > 0) pending.push(index - 1);
			if (x + 1 < imageWidth) pending.push(index + 1);
			if (index >= imageWidth) pending.push(index - imageWidth);
			if (index + imageWidth < pixelCount) pending.push(index + imageWidth);
		}
	}

	/**
		Clones this image.

		Useful if you want to operate on `this` image, without modifying it:

			var blurred = Vision.gaussianBlur(image.clone());
	**/
	public function clone():Image {
		if (this == null) {
			trace("Warning: Cloning a null image");
		}
		return cast this.copy();
	}

	//--------------------------------------------------------------------------
	// General Manipulation
	//--------------------------------------------------------------------------

	public inline function mirror():Image {
		var inter = clone();
		(cast this : Image).forEachPixelInView((x, y, color) -> {
			setUnsafePixel(x, y, inter.getUnsafePixel(inter.width - x - 1, y));
		});
		return cast this;
	}

	public inline function flip():Image {
		var inter = clone();
		(cast this : Image).forEachPixelInView((x, y, color) -> {
			setUnsafePixel(x, y, inter.getUnsafePixel(x, inter.height - y - 1));
		});
		return cast this;
	}

	/**
		Stamps the given image onto this image at (`X`, `Y`).

		@param X The x coordinate of the top-left corner of the stamped image.
		@param Y The y coordinate of the top-left corner of the stamped image.
		@param image The image to stamp. Alpha values are respected.
		@return This image after stamping.
	**/
	public inline function stamp(X:Int, Y:Int, image:Image):Image {
		for (x in X...X + image.width) {
			for (y in Y...Y + image.height) {
				paintPixel(x, y, image.getUnsafePixel(x - X, y - Y));
			}
		}
		return cast this;
	}

	

	/**
		Resizes the image according to `algorithm`, to `newWidth` by `newHeight`.

		@param newWidth The width to resize to. if assigned to `-1`, the image resizes to the given `newHeight`, and keeps the aspect-ratio of the original image.
		@param newHeight The height to resize to. if assigned to `-1`, the image resizes to the given `newWidth`, and keeps the aspect-ratio of the original image.
		@param algorithm Which algorithm to use. You can use the algorithms available in `ImageResizeAlgorithm`. If no algorithm is specified, uses `ImageTools.defaultResizeAlgorithm`.
		@return this image, after resizing.
	**/
	public inline function resize(newWidth:Int = -1, newHeight:Int = -1, ?algorithm:ImageResizeAlgorithm):Image {
		if (newWidth == -1 && newHeight == -1) return cast this;
		if (newWidth == -1) {
			newWidth = Std.int(((newHeight / height) * width));
		} else if (newHeight == -1) {
			newHeight = Std.int(((newWidth / width) * height));
		} 
		if (algorithm == null)
			algorithm = ImageTools.defaultResizeAlgorithm;
		final selection = getView();
		final oldWidth = width, oldHeight = height;
		switch algorithm {
			case BilinearInterpolation:
				this = cast Bilinear.interpolate(cast this, newWidth, newHeight);
			case BicubicInterpolation:
				this = cast Bicubic.interpolate(cast this, newWidth, newHeight);
			case CatmullRomInterpolation:
				this = cast CatmullRom.interpolate(cast this, newWidth, newHeight);
			case MitchellNetravaliInterpolation:
				this = cast MitchellNetravali.interpolate(cast this, newWidth, newHeight);
			case LanczosInterpolation:
				this = cast Lanczos.interpolate(cast this, newWidth, newHeight);
			case NearestNeighbor:
				{
					var image = new Image(newWidth, newHeight);
					var xMultiplier = width / image.width;
					var yMultiplier = height / image.height;
					image.forEachPixel((x, y, color) -> {
						var color = getPixel(MathTools.floor(x * xMultiplier), MathTools.floor(y * yMultiplier));
						image.setPixel(x, y, color);
					});
					this = cast image;
				}
		}

		setView(selection == null ? null : selection.scale(oldWidth == 0 ? 0 : width / oldWidth, oldHeight == 0 ? 0 : height / oldHeight));
		return cast this;
	}

	/**
		Rotates this image's pixel by `angle` degrees\radians.  
		Notice - rotating an image and then re-rotating to the image's previous state won't bring you exactly the same image.

		@param angle The angle to rotate by.
		@param degrees if `true`, `angle` is in degrees. Otherwise, `angle` is in radians.
		@param expandImageBounds Whether to expand the image's bounds to fit the rotated image. Default is `true`.
	**/
	public inline function rotate(angle:Float, ?degrees:Bool = true, expandImageBounds:Bool = true):Image {
		final center = new Point2D(width / 2, height / 2);
		final radians = if (degrees) angle.degreesToRadians() else angle;

		// Calculate the dimensions of the rotated image
        var sinTheta:Float = Math.sin(angle);
        var cosTheta:Float = Math.cos(angle);
        var newWidth:Int = if (expandImageBounds) Math.ceil(Math.abs(width * cosTheta) + Math.abs(height * sinTheta)) else width;
        var newHeight:Int = if (expandImageBounds) Math.ceil(Math.abs(width * sinTheta) + Math.abs(height * cosTheta)) else height;

        // Create a new image with black background
        var rotatedImage:Image = new Image(newWidth, newHeight);

        // Calculate the center of the new image
        var centerX:Float = newWidth / 2;
        var centerY:Float = newHeight / 2;

        // Calculate the center of the original image
        var originalCenterX:Float = width / 2;
        var originalCenterY:Float = height / 2;

        // Iterate over each pixel of the rotated image
        for (x in 0...rotatedImage.width) {
            for (y in 0...rotatedImage.height) {
                // Calculate the coordinates in the original image
                var rotatedX:Float = cosTheta * (x - centerX) + sinTheta * (y - centerY) + originalCenterX;
                var rotatedY:Float = -sinTheta * (x - centerX) + cosTheta * (y - centerY) + originalCenterY;

                // Check if the calculated coordinates are within the bounds of the original image
                if (rotatedX >= 0 && rotatedX < width && rotatedY >= 0 && rotatedY < height) {
                    // Get the pixel value from the original image and set it in the rotated image
                    var pixelValue = getFloatingPixel(rotatedX, rotatedY);
                    rotatedImage.setPixel(x, y, pixelValue);
                }
            }
        }

		this = cast rotatedImage;
		return cast this;
	}


	//--------------------------------------------------------------------------
	// Image View
	//--------------------------------------------------------------------------

	/**
		Reports whether a non-null view is installed on this image.
		An explicit empty view returns true even though it permits no pixel writes.
		An explicit full-size rectangle also returns true. This checks presence of
		selection state, not whether the selection differs from the whole image.
	**/
	public inline function hasView():Bool return this.hasView();

	/**
		Installs a shared selection for subsequent selection-aware writes.
		Does not crop pixels, alter dimensions, or reset the image coordinate origin.
		The view is retained by reference: later edits affect this image and any other
		images sharing it. Pass `view.snapshot()` to isolate the selection from edits.
		Bounds outside the image are clipped during operations. Reads still access
		the whole image; filters may sample outside the selected destination pixels.

		@param view Selection in image coordinates. Null selects the whole image;
		an explicit view with zero width or height selects nothing.
		@return This image for chaining.
		@see ImageView
	**/
	public inline function setView(view:Null<ImageView>):Image {
		this.setView(view);
		return cast this;
	}

	/**
		Returns the installed selection object, or null when the whole image is selected.
		The returned view is the live shared object, not a copy. Mutating it changes
		this image's selection for subsequent operations. Use `snapshot()` on a
		non-null result to obtain independent selection state.
	**/
	public inline function getView():Null<ImageView> return this.getView();

	/**
		Removes the installed view, permitting writes throughout the image.
		Equivalent to `setView(null)`. Does not modify pixels or mutate the detached
		view object, which may still be referenced by other images or compositions.
		Already opened acceleration batches retain their own frozen selection.

		@return This image for chaining.
	**/
	public inline function removeView():Image {
		this.removeView();
		return cast this;
	}

	/**
		Replaces this image's view with an independent snapshot of another image's view.
		Copies selection state only, not pixels or dimensions. Coordinates are preserved
		without scaling or translation; operations clip them to this image's bounds.
		Later edits to the source selection do not affect this copy. Procedural views
		are evaluated synchronously into masks while taking the snapshot.

		@param from Image whose current selection is copied. If it has no view,
		this image's view is removed as well.
		@return This image for chaining.
	**/
	public inline function copyViewFrom(from:Image):Image {
		this.copyViewFrom(from.backend());
		return cast this;
	}

	/**
		Tests whether a pixel is both inside this image and inside a selection.
		Uses the image-clipped cached membership of the selection, including cached
		procedural predicates. Call `ImageView.invalidate()` after changing state
		captured by a predicate before querying again.

		@param x Image-space column; coordinates outside this image return false.
		@param y Image-space row; coordinates outside this image return false.
		@param view Optional selection override. Omitted or null uses the current
		view; it does not bypass an installed view. Without either view, every
		in-bounds pixel returns true.
		@return True if both image bounds and selection permit the pixel.
	**/
	public inline function hasPixelInView(x:Int, y:Int, ?view:ImageView):Bool {
		if (!hasPixel(x, y)) return false;
		final selection = view == null ? this.getView() : view;
		return selection == null || selection.compile(width, height).contains(x, y);
	}

	//--------------------------------------------------------------------------
	// Framework-specific methods
	//--------------------------------------------------------------------------
	#if flixel
	@:to public function toFlxSprite():flixel.FlxSprite {
		return ImageIO.to.framework.flixel.flxsprite(cast this);
	}

	@:from public static function fromFlxSprite(sprite:flixel.FlxSprite):Image {
		return ImageIO.from.framework.flixel.flxsprite(sprite);
	}
	#end

	#if (openfl || flash)
	@:to public function toBitmapData():flash.display.BitmapData {
		return (#if flash ImageIO.to.framework.flash #else ImageIO.to.framework.openfl #end).bitmapdata(cast this);
	}

	@:from public static function fromBitmapData(bitmapData:flash.display.BitmapData):Image {
		return (#if flash ImageIO.from.framework.flash #else ImageIO.from.framework.openfl #end).bitmapdata(bitmapData);
	}

	@:to public function toShape():flash.display.Shape {
		return (#if flash ImageIO.to.framework.flash #else ImageIO.to.framework.openfl #end).shape(cast this);
	}

	@:from public static function fromShape(shape:flash.display.Shape):Image {
		return (#if flash ImageIO.from.framework.flash #else ImageIO.from.framework.openfl #end).shape(shape);
	}

	@:to public function toSprite():flash.display.Sprite {
		return (#if flash ImageIO.to.framework.flash #else ImageIO.to.framework.openfl #end).sprite(cast this);
	}

	@:from public static function fromSprite(sprite:flash.display.Sprite):Image {
		return (#if flash ImageIO.from.framework.flash #else ImageIO.from.framework.openfl #end).sprite(sprite);
	}
	#end

	#if lime
	@:to public function toLimeImage():lime.graphics.Image {
		return ImageIO.to.framework.lime.image(cast this);
	}

	@:from public static function fromLimeImage(image:lime.graphics.Image):Image {
		return ImageIO.from.framework.lime.image(image);
	}
	#end

	#if kha
	@:from public static function fromKhaImage(image:kha.Image):Image {
		return ImageIO.from.framework.kha.image(image);
	}
	#end

	#if heaps
    @:from public static function fromHeapsPixels(pixels:hxd.Pixels):Image {
        return ImageIO.from.framework.heaps.pixels(pixels);
    }
    @:to public function toHeapsPixels():hxd.Pixels {
        return ImageIO.to.framework.heaps.pixels(cast this);
    }
    #end
	
	#if js
	@:from public static function fromJsCanvas(canvas:js.html.CanvasElement):Image {
        return ImageIO.from.framework.js.canvas(canvas);
    }
    @:to public function toJsCanvas():js.html.CanvasElement {
        return ImageIO.to.framework.js.canvas(cast this);
    }
	@:from public static function fromJsImage(image:js.html.ImageElement):Image {
		return ImageIO.from.framework.js.image(image);
    }
	@:to public function toJsImage():js.html.ImageElement {
		return ImageIO.to.framework.js.image(cast this);
    }
	#end

	#if haxeui_core
	@:from public static function fromHaxeUIImage(image:haxe.ui.components.Image):Image {
		return ImageIO.from.framework.haxeui.image(image);
	}

	@:to public function toHaxeUIImage():haxe.ui.components.Image {
		return ImageIO.to.framework.haxeui.image(cast this);
	}

	@:from public static function fromHaxeUIImageData(image:haxe.ui.backend.ImageData):Image {
		return ImageIO.from.framework.haxeui.imagedata(image);
	}

	@:to public function toHaxeUIImageData():haxe.ui.backend.ImageData {
		return ImageIO.to.framework.haxeui.imagedata(cast this);
	}
	#end

	//--------------------------------------------------------------------------
	// Other From/Tos
	//--------------------------------------------------------------------------

	/**
		Takes a 2D array of colors, and returns an image `array[0].length` pixels wide and `array.length` pixels tall.

		The array is not altered.

		@param array the 2-dimensional color array. Make sure `array[0]`'s length is your desired image width.
		@return a new `Image`
	**/
	@:from public static inline function from2DArray(array:Array<Array<Color>>):Image {
		return ImageIO.from.colorRows(array);
	}

	/**
		Returns a new, 2-dimensional array, with each cell containing the pixel on the image at it's indices (`array[y][x]` = `image.getPixel(x, y)`)
		@return a 2D array of colors.
	**/
	@:to public inline function to2DArray():Array<Array<Color>> {
		return ImageIO.to.colorRows(cast this);
	}

	@:to public inline function toArray():Array<Color> {
		return ImageIO.to.colors(cast this);
	}
	/**
		Takes a `ByteArray`/`haxe.io.Bytes` instance and some stats, and returns a new image instance
		that correctly represents the colors inside `bytes` at the given size
		@param bytes The byte array to be used. **Make it's color format is `ARGB`.** if it isn't, use `PixelFormat.convertPixelFormat(bytes, fromFormat, ARGB)`
		@param width The width of the returned image.
		@param height Optional, the height of the returned image. determined automatically, can be overridden by setting this parameter
	**/
	public static inline function loadFromBytes(bytes:ByteArray, width:Int, ?height:Int):Image {
		return ImageIO.from.bytes.argb(bytes, width, height);
	}

	/**
		Returns a `ByteArray` of format `ARGB` of the pixels of this image.
		@return A new `ByteArray`
	**/
	@:to overload public extern inline function exportToBytes():ByteArray {
		return ImageIO.to.bytes.pixels(cast this);
	}

	/**
		Returns a `ByteArray` of format `colorFormat` of the pixels of this image.
		@param colorFormat The wanted color format of the returned `ByteArray`.
		@return A new `ByteArray`
	**/
	overload public extern inline function exportToBytes(?colorFormat:PixelFormat = ARGB):ByteArray {
		return ImageIO.to.bytes.pixels(cast this, colorFormat);
	}

	//--------------------------------------------------------------------------
	// Operators
	//--------------------------------------------------------------------------
	@:op(A | B) static inline function image_or_image(lhs:Image, rhs:Image):Image {
		lhs.forEachPixelInView((x, y, color) -> {
			lhs.setUnsafePixel(x, y, color | rhs.getUnsafePixel(x, y));
		});
		return lhs;
	}

	@:op(A ^ B) static inline function image_xor_image(lhs:Image, rhs:Image):Image {
		lhs.forEachPixelInView((x, y, color) -> {
			lhs.setUnsafePixel(x, y, color ^ rhs.getUnsafePixel(x, y));
		});
		return lhs;
	}

	@:op(A & B) static inline function image_and_image(lhs:Image, rhs:Image):Image {
		lhs.forEachPixelInView((x, y, color) -> {
			lhs.setUnsafePixel(x, y, color & rhs.getUnsafePixel(x, y));
		});
		return lhs;
	}
}
