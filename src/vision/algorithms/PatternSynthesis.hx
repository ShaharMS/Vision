package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import vision.native.portable.CpuImage;
import vision.exceptions.PatternSynthesisError;

/**
	A distinct sample patch, its four overlap keys, and the number of times it occurs.
**/
private typedef Pattern = {
	final pixels:Array<Color>;
	final edges:Array<String>;
	var frequency:Int;
}

/**
	Generates a larger image from overlapping square patterns learned from a sample.
	Neighboring placements must agree throughout their shared strip of pixels.
	The solver repeatedly chooses an uncertain location, samples a compatible pattern
	by frequency, and removes conflicting options from nearby locations. If a
	location loses allPatternIndices options, the solver restarts from a fresh grid.
**/
class PatternSynthesis {
	static final offsets = [[1, 0], [0, 1], [-1, 0], [0, -1]];

	/**
		Returns a new output raster. Pattern size must fit both images, and attempts limits how many fresh solves may run. Raises PatternSynthesisError on invalid dimensions, excessive candidate storage, or exhausted attempts.
	**/
	public static function synthesize(sample:Image, width:Int, height:Int, patternSize:Int = 2, attempts:Int = 8):Image {
		if (patternSize < 1 || attempts < 1 || patternSize > sample.width || patternSize > sample.height
			|| patternSize > width || patternSize > height)
			throw new PatternSynthesisError("The sample and output must fit the pattern, and attempts must be positive.");

		if (!CpuImage.canStorePixels(width * 1.0 * height))
			throw new PatternSynthesisError("The output image is too large.");

		final patterns = learn(sample, patternSize);
		final columns = width - patternSize + 1;
		final rows = height - patternSize + 1;
		if (columns * 1.0 * rows * patterns.length > 8000000)
			throw new PatternSynthesisError("Too many pattern candidates for the output dimensions.");

		for (_ in 0...attempts) {
			final domains = solve(patterns, columns, rows);
			if (domains == null) continue;
			final result = new Image(width, height);
			for (y in 0...rows)
				for (x in 0...columns) {
					final pixels = patterns[domains[y * columns + x][0]].pixels;
					final patchWidth = x == columns - 1 ? patternSize : 1;
					final patchHeight = y == rows - 1 ? patternSize : 1;
					for (rowOffset in 0...patchHeight)
						for (columnOffset in 0...patchWidth)
							result.setUnsafePixel(x + columnOffset, y + rowOffset, pixels[rowOffset * patternSize + columnOffset]);
				}
			return result;
		}
		throw new PatternSynthesisError("Pattern constraints could not be satisfied in the requested attempts.");
	}

	/**
		Collects distinct square patches, counts repeated occurrences, and records matching keys for their four overlap strips.
	**/
	static function learn(sample:Image, size:Int):Array<Pattern> {
		final patterns = [];
		final byPixels = new Map<String, Pattern>();
		for (y in 0...(sample.height - size + 1))
			for (x in 0...(sample.width - size + 1)) {
				final pixels = [];
				for (rowOffset in 0...size)
					for (columnOffset in 0...size)
						pixels.push(sample.getUnsafePixel(x + columnOffset, y + rowOffset));
				final key = pixels.join(",");
				final known = byPixels.get(key);
				if (known != null) {
					known.frequency++;
					continue;
				}
				final edges = [[], [], [], []];
				for (rowOffset in 0...size)
					for (columnOffset in 0...size) {
						final color = pixels[rowOffset * size + columnOffset];
						if (columnOffset > 0) edges[0].push(color);
						if (rowOffset > 0) edges[1].push(color);
						if (columnOffset < size - 1) edges[2].push(color);
						if (rowOffset < size - 1) edges[3].push(color);
					}
				final pattern:Pattern = {pixels: pixels, edges: [for (edge in edges) edge.join(",")], frequency: 1};
				patterns.push(pattern);
				byPixels.set(key, pattern);
			}
		return patterns;
	}

	/**
		Tracks the possible patterns at each output position. Chooses the smallest weighted entropy, collapses that position by frequency, and propagates the consequences. Returns null on contradiction.
	**/
	static function solve(patterns:Array<Pattern>, width:Int, height:Int):Null<Array<Array<Int>>> {
		final allPatternIndices = [for (i in 0...patterns.length) i];
		final domains = [for (_ in 0...width * height) allPatternIndices];
		final initial = [for (i in 0...domains.length) i];
		if (!propagate(patterns, domains, width, height, initial)) return null;

		while (true) {
			var cell = -1;
			var minimum = Math.POSITIVE_INFINITY;
			for (i in 0...domains.length) {
				final domain = domains[i];
				if (domain.length < 2) continue;
				var total = 0.0;
				var weightedLog = 0.0;
				for (patternIndex in domain) {
					final weight = patterns[patternIndex].frequency;
					total += weight;
					weightedLog += weight * Math.log(weight);
				}
				final entropy = Math.log(total) - weightedLog / total + Math.random() * 1e-8;
				if (entropy < minimum) {
					minimum = entropy;
					cell = i;
				}
			}
			if (cell < 0) return domains;
			final domain = domains[cell];
			var total = 0.0;
			for (patternIndex in domain) total += patterns[patternIndex].frequency;
			var patternDraw = Math.random() * total;
			for (patternIndex in domain) {
				patternDraw -= patterns[patternIndex].frequency;
				if (patternDraw < 0) {
					domains[cell] = [patternIndex];
					break;
				}
			}
			if (!propagate(patterns, domains, width, height, [cell])) return null;
		}
	}

	/**
		Rechecks neighbors of changed positions until no more candidates can be removed. Returns false if any position has no compatible pattern.
	**/
	static function propagate(patterns:Array<Pattern>, domains:Array<Array<Int>>, width:Int, height:Int, pending:Array<Int>):Bool {
		while (pending.length > 0) {
			final cell = pending.pop();
			final x = cell % width;
			final y = Std.int(cell / width);
			for (direction in 0...4) {
				final neighborX = x + offsets[direction][0];
				final neighborY = y + offsets[direction][1];
				if (neighborX < 0 || neighborY < 0 || neighborX >= width || neighborY >= height) continue;
				final neighbor = neighborY * width + neighborX;
				final supports = new Map<String, Bool>();
				for (patternIndex in domains[cell]) supports.set(patterns[patternIndex].edges[direction], true);
				final opposite = (direction + 2) % 4;
				final previous = domains[neighbor];
				final next = [for (patternIndex in previous) if (supports.exists(patterns[patternIndex].edges[opposite])) patternIndex];
				if (next.length == 0) return false;
				if (next.length == previous.length) continue;
				domains[neighbor] = next;
				pending.push(neighbor);
			}
		}
		return true;
	}
}
