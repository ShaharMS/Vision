package vision.algorithms;

import haxe.Int64;
import vision.ds.Matrix2D;
import vision.ds.ByteArray;
import vision.ds.Image;

using vision.tools.MathTools;

/**
	Builds compact representations for comparing images. Reducing a raster
	to grayscale and a fixed spatial size removes some differences in resolution
	and color. The perceptual variant also keeps only low-frequency information,
	which describes broad changes in brightness across the image.
**/
class ImageHashing {
    
    /**
        Resizes to a square whose side is floor(sqrt(hashByteSize / 4)), converts
        pixels to grayscale, and exports the resized image. The byte-size argument sets
        the target raster size. The returned representation includes the image encoding,
        and this method does not compare individual pixels against an average intensity.
    **/
    public static function ahash(image:Image, hashByteSize:Int = 16):ByteArray {
        var clone = image.clone();
        var length = Math.floor(Math.sqrt(hashByteSize / 4));

        // Resize
        if (clone.width != length || clone.height != length) {
            clone.resize(length, length, BilinearInterpolation);
        }

        // Grayscale
        for (x in 0...length) {
            for (y in 0...length) {
                var color = clone.getUnsafePixel(x, y);
                clone.setUnsafePixel(x, y, color.grayscale());
            }
        }

        return clone.exportToBytes();
    }

    /**
        Resizes to 32 × 32 and computes a two-dimensional discrete cosine transform.
        Each cosine basis describes a rate of brightness variation along one axis. Keep
        the lowest 8 × 8 frequencies, including the constant coefficient, and set one
        bit per coefficient that exceeds their mean. Returns the packed 64-bit hash.
    **/
    public static function phash(image:Image):ByteArray {
        var clone = image.clone();

        clone.resize(32, 32);
        
        // Grayscale
        for (x in 0...32) {
            for (y in 0...32) {
                var color = clone.getUnsafePixel(x, y);
                clone.setUnsafePixel(x, y, color.grayscale());
            }
        }

        var frequencyCoefficients = new Matrix2D(32, 32);

        var horizontalNormalization, verticalNormalization, weightedIntensity, sum;

        for (i in 0...32) {
            for (j in 0...32) {
                horizontalNormalization = i == 0 ? 1 / 32.sqrt() : 2.sqrt() / 32.sqrt();
                verticalNormalization = j == 0 ? 1 / 32.sqrt() : 2.sqrt() / 32.sqrt();
                sum = 0.;

                for (k in 0...32) {
                    for (l in 0...32) {
                        weightedIntensity = clone.getUnsafePixel(k, l).red *
                            Math.cos((2 * k + 1) * i * Math.PI / (2 * 32)) * 
                            Math.cos((2 * l + 1) * j * Math.PI / (2 * 32));
                        sum += weightedIntensity;
                    }
                }

                frequencyCoefficients.set(i, j, horizontalNormalization * verticalNormalization * sum);
            }
        }

        var lowFrequencies = frequencyCoefficients.getSubMatrix(0, 0, 8, 8);
        var average = lowFrequencies.getAverage();

        // Construct the hash - each cell with its value above the
        // Average is assigned 1, whiel below is 0.
        var hash = Int64.make(0, 0);
        for (index in 0...lowFrequencies.underlying.length) {
            var item = lowFrequencies.underlying.inner[index];
            var bit = Int64.make(0, item > average ? 1 : 0);
            hash = Int64.or(hash, Int64.shl(bit, index));
        }

        return ByteArray.from(hash);
    }
}