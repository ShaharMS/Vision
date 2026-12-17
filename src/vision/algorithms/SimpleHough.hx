package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import vision.ds.Ray2D;
import vision.ds.specifics.HoughLineOptions;

/**
	Convenience wrappers for Hough line detection and drawing. Detection uses
	the shared accumulator, where image points vote for compatible lines. Drawing
	converts the resulting line parameters to visible marks on the supplied image.
**/
class SimpleHough {

    /**
        Returns Hough lines using the supplied voting and peak-selection options.
    **/
    public static function detectParameterLines(image:Image, ?options:HoughLineOptions):Array<Ray2D> {
        return Hough.detectLines(image, options);
    }

    /**
        Clips each line to the image rectangle and draws the visible segment in cyan. Returns the modified input.
    **/
    public static function mapParameterLines(image:Image, lines:Array<Ray2D>):Image {
        for (line in lines) {
            var clipped = line.toLine2D(image.width, image.height);
            if (clipped != null) image.drawLine2D(clipped, Color.CYAN);
        }
        return image;
    }
    
    /**
        Detects Hough lines with the requested minimum vote threshold and otherwise default options.
    **/
    public static function detectLines(image:Image, threshold:Int):Array<Ray2D> {
        var options = new HoughLineOptions();
        options.voteThreshold = threshold;
        return Hough.detectLines(image, options);
    }

    /**
        Draws each supplied ray in cyan and returns the modified input image.
    **/
    public static function mapLines(image:Image, rays:Array<Ray2D>):Image {
        for (ray in rays) {
            image.drawRay2D(ray, Color.CYAN);
        }

        return image;
    }
}
