package vision.formats._internal.images.webp;

// Adapted from golang.org/x/image/vp8, copyright The Go Authors. See VP8-LICENSE.

import haxe.io.Bytes;
import vision.ds.ByteArray;
import vision.ds.Color;
import vision.ds.Image;

/** Prediction modes and nonzero-coefficient context shared with neighboring blocks. **/
private typedef Vp8Block = {pred:Array<Int>, nzMask:Int, nzY16:Int};
/** Separate DC and AC quantization scales for VP8’s three coefficient groups. **/
private typedef Vp8Quant = {y1:Array<Int>, y2:Array<Int>, uv:Array<Int>};
/** Boundary strength, flatness thresholds, and whether to filter internal edges. **/
private typedef Vp8Filter = {level:Int, interiorLimit:Int, varianceThreshold:Int, inner:Bool};

/**
	Reconstructs the VP8 key frames embedded in lossy WebP.
	The frame header selects probability tables, quantization and filtering.
	For each macroblock, predict its pixels from reconstructed neighbors,
	decode and rescale the residual coefficients, and add the inverse-transformed
	corrections. After filtering block boundaries, interpolate the half-resolution
	chroma planes and convert luma and chroma to RGBA.
**/
@:noCompletion
class Vp8Decoder {
	static inline final uniformProbability = 128;
	static inline final segmentCount = 4;
	static inline final planeY1WithY2 = 0;
	static inline final planeY2 = 1;
	static inline final planeUV = 2;
	static inline final planeY1SansY2 = 3;
	static inline final bCoeffBase = 256;
	static inline final rCoeffBase = 320;
	static inline final whtCoeffBase = 384;
	static inline final ybrBX = 8;
	static inline final ybrBY = 18;
	static inline final ybrRX = 24;
	static inline final ybrRY = 18;
	static inline final predDC = 0;
	static inline final predTM = 1;
	static inline final predVE = 2;
	static inline final predHE = 3;
	static inline final predRD = 4;
	static inline final predVR = 5;
	static inline final predLD = 6;
	static inline final predVL = 7;
	static inline final predHD = 8;
	static inline final predHU = 9;

	public final width:Int;
	public final height:Int;
	final macroblockColumns:Int;
	final macroblockRows:Int;
	final lumaStride:Int;
	final chromaStride:Int;
	final luma:ByteArray;
	final blueChromaPlane:ByteArray;
	final redChromaPlane:ByteArray;
	final headerPartition:Vp8Partition;
	final coefficientPartitions:Array<Vp8Partition>;
	final coefficientPartitionCount:Int;
	final quant:Array<Vp8Quant> = [];
	final tokenProb = [for (plane in Vp8Tables.defaultTokenProb)
		[for (band in plane) [for (context in band) context.copy()]]];
	final aboveMacroblocks:Array<Vp8Block>;
	var leftMacroblock:Vp8Block;
	final lumaSubblockModes = [for (_ in 0...4) [0, 0, 0, 0]];
	final coefficients = [for (_ in 0...400) 0];
	// Luma occupies rows 1 through 16 at x=8. Chroma occupies rows 18
	// through 25 at x=8 and x=24. Adjacent cells hold predictor borders.
	final predictionWorkspace = [for (_ in 0...26) [for (_ in 0...32) 0]];
	var segment = 0;
	var predY16 = 0;
	var predC8 = 0;
	var usePredY16 = false;
	var constantCoefficientMask = 0;
	var residualCoefficientMask = 0;
	var useSkipProb = false;
	var skipProb = 0;
	final segmentHeader = {
		useSegment: false, updateMap: false, relativeDelta: true,
		quantizer: [0, 0, 0, 0], filterStrength: [0, 0, 0, 0], prob: [255, 255, 255]
	};
	final filterHeader = {
		simple: false, level: 0, sharpness: 0, useLFDelta: false, refLFDelta: [0, 0, 0, 0], modeLFDelta: [0, 0, 0, 0]
	};
	final filterParams:Array<Array<Vp8Filter>> = [for (_ in 0...4)
		[for (mode in 0...2) {level: 0, interiorLimit: 0, varianceThreshold: 0, inner: mode != 0}]];
	final macroblockFilterSettings:Array<Vp8Filter> = [];

	/**
		Validates the key-frame header, establishes bounded arithmetic partitions, and initializes reconstruction state.
	**/
	public function new(input:ByteArray) {
		if (input.length < 11 || (input[0] & 1) != 0 || ((input[0] >> 1) & 7) > 3
			|| input[3] != 0x9d || input[4] != 1 || input[5] != 0x2a)
			throw WebpContainer.invalid("Invalid WebP VP8 key frame.");
		width = (input[6] | (input[7] << 8)) & 0x3fff;
		height = (input[8] | (input[9] << 8)) & 0x3fff;
		if (width == 0 || height == 0 || width * height > 32000000)
			throw WebpContainer.invalid("Invalid VP8 dimensions.");
		final partitionEnd = 10 + ((input[0] >> 5) | (input[1] << 3) | (input[2] << 11));
		if (partitionEnd > input.length) throw WebpContainer.invalid("Truncated VP8 header partition.");
		headerPartition = new Vp8Partition(input, 10, partitionEnd);
		headerPartition.readBit(uniformProbability); // color space
		headerPartition.readBit(uniformProbability); // pixel clamping
		parseSegmentHeader();
		parseFilterHeader();
		coefficientPartitionCount = 1 << headerPartition.readUint(uniformProbability, 2);
		coefficientPartitions = [];
		var position = partitionEnd + (coefficientPartitionCount - 1) * 3;
		if (position > input.length) throw WebpContainer.invalid("Truncated VP8 partition table.");
		for (i in 0...coefficientPartitionCount) {
			final offset = partitionEnd + i * 3;
			final size = i == coefficientPartitionCount - 1 ? input.length - position : input[offset] | (input[offset + 1] << 8) | (input[offset + 2] << 16);
			if (size > input.length - position) throw WebpContainer.invalid("Truncated VP8 coefficient partition.");
			coefficientPartitions.push(new Vp8Partition(input, position, position + size));
			position += size;
		}
		for (_ in 0...4) quant.push({y1: [0, 0], y2: [0, 0], uv: [0, 0]});
		parseQuant();
		headerPartition.readBit(uniformProbability); // refresh entropy probabilities
		parseTokenProb();
		useSkipProb = headerPartition.readBit(uniformProbability);
		if (useSkipProb) skipProb = headerPartition.readUint(uniformProbability, 8);
		macroblockColumns = (width + 15) >> 4;
		macroblockRows = (height + 15) >> 4;
		lumaStride = macroblockColumns * 16;
		chromaStride = macroblockColumns * 8;
		luma = Bytes.alloc(lumaStride * macroblockRows * 16);
		blueChromaPlane = Bytes.alloc(chromaStride * macroblockRows * 8);
		redChromaPlane = Bytes.alloc(chromaStride * macroblockRows * 8);
		aboveMacroblocks = [for (_ in 0...macroblockColumns) block()];
	}

	/**
		Reconstructs the frame in raster order and returns an image. Optional alpha supplies one byte per output pixel in row-major order.
	**/
	public function read(?alpha:ByteArray):Image {
		for (macroblockY in 0...macroblockRows) {
			leftMacroblock = block();
			for (macroblockX in 0...macroblockColumns) {
				final skip = reconstruct(macroblockX, macroblockY);
				final blockFilter = filterParams[segment][btou(!usePredY16)];
				macroblockFilterSettings.push({level: blockFilter.level, interiorLimit: blockFilter.interiorLimit, varianceThreshold: blockFilter.varianceThreshold, inner: blockFilter.inner || !skip});
			}
		}
		if (filterHeader.level != 0) {
			if (filterHeader.simple) simpleFilter(); else normalFilter();
		}
		final image = new Image(width, height);
		final lastColumn = (width - 1) >> 1;
		final lastRow = (height - 1) >> 1;
		for (y in 0...height) {
			final chromaY = y >> 1;
			final nearRow = chromaY * chromaStride;
			final farRow = clip(chromaY + ((y & 1) == 0 ? -1 : 1), 0, lastRow) * chromaStride;
			for (x in 0...width) {
				final nearX = x >> 1;
				final farX = clip(nearX + ((x & 1) == 0 ? -1 : 1), 0, lastColumn);
				final lumaValue = luma[y * lumaStride + x] - 16;
				final blueChroma = upsample(blueChromaPlane, nearRow, farRow, nearX, farX) - 128;
				final redChroma = upsample(redChromaPlane, nearRow, farRow, nearX, farX) - 128;
				final red = clip8((298 * lumaValue + 409 * redChroma + 128) >> 8);
				final green = clip8((298 * lumaValue - 100 * blueChroma - 208 * redChroma + 128) >> 8);
				final blue = clip8((298 * lumaValue + 516 * blueChroma + 128) >> 8);
				image.setUnsafePixel(x, y, Color.fromRGBA(red, green, blue, alpha == null ? 255 : alpha[y * width + x]));
			}
		}
		return image;
	}

	// Bilinear interpolation of centered 4:2:0 chroma samples.
	/**
		Interpolates centered chroma at one luma location. The nearest sample has weight nine, two adjacent samples have weight three, and the diagonal has weight one.
	**/
	static inline function upsample(plane:ByteArray, nearRow:Int, farRow:Int, nearX:Int, farX:Int):Int {
		return (9 * plane[nearRow + nearX] + 3 * (plane[nearRow + farX] + plane[farRow + nearX]) + plane[farRow + farX] + 8) >> 4;
	}

	/**
		Creates zeroed prediction and residual context for a macroblock boundary.
	**/
	static inline function block():Vp8Block return {pred: [0, 0, 0, 0], nzMask: 0, nzY16: 0};
	/**
		Converts a boolean flag to the integer zero or one for indexing.
	**/
	static inline function btou(value:Bool):Int return value ? 1 : 0;
	/**
		Packs four binary values into consecutive bits starting at shift.
	**/
	static inline function pack(x:Array<Int>, shift:Int):Int return (x[0] | (x[1] << 1) | (x[2] << 2) | (x[3] << 3)) << shift;
	/**
		Keeps the low 16 bits and interprets them as a signed two’s complement value.
	**/
	static inline function int16(value:Int):Int return ((value & 0xffff) ^ 0x8000) - 0x8000;
	/**
		Limits a value to the given inclusive range.
	**/
	static inline function clip(value:Int, min:Int, max:Int):Int return value < min ? min : value > max ? max : value;
	/**
		Limits a sample to unsigned eight-bit range.
	**/
	static inline function clip8(value:Int):Int return clip(value, 0, 255);
	/**
		Limits a sample to zero through 255.
	**/
	static inline function clamp255(value:Int):Int return clip8(value);
	/**
		Limits a filtering adjustment to signed eight-bit range.
	**/
	static inline function clamp127(value:Int):Int return clip(value, -128, 127);
	/**
		Limits a filtering adjustment to the signed five-bit range.
	**/
	static inline function clamp15(value:Int):Int return clip(value, -16, 15);
	/**
		Returns the magnitude of a signed integer.
	**/
	static inline function abs(value:Int):Int return value < 0 ? -value : value;
	/**
		Selects the appropriate mean predictor at the top or left frame boundary, where one or both reference edges are unavailable.
	**/
	static inline function checkTopLeftPred(macroblockX:Int, macroblockY:Int, p:Int):Int {
		if (p != predDC) return p;
		return macroblockX == 0 ? (macroblockY == 0 ? 12 : 11) : (macroblockY == 0 ? 10 : 0);
	}

	/**
		Reads optional segment quantizer and filter adjustments and the segment map probabilities.
	**/
	function parseSegmentHeader():Void {
		segmentHeader.useSegment = headerPartition.readBit(uniformProbability);
		if (!segmentHeader.useSegment) {
			segmentHeader.updateMap = false;
			return;
		}
		segmentHeader.updateMap = headerPartition.readBit(uniformProbability);
		if (headerPartition.readBit(uniformProbability)) {
			segmentHeader.relativeDelta = !headerPartition.readBit(uniformProbability);
			for (i in 0...segmentHeader.quantizer.length) {
				segmentHeader.quantizer[i] = (headerPartition.readOptionalInt(uniformProbability, 7));
			}
			for (i in 0...segmentHeader.filterStrength.length) {
				segmentHeader.filterStrength[i] = (headerPartition.readOptionalInt(uniformProbability, 6));
			}
		}
		if (!segmentHeader.updateMap) {
			return;
		}
		for (i in 0...segmentHeader.prob.length) {
			if (headerPartition.readBit(uniformProbability)) {
				segmentHeader.prob[i] = (headerPartition.readUint(uniformProbability, 8));
			} else {
				segmentHeader.prob[i] = 0xff;
			}
		}
	}

	/**
		Reads the loop-filter type, strength, sharpness and optional deltas.
	**/
	function parseFilterHeader():Void {
		filterHeader.simple = headerPartition.readBit(uniformProbability);
		filterHeader.level = (headerPartition.readUint(uniformProbability, 6));
		filterHeader.sharpness = (headerPartition.readUint(uniformProbability, 3));
		filterHeader.useLFDelta = headerPartition.readBit(uniformProbability);
		if (filterHeader.useLFDelta && headerPartition.readBit(uniformProbability)) {
			for (i in 0...filterHeader.refLFDelta.length) {
				filterHeader.refLFDelta[i] = (headerPartition.readOptionalInt(uniformProbability, 6));
			}
			for (i in 0...filterHeader.modeLFDelta.length) {
				filterHeader.modeLFDelta[i] = (headerPartition.readOptionalInt(uniformProbability, 6));
			}
		}
		if (filterHeader.level != 0) {
			computeFilterParams();
		}
	}

	/**
		Builds coefficient multipliers for each segment and plane from the base quantizer and its deltas. Multipliers restore the scale lost during quantization.
	**/
	function parseQuant():Void {
		var baseQuantizer = headerPartition.readUint(uniformProbability, 7);
		var dqy1DC = headerPartition.readOptionalInt(uniformProbability, 4);
		final dqy1AC = 0;
		var dqy2DC = headerPartition.readOptionalInt(uniformProbability, 4);
		var dqy2AC = headerPartition.readOptionalInt(uniformProbability, 4);
		var dquvDC = headerPartition.readOptionalInt(uniformProbability, 4);
		var dquvAC = headerPartition.readOptionalInt(uniformProbability, 4);
		for (i in 0...segmentCount) {
			var segmentQuantizer = (baseQuantizer);
			if (segmentHeader.useSegment) {
				if (segmentHeader.relativeDelta) {
					segmentQuantizer += (segmentHeader.quantizer[i]);
				} else {
					segmentQuantizer = (segmentHeader.quantizer[i]);
				}
			}
			quant[i].y1[0] = Vp8Tables.dequantTableDC[clip(segmentQuantizer+dqy1DC, 0, 127)];
			quant[i].y1[1] = Vp8Tables.dequantTableAC[clip(segmentQuantizer+dqy1AC, 0, 127)];
			quant[i].y2[0] = Vp8Tables.dequantTableDC[clip(segmentQuantizer+dqy2DC, 0, 127)] * 2;
			quant[i].y2[1] = Vp8Tables.dequantTableAC[clip(segmentQuantizer+dqy2AC, 0, 127)] * 155;
			quant[i].y2[1] = Std.int(quant[i].y2[1] / 100);
			if (quant[i].y2[1] < 8) {
				quant[i].y2[1] = 8;
			}
			// The 117 is not a typo. The dequant_init function in the spec's Reference
			// Decoder Source Code (http://tools.ietf.org/html/rfc6386#section-9.6 Page 145)
			// says to clamp the LHS value at 132, which is equal to Vp8Tables.dequantTableDC[117].
			quant[i].uv[0] = Vp8Tables.dequantTableDC[clip(segmentQuantizer+dquvDC, 0, 117)];
			quant[i].uv[1] = Vp8Tables.dequantTableAC[clip(segmentQuantizer+dquvAC, 0, 127)];
		}
	}

	/**
		Applies frame-level overrides to the default residual token probabilities.
	**/
	function parseTokenProb():Void {
		for (i in 0...tokenProb.length) {
			for (j in 0...tokenProb[i].length) {
				for (k in 0...tokenProb[i][j].length) {
					for (l in 0...tokenProb[i][j][k].length) {
						if (headerPartition.readBit(Vp8Tables.tokenProbUpdateProb[i][j][k][l])) {
							tokenProb[i][j][k][l] = (headerPartition.readUint(uniformProbability, 8));
						}
					}
				}
			}
		}
	}

	/**
		Reads the block-wide luma prediction mode and updates neighboring mode context.
	**/
	function parsePredModeY16(macroblockX:Int):Void {
		var predictionMode = 0;
		if (!headerPartition.readBit(156)) {
			if (!headerPartition.readBit(163)) {
				predictionMode = predDC;
			} else {
				predictionMode = predVE;
			}
		} else if (!headerPartition.readBit(128)) {
			predictionMode = predHE;
		} else {
			predictionMode = predTM;
		}
		for (i in 0...4) {
			aboveMacroblocks[macroblockX].pred[i] = predictionMode;
			leftMacroblock.pred[i] = predictionMode;
		}
		predY16 = predictionMode;
	}

	/**
		Reads the prediction mode shared by the two chroma blocks.
	**/
	function parsePredModeC8():Void {
		if (!headerPartition.readBit(142)) {
			predC8 = predDC;
		} else if (!headerPartition.readBit(114)) {
			predC8 = predVE;
		} else if (!headerPartition.readBit(183)) {
			predC8 = predHE;
		} else {
			predC8 = predTM;
		}
	}

	/**
		Reads a mode for each 4 × 4 luma block using the modes above and to the left as probability context.
	**/
	function parsePredModeY4(macroblockX:Int):Void {
		for (j in 0...4) {
			var predictionMode = leftMacroblock.pred[j];
			for (i in 0...4) {
				var modeProbabilities = Vp8Tables.predProb[aboveMacroblocks[macroblockX].pred[i]][predictionMode];
				if (!headerPartition.readBit(modeProbabilities[0])) {
					predictionMode = predDC;
				} else if (!headerPartition.readBit(modeProbabilities[1])) {
					predictionMode = predTM;
				} else if (!headerPartition.readBit(modeProbabilities[2])) {
					predictionMode = predVE;
				} else if (!headerPartition.readBit(modeProbabilities[3])) {
					if (!headerPartition.readBit(modeProbabilities[4])) {
						predictionMode = predHE;
					} else if (!headerPartition.readBit(modeProbabilities[5])) {
						predictionMode = predRD;
					} else {
						predictionMode = predVR;
					}
				} else if (!headerPartition.readBit(modeProbabilities[6])) {
					predictionMode = predLD;
				} else if (!headerPartition.readBit(modeProbabilities[7])) {
					predictionMode = predVL;
				} else if (!headerPartition.readBit(modeProbabilities[8])) {
					predictionMode = predHD;
				} else {
					predictionMode = predHU;
				}
				lumaSubblockModes[j][i] = predictionMode;
				aboveMacroblocks[macroblockX].pred[i] = predictionMode;
			}
			leftMacroblock.pred[j] = predictionMode;
		}
	}

	/**
		Copies reconstructed neighbor samples into the workspace and supplies boundary defaults where references are missing.
	**/
	function prepareYBR(macroblockX:Int, macroblockY:Int):Void {
		if (macroblockX == 0) {
			for (y in 0...17) {
				predictionWorkspace[y][7] = 0x81;
			}
			for (y in 17...26) {
				predictionWorkspace[y][7] = 0x81;
				predictionWorkspace[y][23] = 0x81;
			}
		} else {
			for (y in 0...17) {
				predictionWorkspace[y][7] = predictionWorkspace[y][7+16];
			}
			for (y in 17...26) {
				predictionWorkspace[y][7] = predictionWorkspace[y][15];
				predictionWorkspace[y][23] = predictionWorkspace[y][31];
			}
		}
		if (macroblockY == 0) {
			for (x in 7...28) {
				predictionWorkspace[0][x] = 0x7f;
			}
			for (x in 7...16) {
				predictionWorkspace[17][x] = 0x7f;
			}
			for (x in 23...32) {
				predictionWorkspace[17][x] = 0x7f;
			}
		} else {
			for (i in 0...16) {
				predictionWorkspace[0][8+i] = luma[(16*macroblockY-1)*lumaStride+16*macroblockX+i];
			}
			for (i in 0...8) {
				predictionWorkspace[17][8+i] = blueChromaPlane[(8*macroblockY-1)*chromaStride+8*macroblockX+i];
			}
			for (i in 0...8) {
				predictionWorkspace[17][24+i] = redChromaPlane[(8*macroblockY-1)*chromaStride+8*macroblockX+i];
			}
			if (macroblockX == macroblockColumns-1) {
				for (i in 16...20) {
					predictionWorkspace[0][8+i] = luma[(16*macroblockY-1)*lumaStride+16*macroblockX+15];
				}
			} else {
				for (i in 16...20) {
					predictionWorkspace[0][8+i] = luma[(16*macroblockY-1)*lumaStride+16*macroblockX+i];
				}
			}
		}
		for (step in 0...Std.int((16 - (4)) / 4)) {
			var y = 4 + step * 4;
			predictionWorkspace[y][24] = predictionWorkspace[0][24];
			predictionWorkspace[y][25] = predictionWorkspace[0][25];
			predictionWorkspace[y][26] = predictionWorkspace[0][26];
			predictionWorkspace[y][27] = predictionWorkspace[0][27];
		}
	}

	/**
		Decodes a 4 × 4 block in scan order and stores rescaled coefficients in the workspace. The first coefficient can be supplied separately by the luma DC transform.
	**/
	function parseResiduals4(partition:Vp8Partition, plane:Int, context:Int, quant:Array<Int>, skipFirstCoeff:Bool, coefficientOffset:Int):Int {
		var planeProbabilities = tokenProb[plane];
		var scanIndex = 0;
		if (skipFirstCoeff) {
			scanIndex = 1;
		}
		var tokenProbabilities = planeProbabilities[Vp8Tables.bands[scanIndex]][context];
		if (!partition.readBit(tokenProbabilities[0])) {
			return 0;
		}
		while (scanIndex != 16) {
			scanIndex++;
			if (!partition.readBit(tokenProbabilities[1])) {
				tokenProbabilities = planeProbabilities[Vp8Tables.bands[scanIndex]][0];
				continue;
			}
			var magnitude = 0;
			if (!partition.readBit(tokenProbabilities[2])) {
				magnitude = 1;
				tokenProbabilities = planeProbabilities[Vp8Tables.bands[scanIndex]][1];
			} else {
				if (!partition.readBit(tokenProbabilities[3])) {
					if (!partition.readBit(tokenProbabilities[4])) {
						magnitude = 2;
					} else {
						magnitude = 3 + partition.readUint(tokenProbabilities[5], 1);
					}
				} else if (!partition.readBit(tokenProbabilities[6])) {
					if (!partition.readBit(tokenProbabilities[7])) {
						// Category 1.
						magnitude = 5 + partition.readUint(159, 1);
					} else {
						// Category 2.
						magnitude = 7 + 2*partition.readUint(165, 1) + partition.readUint(145, 1);
					}
				} else {
					// Categories 3, 4, 5 or 6.
					var categoryHighBit = partition.readUint(tokenProbabilities[8], 1);
					var categoryLowBit = partition.readUint(tokenProbabilities[9+categoryHighBit], 1);
					var categoryIndex = 2*categoryHighBit + categoryLowBit;
					var categoryProbabilities = Vp8Tables.cat3456[categoryIndex];
					magnitude = 0;
					for (i in 0...categoryProbabilities.length) {
						if (categoryProbabilities[i] == 0) break;
						magnitude *= 2;
						magnitude += partition.readUint(categoryProbabilities[i], 1);
					}
					magnitude += 3 + (8 << categoryIndex);
				}
				tokenProbabilities = planeProbabilities[Vp8Tables.bands[scanIndex]][2];
			}
			var coefficientIndex = Vp8Tables.zigzag[scanIndex-1];
			var scaledCoefficient = (magnitude) * (quant[btou(coefficientIndex > 0)]);
			if (partition.readBit(uniformProbability)) {
				scaledCoefficient = -scaledCoefficient;
			}
			coefficients[coefficientOffset+(coefficientIndex)] = int16(scaledCoefficient);
			if (scanIndex == 16 || !partition.readBit(tokenProbabilities[0])) {
				return 1;
			}
		}
		return 1;
	}

	/**
		Reads coefficients for the macroblock and records which blocks have constant or higher-frequency corrections.
	**/
	function parseResiduals(macroblockX:Int, macroblockY:Int):Bool {
		var partition = coefficientPartitions[macroblockY&(coefficientPartitionCount-1)];
		var plane = planeY1SansY2;
		var quant = quant[segment];

		// Parse the DC coefficient of each 4x4 luma region.
		if (usePredY16) {
			var hasCoefficients = parseResiduals4(partition, planeY2, leftMacroblock.nzY16+aboveMacroblocks[macroblockX].nzY16, quant.y2, false, whtCoeffBase);
			leftMacroblock.nzY16 = hasCoefficients;
			aboveMacroblocks[macroblockX].nzY16 = hasCoefficients;
			inverseWHT16();
			plane = planeY1WithY2;
		}

		var nonzeroConstants = [0, 0, 0, 0];
		var nonzeroResiduals = [0, 0, 0, 0];
		var dcMask = 0;
		var acMask = 0;
		var coefficientOffset = 0;

		// Parse the luma coefficients.
		var leftNonzero = Vp8Tables.unpack[leftMacroblock.nzMask & 0x0f].copy();
		var aboveNonzero = Vp8Tables.unpack[aboveMacroblocks[macroblockX].nzMask & 0x0f].copy();
		for (y in 0...4) {
			var hasCoefficients = leftNonzero[y];
			for (x in 0...4) {
				hasCoefficients = parseResiduals4(partition, plane, hasCoefficients+aboveNonzero[x], quant.y1, usePredY16, coefficientOffset);
				aboveNonzero[x] = hasCoefficients;
				nonzeroResiduals[x] = hasCoefficients;
				nonzeroConstants[x] = btou(coefficients[coefficientOffset] != 0);
				coefficientOffset += 16;
			}
			leftNonzero[y] = hasCoefficients;
			dcMask |= pack(nonzeroConstants, y*4);
			acMask |= pack(nonzeroResiduals, y*4);
		}
		var leftNonzeroMask = pack(leftNonzero, 0);
		var aboveNonzeroMask = pack(aboveNonzero, 0);

		// Parse the chroma coefficients.
		leftNonzero = Vp8Tables.unpack[leftMacroblock.nzMask >> 4].copy();
		aboveNonzero = Vp8Tables.unpack[aboveMacroblocks[macroblockX].nzMask >> 4].copy();
		for (step in 0...Std.int((4 - (0)) / 2)) {
			var chromaOffset = 0 + step * 2;
			for (y in 0...2) {
				var hasCoefficients = leftNonzero[y+chromaOffset];
				for (x in 0...2) {
					hasCoefficients = parseResiduals4(partition, planeUV, hasCoefficients+aboveNonzero[x+chromaOffset], quant.uv, false, coefficientOffset);
					aboveNonzero[x+chromaOffset] = hasCoefficients;
					nonzeroResiduals[y*2+x] = hasCoefficients;
					nonzeroConstants[y*2+x] = btou(coefficients[coefficientOffset] != 0);
					coefficientOffset += 16;
				}
				leftNonzero[y+chromaOffset] = hasCoefficients;
			}
			dcMask |= pack(nonzeroConstants, 16+chromaOffset*2);
			acMask |= pack(nonzeroResiduals, 16+chromaOffset*2);
		}
		leftNonzeroMask |= pack(leftNonzero, 4);
		aboveNonzeroMask |= pack(aboveNonzero, 4);

		// Save decoder state.
		leftMacroblock.nzMask = (leftNonzeroMask);
		aboveMacroblocks[macroblockX].nzMask = (aboveNonzeroMask);
		constantCoefficientMask = dcMask;
		residualCoefficientMask = acMask;

		// Section 15.1 of the spec says that "Steps 2 and 4 [of the loop filter]
		// are skipped... [if] there is no DCT coefficient coded for the whole
		// macroblock."
		return constantCoefficientMask == 0 && residualCoefficientMask == 0;
	}

	/**
		Fills the luma and chroma prediction regions and adds residual corrections. Zero-residual blocks keep their prediction, and DC-only blocks use a constant correction.
	**/
	function reconstructMacroblock(macroblockX:Int, macroblockY:Int):Void {
		if (usePredY16) {
			var predictionMode = checkTopLeftPred(macroblockX, macroblockY, predY16);
			Vp8Prediction.predict16(predictionMode, predictionWorkspace, 1, 8);
			for (j in 0...4) {
				for (i in 0...4) {
					var blockIndex = 4*j + i;
					var y = 4*j + 1;
					var x = 4*i + 8;
					var mask = (1) << (blockIndex);
					if ((residualCoefficientMask & mask) != 0) {
						inverseDCT4(y, x, 16*blockIndex);
					} else if ((constantCoefficientMask & mask) != 0) {
						inverseDCT4DCOnly(y, x, 16*blockIndex);
					}
				}
			}
		} else {
			for (j in 0...4) {
				for (i in 0...4) {
					var blockIndex = 4*j + i;
					var y = 4*j + 1;
					var x = 4*i + 8;
					Vp8Prediction.predict4(lumaSubblockModes[j][i], predictionWorkspace, y, x);
					var mask = (1) << (blockIndex);
					if ((residualCoefficientMask & mask) != 0) {
						inverseDCT4(y, x, 16*blockIndex);
					} else if ((constantCoefficientMask & mask) != 0) {
						inverseDCT4DCOnly(y, x, 16*blockIndex);
					}
				}
			}
		}
		var predictionMode = checkTopLeftPred(macroblockX, macroblockY, predC8);
		Vp8Prediction.predict8(predictionMode, predictionWorkspace, ybrBY, ybrBX);
		if ((residualCoefficientMask & 0x0f0000) != 0) {
			inverseDCT8(ybrBY, ybrBX, bCoeffBase);
		} else if ((constantCoefficientMask & 0x0f0000) != 0) {
			inverseDCT8DCOnly(ybrBY, ybrBX, bCoeffBase);
		}
		Vp8Prediction.predict8(predictionMode, predictionWorkspace, ybrRY, ybrRX);
		if ((residualCoefficientMask & 0xf00000) != 0) {
			inverseDCT8(ybrRY, ybrRX, rCoeffBase);
		} else if ((constantCoefficientMask & 0xf00000) != 0) {
			inverseDCT8DCOnly(ybrRY, ybrRX, rCoeffBase);
		}
	}

	/**
		Decodes one macroblock, reconstructs its samples into the frame planes, and updates neighboring contexts for subsequent blocks.
	**/
	function reconstruct(macroblockX:Int, macroblockY:Int):Bool {
		if (segmentHeader.updateMap) {
			if (!headerPartition.readBit(segmentHeader.prob[0])) {
				segment = (headerPartition.readUint(segmentHeader.prob[1], 1));
			} else {
				segment = (headerPartition.readUint(segmentHeader.prob[2], 1)) + 2;
			}
		}
		var skip = false;
		if (useSkipProb) {
			skip = headerPartition.readBit(skipProb);
		}
		// Prepare the workspace.
		for (i in 0...coefficients.length) {
			coefficients[i] = 0;
		}
		prepareYBR(macroblockX, macroblockY);
		// Parse the predictor modes.
		usePredY16 = headerPartition.readBit(145);
		if (usePredY16) {
			parsePredModeY16(macroblockX);
		} else {
			parsePredModeY4(macroblockX);
		}
		parsePredModeC8();
		// Parse the residuals.
		if (!skip) {
			skip = parseResiduals(macroblockX, macroblockY);
		} else {
			if (usePredY16) {
				leftMacroblock.nzY16 = 0;
				aboveMacroblocks[macroblockX].nzY16 = 0;
			}
			leftMacroblock.nzMask = 0;
			aboveMacroblocks[macroblockX].nzMask = 0;
			constantCoefficientMask = 0;
			residualCoefficientMask = 0;
		}
		// Reconstruct the YCbCr data and copy it to the image.
		reconstructMacroblock(macroblockX, macroblockY);
		for (y in 0...16) {
			final i = (macroblockY * 16 + y) * lumaStride + macroblockX * 16;
			for (x in 0...16) luma[i + x] = predictionWorkspace[y + 1][x + 8];
		}
		for (y in 0...8) {
			final i = (macroblockY * 8 + y) * chromaStride + macroblockX * 8;
			for (x in 0...8) {
				blueChromaPlane[i + x] = predictionWorkspace[y + ybrBY][x + ybrBX];
				redChromaPlane[i + x] = predictionWorkspace[y + ybrRY][x + ybrRX];
			}
		}
		return skip;
	}

	/**
		Applies a two-pass integer inverse cosine transform to a 4 × 4 residual block, then adds the resulting corrections to the predicted samples.
	**/
	function inverseDCT4(y:Int, x:Int, coefficientOffset:Int):Void {
		final cosineFactor = 85627;
		final sineFactor = 35468;
		var firstPass = [for (_ in 0...4) [0, 0, 0, 0]];
		for (i in 0...4) {
			var evenSum = (coefficients[coefficientOffset+0]) + (coefficients[coefficientOffset+8]);
			var evenDifference = (coefficients[coefficientOffset+0]) - (coefficients[coefficientOffset+8]);
			var oddDifference = ((coefficients[coefficientOffset+4] * sineFactor) >> 16) - ((coefficients[coefficientOffset+12] * cosineFactor) >> 16);
			var oddSum = ((coefficients[coefficientOffset+4] * cosineFactor) >> 16) + ((coefficients[coefficientOffset+12] * sineFactor) >> 16);
			firstPass[i][0] = evenSum + oddSum;
			firstPass[i][1] = evenDifference + oddDifference;
			firstPass[i][2] = evenDifference - oddDifference;
			firstPass[i][3] = evenSum - oddSum;
			coefficientOffset++;
		}
		for (j in 0...4) {
			var roundedConstant = firstPass[0][j] + 4;
			var evenSum = roundedConstant + firstPass[2][j];
			var evenDifference = roundedConstant - firstPass[2][j];
			var oddDifference = ((firstPass[1][j] * sineFactor) >> 16) - ((firstPass[3][j] * cosineFactor) >> 16);
			var oddSum = ((firstPass[1][j] * cosineFactor) >> 16) + ((firstPass[3][j] * sineFactor) >> 16);
			predictionWorkspace[y+j][x+0] = clip8((predictionWorkspace[y+j][x+0]) + ((evenSum+oddSum) >> 3));
			predictionWorkspace[y+j][x+1] = clip8((predictionWorkspace[y+j][x+1]) + ((evenDifference+oddDifference) >> 3));
			predictionWorkspace[y+j][x+2] = clip8((predictionWorkspace[y+j][x+2]) + ((evenDifference-oddDifference) >> 3));
			predictionWorkspace[y+j][x+3] = clip8((predictionWorkspace[y+j][x+3]) + ((evenSum-oddSum) >> 3));
		}
	}

	/**
		Adds the same correction to all 16 samples when only the constant coefficient is present.
	**/
	function inverseDCT4DCOnly(y:Int, x:Int, coefficientOffset:Int):Void {
		var constantCorrection = ((coefficients[coefficientOffset+0]) + 4) >> 3;
		for (j in 0...4) {
			for (i in 0...4) {
				predictionWorkspace[y+j][x+i] = clip8((predictionWorkspace[y+j][x+i]) + constantCorrection);
			}
		}
	}

	/**
		Applies the 4 × 4 residual transform to each of the four sub-blocks of an 8 × 8 chroma region.
	**/
	function inverseDCT8(y:Int, x:Int, coefficientOffset:Int):Void {
		inverseDCT4(y+0, x+0, coefficientOffset+0*16);
		inverseDCT4(y+0, x+4, coefficientOffset+1*16);
		inverseDCT4(y+4, x+0, coefficientOffset+2*16);
		inverseDCT4(y+4, x+4, coefficientOffset+3*16);
	}

	/**
		Applies each chroma sub-block’s constant correction without computing a full inverse transform.
	**/
	function inverseDCT8DCOnly(y:Int, x:Int, coefficientOffset:Int):Void {
		inverseDCT4DCOnly(y+0, x+0, coefficientOffset+0*16);
		inverseDCT4DCOnly(y+0, x+4, coefficientOffset+1*16);
		inverseDCT4DCOnly(y+4, x+0, coefficientOffset+2*16);
		inverseDCT4DCOnly(y+4, x+4, coefficientOffset+3*16);
	}

	/**
		Runs the inverse Walsh–Hadamard transform to recover the constant coefficient of each 4 × 4 luma block from the separately encoded DC block.
	**/
	function inverseWHT16():Void {
		var firstPass = [for (_ in 0...16) 0];
		for (i in 0...4) {
			var outerSum = (coefficients[384+0+i]) + (coefficients[384+12+i]);
			var innerSum = (coefficients[384+4+i]) + (coefficients[384+8+i]);
			var innerDifference = (coefficients[384+4+i]) - (coefficients[384+8+i]);
			var outerDifference = (coefficients[384+0+i]) - (coefficients[384+12+i]);
			firstPass[0+i] = outerSum + innerSum;
			firstPass[8+i] = outerSum - innerSum;
			firstPass[4+i] = outerDifference + innerDifference;
			firstPass[12+i] = outerDifference - innerDifference;
		}
		var outputOffset = 0;
		for (i in 0...4) {
			var roundedConstant = firstPass[0+i*4] + 3;
			var outerSum = roundedConstant + firstPass[3+i*4];
			var innerSum = firstPass[1+i*4] + firstPass[2+i*4];
			var innerDifference = firstPass[1+i*4] - firstPass[2+i*4];
			var outerDifference = roundedConstant - firstPass[3+i*4];
			coefficients[outputOffset+0] = int16((outerSum + innerSum) >> 3);
			coefficients[outputOffset+16] = int16((outerDifference + innerDifference) >> 3);
			coefficients[outputOffset+32] = int16((outerSum - innerSum) >> 3);
			coefficients[outputOffset+48] = int16((outerDifference - innerDifference) >> 3);
			outputOffset += 64;
		}
	}

	/**
		Applies the simple two-sample boundary filter when the edge passes the contrast check.
	**/
	static function filter2(planeSamples:ByteArray, level:Int, index:Int, alongEdgeStride:Int, acrossEdgeStride:Int):Void {
		for (step in 0...16) {
			final offset = index + step * alongEdgeStride;
			var beforeEdge1 = (planeSamples[offset-2*acrossEdgeStride]);
			var beforeEdge0 = (planeSamples[offset-1*acrossEdgeStride]);
			var afterEdge0 = (planeSamples[offset+0*acrossEdgeStride]);
			var afterEdge1 = (planeSamples[offset+1*acrossEdgeStride]);
			if ((abs(beforeEdge0-afterEdge0) << 1) + (abs(beforeEdge1-afterEdge1) >> 1) > level) {
				continue;
			}
			var edgeCorrection = 3*(afterEdge0-beforeEdge0) + clamp127(beforeEdge1-afterEdge1);
			var afterCorrection = clamp15((edgeCorrection + 4) >> 3);
			var beforeCorrection = clamp15((edgeCorrection + 3) >> 3);
			planeSamples[offset-1*acrossEdgeStride] = clamp255(beforeEdge0 + beforeCorrection);
			planeSamples[offset+0*acrossEdgeStride] = clamp255(afterEdge0 - afterCorrection);
		}
	}

	/**
		Applies adaptive deblocking across an edge. Local contrast determines whether surrounding samples are adjusted and which filter strength is used.
	**/
	static function filter246(planeSamples:ByteArray, sampleCount:Int, level:Int, interiorLimit:Int, varianceThreshold:Int, index:Int, alongEdgeStride:Int, acrossEdgeStride:Int, fourNotSix:Bool):Void {
		for (step in 0...sampleCount) {
			final offset = index + step * alongEdgeStride;
			var beforeEdge3 = (planeSamples[offset-4*acrossEdgeStride]);
			var beforeEdge2 = (planeSamples[offset-3*acrossEdgeStride]);
			var beforeEdge1 = (planeSamples[offset-2*acrossEdgeStride]);
			var beforeEdge0 = (planeSamples[offset-1*acrossEdgeStride]);
			var afterEdge0 = (planeSamples[offset+0*acrossEdgeStride]);
			var afterEdge1 = (planeSamples[offset+1*acrossEdgeStride]);
			var afterEdge2 = (planeSamples[offset+2*acrossEdgeStride]);
			var afterEdge3 = (planeSamples[offset+3*acrossEdgeStride]);
			if ((abs(beforeEdge0-afterEdge0) << 1) + (abs(beforeEdge1-afterEdge1) >> 1) > level) {
				continue;
			}
			if (abs(beforeEdge3-beforeEdge2) > interiorLimit ||
				abs(beforeEdge2-beforeEdge1) > interiorLimit ||
				abs(beforeEdge1-beforeEdge0) > interiorLimit ||
				abs(afterEdge1-afterEdge0) > interiorLimit ||
				abs(afterEdge2-afterEdge1) > interiorLimit ||
				abs(afterEdge3-afterEdge2) > interiorLimit) {
				continue;
			}
			if (abs(beforeEdge1-beforeEdge0) > varianceThreshold || abs(afterEdge1-afterEdge0) > varianceThreshold) {
				// Filter 2 pixels.
				var edgeCorrection = 3*(afterEdge0-beforeEdge0) + clamp127(beforeEdge1-afterEdge1);
				var nearestCorrection = clamp15((edgeCorrection + 4) >> 3);
				var secondCorrection = clamp15((edgeCorrection + 3) >> 3);
				planeSamples[offset-1*acrossEdgeStride] = clamp255(beforeEdge0 + secondCorrection);
				planeSamples[offset+0*acrossEdgeStride] = clamp255(afterEdge0 - nearestCorrection);
			} else if (fourNotSix) {
				// Filter 4 pixels.
				var edgeCorrection = 3 * (afterEdge0 - beforeEdge0);
				var nearestCorrection = clamp15((edgeCorrection + 4) >> 3);
				var secondCorrection = clamp15((edgeCorrection + 3) >> 3);
				var thirdCorrection = (nearestCorrection + 1) >> 1;
				planeSamples[offset-2*acrossEdgeStride] = clamp255(beforeEdge1 + thirdCorrection);
				planeSamples[offset-1*acrossEdgeStride] = clamp255(beforeEdge0 + secondCorrection);
				planeSamples[offset+0*acrossEdgeStride] = clamp255(afterEdge0 - nearestCorrection);
				planeSamples[offset+1*acrossEdgeStride] = clamp255(afterEdge1 - thirdCorrection);
			} else {
				// Filter 6 pixels.
				var edgeCorrection = clamp127(3*(afterEdge0-beforeEdge0) + clamp127(beforeEdge1-afterEdge1));
				var nearestCorrection = (27*edgeCorrection + 63) >> 7;
				var secondCorrection = (18*edgeCorrection + 63) >> 7;
				var thirdCorrection = (9*edgeCorrection + 63) >> 7;
				planeSamples[offset-3*acrossEdgeStride] = clamp255(beforeEdge2 + thirdCorrection);
				planeSamples[offset-2*acrossEdgeStride] = clamp255(beforeEdge1 + secondCorrection);
				planeSamples[offset-1*acrossEdgeStride] = clamp255(beforeEdge0 + nearestCorrection);
				planeSamples[offset+0*acrossEdgeStride] = clamp255(afterEdge0 - nearestCorrection);
				planeSamples[offset+1*acrossEdgeStride] = clamp255(afterEdge1 - secondCorrection);
				planeSamples[offset+2*acrossEdgeStride] = clamp255(afterEdge2 - thirdCorrection);
			}
		}
	}

	/**
		Applies the simple loop filter to luma boundaries.
	**/
	function simpleFilter():Void {
		for (macroblockY in 0...macroblockRows) {
			for (macroblockX in 0...macroblockColumns) {
				var filterSettings = macroblockFilterSettings[macroblockColumns*macroblockY+macroblockX];
				if (filterSettings.level == 0) {
					continue;
				}
				var edgeLimit = (filterSettings.level);
				var lumaOrigin = (macroblockY*lumaStride + macroblockX) * 16;
				if (macroblockX > 0) {
					filter2(luma, edgeLimit+4, lumaOrigin, lumaStride, 1);
				}
				if (filterSettings.inner) {
					filter2(luma, edgeLimit, lumaOrigin+0x4, lumaStride, 1);
					filter2(luma, edgeLimit, lumaOrigin+0x8, lumaStride, 1);
					filter2(luma, edgeLimit, lumaOrigin+0xc, lumaStride, 1);
				}
				if (macroblockY > 0) {
					filter2(luma, edgeLimit+4, lumaOrigin, 1, lumaStride);
				}
				if (filterSettings.inner) {
					filter2(luma, edgeLimit, lumaOrigin+lumaStride*0x4, 1, lumaStride);
					filter2(luma, edgeLimit, lumaOrigin+lumaStride*0x8, 1, lumaStride);
					filter2(luma, edgeLimit, lumaOrigin+lumaStride*0xc, 1, lumaStride);
				}
			}
		}
	}

	/**
		Applies the normal loop filter to luma and chroma boundaries.
	**/
	function normalFilter():Void {
		for (macroblockY in 0...macroblockRows) {
			for (macroblockX in 0...macroblockColumns) {
				var filterSettings = macroblockFilterSettings[macroblockColumns*macroblockY+macroblockX];
				if (filterSettings.level == 0) {
					continue;
				}
				final edgeLimit = filterSettings.level;
				final interiorLimit = filterSettings.interiorLimit;
				final varianceThreshold = filterSettings.varianceThreshold;
				var lumaOrigin = (macroblockY*lumaStride + macroblockX) * 16;
				var chromaOrigin = (macroblockY*chromaStride + macroblockX) * 8;
				if (macroblockX > 0) {
					filter246(luma, 16, edgeLimit+4, interiorLimit, varianceThreshold, lumaOrigin, lumaStride, 1, false);
					filter246(blueChromaPlane, 8, edgeLimit+4, interiorLimit, varianceThreshold, chromaOrigin, chromaStride, 1, false);
					filter246(redChromaPlane, 8, edgeLimit+4, interiorLimit, varianceThreshold, chromaOrigin, chromaStride, 1, false);
				}
				if (filterSettings.inner) {
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+0x4, lumaStride, 1, true);
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+0x8, lumaStride, 1, true);
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+0xc, lumaStride, 1, true);
					filter246(blueChromaPlane, 8, edgeLimit, interiorLimit, varianceThreshold, chromaOrigin+0x4, chromaStride, 1, true);
					filter246(redChromaPlane, 8, edgeLimit, interiorLimit, varianceThreshold, chromaOrigin+0x4, chromaStride, 1, true);
				}
				if (macroblockY > 0) {
					filter246(luma, 16, edgeLimit+4, interiorLimit, varianceThreshold, lumaOrigin, 1, lumaStride, false);
					filter246(blueChromaPlane, 8, edgeLimit+4, interiorLimit, varianceThreshold, chromaOrigin, 1, chromaStride, false);
					filter246(redChromaPlane, 8, edgeLimit+4, interiorLimit, varianceThreshold, chromaOrigin, 1, chromaStride, false);
				}
				if (filterSettings.inner) {
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+lumaStride*0x4, 1, lumaStride, true);
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+lumaStride*0x8, 1, lumaStride, true);
					filter246(luma, 16, edgeLimit, interiorLimit, varianceThreshold, lumaOrigin+lumaStride*0xc, 1, lumaStride, true);
					filter246(blueChromaPlane, 8, edgeLimit, interiorLimit, varianceThreshold, chromaOrigin+chromaStride*0x4, 1, chromaStride, true);
					filter246(redChromaPlane, 8, edgeLimit, interiorLimit, varianceThreshold, chromaOrigin+chromaStride*0x4, 1, chromaStride, true);
				}
			}
		}
	}

	/**
		Combines frame strength, segment adjustments, mode deltas and sharpness into per-segment filter settings.
	**/
	function computeFilterParams():Void {
		for (i in 0...filterParams.length) {
			var baseLevel = filterHeader.level;
			if (segmentHeader.useSegment) {
				baseLevel = segmentHeader.filterStrength[i];
				if (segmentHeader.relativeDelta) {
					baseLevel += filterHeader.level;
				}
			}

			for (j in 0...filterParams[i].length) {
				var p = filterParams[i][j];
				p.inner = j != 0;
				var level = baseLevel;
				if (filterHeader.useLFDelta) {
					// The libwebp C code has a "TODO: only CURRENT is handled for now."
					level += filterHeader.refLFDelta[0];
					if (j != 0) {
						level += filterHeader.modeLFDelta[0];
					}
				}
				if (level <= 0) {
					p.level = 0;
					continue;
				}
				if (level > 63) {
					level = 63;
				}
				var interiorLimit = level;
				if (filterHeader.sharpness > 0) {
					if (filterHeader.sharpness > 4) {
						interiorLimit >>= 2;
					} else {
						interiorLimit >>= 1;
					}
					final x = 9 - filterHeader.sharpness;
					if (interiorLimit > x) {
						interiorLimit = x;
					}
				}
				if (interiorLimit < 1) {
					interiorLimit = 1;
				}
				p.interiorLimit = (interiorLimit);
				p.level = (2*level + interiorLimit);
				p.varianceThreshold = level < 15 ? 0 : level < 40 ? 1 : 2;
			}
		}
	}
}
