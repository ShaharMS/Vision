/*
 * format - Haxe File Formats
 *
 *  JPG File Format
 *  Copyright (C) 2007-2009 Thibault Imbert, AS3-to-Haxe by Michel Oster
 *
 * Copyright (c) 2009, The Haxe Project Contributors
 * All rights reserved.
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *
 *   - Redistributions of source code must retain the above copyright
 *     notice, this list of conditions and the following disclaimer.
 *   - Redistributions in binary form must reproduce the above copyright
 *     notice, this list of conditions and the following disclaimer in the
 *     documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE HAXE PROJECT CONTRIBUTORS "AS IS" AND ANY
 * EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 * DISCLAIMED. IN NO EVENT SHALL THE HAXE PROJECT CONTRIBUTORS BE LIABLE FOR
 * ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
 * SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
 * CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH
 * DAMAGE.
 */
package vision.formats._internal.images.jpeg;

/**
	Encodes a baseline JPEG scan. Pixels are split into 8 × 8 blocks and
	converted to brightness and chroma, or kept as separate ink components for
	CMYK input. The forward cosine transform describes each block by frequency.
	Quantization rounds the weights and creates zeros, and Huffman coding
	stores the resulting coefficient differences and zero runs.
**/
class JpegWriter {
	var ZigZag: Array<Int>;

	// Static table initialization
	/**
		Builds the mapping from natural coefficient order to the JPEG zigzag scan order.
	**/
	function initZigZag() {
		ZigZag = [
			 0, 1, 5, 6,14,15,27,28,
			 2, 4, 7,13,16,26,29,42,
			 3, 8,12,17,25,30,41,43,
			 9,11,18,24,31,40,44,53,
			10,19,23,32,39,45,52,54,
			20,22,33,38,46,51,55,60,
			21,34,37,47,50,56,59,61,
			35,36,48,49,57,58,62,63
		];
	}

	var YTable: Array<Int>;     // = new Array(64);
	var UVTable: Array<Int>;    // = new Array(64);
	var fdtbl_Y: Array<Float>;    // = new Array(64);
	var fdtbl_UV: Array<Float>;   // = new Array(64);

	/**
		Scales the base quantization tables by the quality factor and prepares matching transform scales.
	**/
	function initQuantTables(qualityScale: Int) {
		var YQT: Array<Int> = [
			16, 11, 10, 16, 24, 40, 51, 61,
			12, 12, 14, 19, 26, 58, 60, 55,
			14, 13, 16, 24, 40, 57, 69, 56,
			14, 17, 22, 29, 51, 87, 80, 62,
			18, 22, 37, 56, 68,109,103, 77,
			24, 35, 55, 64, 81,104,113, 92,
			49, 64, 78, 87,103,121,120,101,
			72, 92, 95, 98,112,100,103, 99
		];
		for (i in 0...64) {
			var scaledLumaWeight: Int = Math.floor( (YQT[i] * qualityScale + 50) / 100 );
			if( scaledLumaWeight < 1 ) scaledLumaWeight = 1;
			else if( scaledLumaWeight > 255 ) scaledLumaWeight = 255;
			YTable[ ZigZag[i] ] = scaledLumaWeight;
		}
		var UVQT: Array<Int> = [
			17, 18, 24, 47, 99, 99, 99, 99,
			18, 21, 26, 66, 99, 99, 99, 99,
			24, 26, 56, 99, 99, 99, 99, 99,
			47, 66, 99, 99, 99, 99, 99, 99,
			99, 99, 99, 99, 99, 99, 99, 99,
			99, 99, 99, 99, 99, 99, 99, 99,
			99, 99, 99, 99, 99, 99, 99, 99,
			99, 99, 99, 99, 99, 99, 99, 99
		];
		for( j in 0...64 ) {
			var scaledChromaWeight: Int = Math.floor( (UVQT[j] * qualityScale + 50) / 100 );
			if( scaledChromaWeight < 1 ) scaledChromaWeight = 1;
			else if( scaledChromaWeight > 255 ) scaledChromaWeight = 255;
			UVTable[ ZigZag[j] ] = scaledChromaWeight;
		}
		var aasf: Array<Float> = [
			1.0, 1.387039845, 1.306562965, 1.175875602,
			1.0, 0.785694958, 0.541196100, 0.275899379
		];
		var k = 0;
		for( row in 0...8 ) {
			for( col in 0...8 ) {
				fdtbl_Y[k]  = (1.0 / (YTable [ZigZag[k]] * aasf[row] * aasf[col] * 8.0));
				fdtbl_UV[k] = (1.0 / (UVTable[ZigZag[k]] * aasf[row] * aasf[col] * 8.0));
				k++;
			}
		}
	}

	var std_dc_luminance_nrcodes: Array<Int>;
	var std_dc_luminance_values: haxe.io.Bytes;
	var std_ac_luminance_nrcodes: Array<Int>;
	var std_ac_luminance_values: haxe.io.Bytes;

	/**
		Loads the standard luminance code lengths and values.
	**/
	function initLuminance() {
		std_dc_luminance_nrcodes = [0,0,1,5,1,1,1,1,1,1,0,0,0,0,0,0,0];
		std_dc_luminance_values = strIntsToBytes( '0,1,2,3,4,5,6,7,8,9,10,11' );
		std_ac_luminance_nrcodes = [0,0,2,1,3,3,2,4,3,5,5,4,4,0,0,1,0x7d];
		std_ac_luminance_values = strIntsToBytes(
			'0x01,0x02,0x03,0x00,0x04,0x11,0x05,0x12,' +
			'0x21,0x31,0x41,0x06,0x13,0x51,0x61,0x07,' +
			'0x22,0x71,0x14,0x32,0x81,0x91,0xa1,0x08,' +
			'0x23,0x42,0xb1,0xc1,0x15,0x52,0xd1,0xf0,' +
			'0x24,0x33,0x62,0x72,0x82,0x09,0x0a,0x16,' +
			'0x17,0x18,0x19,0x1a,0x25,0x26,0x27,0x28,' +
			'0x29,0x2a,0x34,0x35,0x36,0x37,0x38,0x39,' +
			'0x3a,0x43,0x44,0x45,0x46,0x47,0x48,0x49,' +
			'0x4a,0x53,0x54,0x55,0x56,0x57,0x58,0x59,' +
			'0x5a,0x63,0x64,0x65,0x66,0x67,0x68,0x69,' +
			'0x6a,0x73,0x74,0x75,0x76,0x77,0x78,0x79,' +
			'0x7a,0x83,0x84,0x85,0x86,0x87,0x88,0x89,' +
			'0x8a,0x92,0x93,0x94,0x95,0x96,0x97,0x98,' +
			'0x99,0x9a,0xa2,0xa3,0xa4,0xa5,0xa6,0xa7,' +
			'0xa8,0xa9,0xaa,0xb2,0xb3,0xb4,0xb5,0xb6,' +
			'0xb7,0xb8,0xb9,0xba,0xc2,0xc3,0xc4,0xc5,' +
			'0xc6,0xc7,0xc8,0xc9,0xca,0xd2,0xd3,0xd4,' +
			'0xd5,0xd6,0xd7,0xd8,0xd9,0xda,0xe1,0xe2,' +
			'0xe3,0xe4,0xe5,0xe6,0xe7,0xe8,0xe9,0xea,' +
			'0xf1,0xf2,0xf3,0xf4,0xf5,0xf6,0xf7,0xf8,' +
			'0xf9,0xfa'
		);
	}

	/**
		Parses a comma-separated list of integer constants into bytes.
	**/
	function strIntsToBytes( constants: String ) {
		var length = constants.length;
		var buffer = new haxe.io.BytesBuffer();
		var value = 0;
		var valueStart = 0;
		for( characterIndex in 0...length ) {
			if( constants.charAt( characterIndex ) == ',' ) {
				value = Std.parseInt( constants.substr(valueStart, characterIndex - valueStart) );
				buffer.addByte( value );
				valueStart = characterIndex + 1;
			}
		}
		if( valueStart < length ) {
			value = Std.parseInt( constants.substr(valueStart) );
			buffer.addByte( value );
		}
		return buffer.getBytes();
	}

	var std_dc_chrominance_nrcodes: Array<Int>;
	var std_dc_chrominance_values: haxe.io.Bytes;
	var std_ac_chrominance_nrcodes: Array<Int>;
	var std_ac_chrominance_values: haxe.io.Bytes;

	/**
		Loads the standard chroma code lengths and values.
	**/
	function initChrominance() {
		std_dc_chrominance_nrcodes = [0,0,3,1,1,1,1,1,1,1,1,1,0,0,0,0,0];
		std_dc_chrominance_values = strIntsToBytes( '0,1,2,3,4,5,6,7,8,9,10,11' );
		std_ac_chrominance_nrcodes = [0,0,2,1,2,4,4,3,4,7,5,4,4,0,1,2,0x77];
		std_ac_chrominance_values = strIntsToBytes(
			'0x00,0x01,0x02,0x03,0x11,0x04,0x05,0x21,' +
			'0x31,0x06,0x12,0x41,0x51,0x07,0x61,0x71,' +
			'0x13,0x22,0x32,0x81,0x08,0x14,0x42,0x91,' +
			'0xa1,0xb1,0xc1,0x09,0x23,0x33,0x52,0xf0,' +
			'0x15,0x62,0x72,0xd1,0x0a,0x16,0x24,0x34,' +
			'0xe1,0x25,0xf1,0x17,0x18,0x19,0x1a,0x26,' +
			'0x27,0x28,0x29,0x2a,0x35,0x36,0x37,0x38,' +
			'0x39,0x3a,0x43,0x44,0x45,0x46,0x47,0x48,' +
			'0x49,0x4a,0x53,0x54,0x55,0x56,0x57,0x58,' +
			'0x59,0x5a,0x63,0x64,0x65,0x66,0x67,0x68,' +
			'0x69,0x6a,0x73,0x74,0x75,0x76,0x77,0x78,' +
			'0x79,0x7a,0x82,0x83,0x84,0x85,0x86,0x87,' +
			'0x88,0x89,0x8a,0x92,0x93,0x94,0x95,0x96,' +
			'0x97,0x98,0x99,0x9a,0xa2,0xa3,0xa4,0xa5,' +
			'0xa6,0xa7,0xa8,0xa9,0xaa,0xb2,0xb3,0xb4,' +
			'0xb5,0xb6,0xb7,0xb8,0xb9,0xba,0xc2,0xc3,' +
			'0xc4,0xc5,0xc6,0xc7,0xc8,0xc9,0xca,0xd2,' +
			'0xd3,0xd4,0xd5,0xd6,0xd7,0xd8,0xd9,0xda,' +
			'0xe2,0xe3,0xe4,0xe5,0xe6,0xe7,0xe8,0xe9,' +
			'0xea,0xf2,0xf3,0xf4,0xf5,0xf6,0xf7,0xf8,' +
			'0xf9,0xfa'
		);
	}

	var YDC_HT: Map<Int,BitString>;
	var UVDC_HT: Map<Int,BitString>;
	var YAC_HT: Map<Int,BitString>;
	var UVAC_HT: Map<Int,BitString>;

	/**
		Builds the four luma and chroma AC and DC encoding tables.
	**/
	function initHuffmanTbl() {
		YDC_HT = computeHuffmanTbl(std_dc_luminance_nrcodes, std_dc_luminance_values);
		UVDC_HT = computeHuffmanTbl(std_dc_chrominance_nrcodes, std_dc_chrominance_values);
		YAC_HT = computeHuffmanTbl(std_ac_luminance_nrcodes, std_ac_luminance_values);
		UVAC_HT = computeHuffmanTbl(std_ac_chrominance_nrcodes, std_ac_chrominance_values);
	}

	/**
		Assigns canonical codes in the supplied order within each bit length.
	**/
	function computeHuffmanTbl(nrcodes: Array<Int>, std_table: haxe.io.Bytes): Map<Int,BitString> {
		var codevalue = 0;
		var pos_in_table = 0;
		var HT: Map<Int,BitString> = new Map();
		for( k in 1...17 ) {
			var end = nrcodes[k];
			for( j in 0...end ) {
				var tableIndex: Int = std_table.get( pos_in_table );
				HT.set( tableIndex, new BitString( k, codevalue ) );
				pos_in_table++;
				codevalue++;
			}
			codevalue *= 2;
		}
		return HT;
	}

	var bitcode: Map<Int,BitString>;
	var category: Map<Int,Int>;

	/**
		Precomputes magnitude categories and the bit patterns for signed coefficient values.
	**/
	function initCategoryNumber() {
		var nrlower = 1;
		var nrupper = 2;
		var tableIndex: Int;
		for (cat in 1...16) {
			//Positive numbers
			for( nr in nrlower...nrupper ) {
				tableIndex = 32767 + nr;
				category.set( tableIndex, cat );
				bitcode.set( tableIndex, new BitString( cat, nr ) );
			}
			//Negative numbers
			var nrneg: Int = -(nrupper - 1);
			while( nrneg <= -nrlower ) {
				tableIndex = 32767 + nrneg;
				category.set( tableIndex, cat );
				bitcode.set( tableIndex, new BitString( cat, nrupper - 1 + nrneg ) );
				nrneg++;
			}
			nrlower <<= 1;
			nrupper <<= 1;
		}
	}

	// IO functions
	var byteout: haxe.io.Output;
	var partialByte: Int;
	var outputBitIndex: Int;

	/**
		Writes the code most significant bit first. Adds a zero after each 0xFF entropy byte to distinguish it from a marker.
	**/
	function writeBits(code: BitString) {
		var value: Int = code.value;
		var codeBitIndex: Int = code.length - 1;
		while( codeBitIndex >= 0 ) {
			//if (value & uint(1 << codeBitIndex) ) {
			if( (value & (1 << codeBitIndex)) != 0 ) {  //<- CORRECT ?
				//partialByte |= uint(1 << outputBitIndex);
				partialByte |= (1 << outputBitIndex);
			}
			codeBitIndex--;
			outputBitIndex--;
			if( outputBitIndex < 0 ) {
				if( partialByte == 0xFF ) {
					b(0xFF);
					b(0);
				}
				else {
					b(partialByte);
				}
				outputBitIndex = 7;
				partialByte = 0;
			}
		}
	}

	/**
		Writes a 16-bit marker or length in big-endian order.
	**/
	function writeWord( val: Int ) {
		b( (val >> 8) & 0xFF );
		b( val & 0xFF );
	}

	// DCT & quantization core

	/**
		Transforms a block of 8-by-8 samples into spatial frequencies, first across rows and then down columns.
		Each pass pairs samples from opposite ends. Their sums feed even frequencies and their differences feed odd frequencies.
		The intermediate rotations combine those pairs using the cosine factors. The final scales fold quantization into the transform,
		so rounding the scaled coefficients gives the integers stored in the JPEG scan.
	**/
	function fDCTQuant(data: Array<Float>, quantizationScales: Array<Float>): Array<Float> {
		/* Pass 1:  process rows. */
		var axisOffset = 0;
		for (row in 0...8) {
			var outerSum: Float = data[axisOffset + 0] + data[axisOffset + 7];
			var outerDifference: Float = data[axisOffset + 0] - data[axisOffset + 7];
			var secondPairSum: Float = data[axisOffset + 1] + data[axisOffset + 6];
			var secondPairDifference: Float = data[axisOffset + 1] - data[axisOffset + 6];
			var thirdPairSum: Float = data[axisOffset + 2] + data[axisOffset + 5];
			var thirdPairDifference: Float = data[axisOffset + 2] - data[axisOffset + 5];
			var innerSum: Float = data[axisOffset + 3] + data[axisOffset + 4];
			var innerDifference: Float = data[axisOffset + 3] - data[axisOffset + 4];

			/* Even part */
			var outerAndInnerSums: Float = outerSum + innerSum;	/* phase 2 */
			var outerAndInnerContrast: Float = outerSum - innerSum;
			var middlePairSums: Float = secondPairSum + thirdPairSum;
			var middlePairContrast: Float = secondPairSum - thirdPairSum;

			data[axisOffset + 0] = outerAndInnerSums + middlePairSums; /* phase 3 */
			data[axisOffset + 4] = outerAndInnerSums - middlePairSums;

			var evenRotation: Float = (middlePairContrast + outerAndInnerContrast) * 0.707106781; /* c4 */
			data[axisOffset + 2] = outerAndInnerContrast + evenRotation; /* phase 5 */
			data[axisOffset + 6] = outerAndInnerContrast - evenRotation;

			/* Odd part */
			var innerDifferenceSum = innerDifference + thirdPairDifference; /* phase 2 */
			var middleDifferenceSum = thirdPairDifference + secondPairDifference;
			var outerDifferenceSum = secondPairDifference + outerDifference;

			/* The rotator is modified from fig 4-8 to avoid extra negations. */
			var sharedOddRotation: Float = (innerDifferenceSum - outerDifferenceSum) * 0.382683433; /* c6 */
			var lowOddRotation: Float = 0.541196100 * innerDifferenceSum + sharedOddRotation; /* c2-c6 */
			var highOddRotation: Float = 1.306562965 * outerDifferenceSum + sharedOddRotation; /* c2+c6 */
			var middleOddRotation: Float = middleDifferenceSum * 0.707106781; /* c4 */

			var outerPlusMiddleRotation: Float = outerDifference + middleOddRotation;	/* phase 5 */
			var outerMinusMiddleRotation: Float = outerDifference - middleOddRotation;

			data[axisOffset + 5] = outerMinusMiddleRotation + lowOddRotation;	/* phase 6 */
			data[axisOffset + 3] = outerMinusMiddleRotation - lowOddRotation;
			data[axisOffset + 1] = outerPlusMiddleRotation + highOddRotation;
			data[axisOffset + 7] = outerPlusMiddleRotation - highOddRotation;

			axisOffset += 8; /* advance pointer to next row */
		}

		/* Pass 2:  process columns. */
		axisOffset = 0;
		for (column in 0...8) {
			var outerSum: Float = data[axisOffset+ 0] + data[axisOffset+56];
			var outerDifference: Float = data[axisOffset+ 0] - data[axisOffset+56];
			var secondPairSum: Float = data[axisOffset+ 8] + data[axisOffset+48];
			var secondPairDifference: Float = data[axisOffset+ 8] - data[axisOffset+48];
			var thirdPairSum: Float = data[axisOffset+16] + data[axisOffset+40];
			var thirdPairDifference: Float = data[axisOffset+16] - data[axisOffset+40];
			var innerSum: Float = data[axisOffset+24] + data[axisOffset+32];
			var innerDifference: Float = data[axisOffset+24] - data[axisOffset+32];

			/* Even part */
			var outerAndInnerSums: Float = outerSum + innerSum;	/* phase 2 */
			var outerAndInnerContrast: Float = outerSum - innerSum;
			var middlePairSums: Float = secondPairSum + thirdPairSum;
			var middlePairContrast: Float = secondPairSum - thirdPairSum;

			data[axisOffset+ 0] = outerAndInnerSums + middlePairSums; /* phase 3 */
			data[axisOffset+32] = outerAndInnerSums - middlePairSums;

			var evenRotation: Float = (middlePairContrast + outerAndInnerContrast) * 0.707106781; /* c4 */
			data[axisOffset+16] = outerAndInnerContrast + evenRotation; /* phase 5 */
			data[axisOffset+48] = outerAndInnerContrast - evenRotation;

			/* Odd part */
			var innerDifferenceSum = innerDifference + thirdPairDifference; /* phase 2 */
			var middleDifferenceSum = thirdPairDifference + secondPairDifference;
			var outerDifferenceSum = secondPairDifference + outerDifference;

			/* The rotator is modified from fig 4-8 to avoid extra negations. */
			var sharedOddRotation: Float = (innerDifferenceSum - outerDifferenceSum) * 0.382683433; /* c6 */
			var lowOddRotation: Float = 0.541196100 * innerDifferenceSum + sharedOddRotation; /* c2-c6 */
			var highOddRotation: Float = 1.306562965 * outerDifferenceSum + sharedOddRotation; /* c2+c6 */
			var middleOddRotation: Float= middleDifferenceSum * 0.707106781; /* c4 */

			var outerPlusMiddleRotation: Float = outerDifference + middleOddRotation;	/* phase 5 */
			var outerMinusMiddleRotation: Float = outerDifference - middleOddRotation;

			data[axisOffset+40] = outerMinusMiddleRotation + lowOddRotation; /* phase 6 */
			data[axisOffset+24] = outerMinusMiddleRotation - lowOddRotation;
			data[axisOffset+ 8] = outerPlusMiddleRotation + highOddRotation;
			data[axisOffset+56] = outerPlusMiddleRotation - highOddRotation;

			axisOffset++; /* advance pointer to next column */
		}

		// Quantize/descale the coefficients
		for (coefficientIndex in 0...64) {
			// Apply the quantization and scaling factor & Round to nearest integer
			data[coefficientIndex] = Math.round(data[coefficientIndex] * quantizationScales[coefficientIndex]);
		}
		return data;
	}

	// Chunk writing

	/**
		Writes one byte to the output stream.
	**/
	inline function b(v) {
		byteout.writeByte(v);
	}

	/**
		Writes the JFIF application segment for the three-component scan.
	**/
	function writeAPP0() {
		b(0xFF); b(0xE0);  //<- marker 0xFFE0
		b(0); b(16);  //<- length
		b("J".code);  // J
		b("F".code);
		b("I".code);
		b("F".code);
		b(0);
		b(1);  // versionhi
		b(1);  // versionlo
		b(0);  // xyunits
		b(0); b(1);  // xdensity
		b(0); b(1);  // ydensity
		b(0);  // thumbnwidth
		b(0);  // thumbnheight
	}
	/**
		Writes the luminance and chroma quantization tables.
	**/
	function writeDQT() {
		b(0xFF); b(0xDB);  //<- marker 0xFFDB
		b(0); b(132);   //<- length
		b(0);
		for( j in 0...64 )
			b(YTable[j]);
		b(1);
		for( j in 0...64 )
			b(UVTable[j]);
	}
	/**
		Writes the baseline frame header with image dimensions and component sampling metadata.
	**/
	function writeSOF0(width:Int, height:Int, components:Array<Int>, cmyk:Bool) {
		writeWord(0xffc0);
		writeWord(8 + components.length * 3);
		b(8);
		writeWord(height);
		writeWord(width);
		b(components.length);
		for (i in 0...components.length) {
			b(components[i]);
			b(0x11);
			b(cmyk || i == 0 ? 0 : 1);
		}
	}

	/**
		Writes the Huffman table definitions used by the scan.
	**/
	function writeDHT() {
		b(0xFF); b(0xC4);  //<- marker 0xFFC4
		b(0x01); b(0xA2);   //<- length
		b(0);  // HTYDCinfo
		for( j in 1...17 )
			b(std_dc_luminance_nrcodes[j]);
		byteout.write(std_dc_luminance_values);

		b(0x10);  // HTYACinfo
		for( j in 1...17 )
			b(std_ac_luminance_nrcodes[j]);
		byteout.write(std_ac_luminance_values);

		b(1);  // HTUDCinfo
		for( j in 1...17 )
			b(std_dc_chrominance_nrcodes[j]);
		byteout.write(std_dc_chrominance_values);

		b(0x11);  // HTUACinfo
		for( j in 1...17 )
			b(std_ac_chrominance_nrcodes[j]);
		byteout.write(std_ac_chrominance_values);
	}

	/**
		Writes the scan header and selects each component’s entropy tables.
	**/
	function writeSOS(components:Array<Int>, cmyk:Bool) {
		writeWord(0xffda);
		writeWord(6 + components.length * 2);
		b(components.length);
		for (i in 0...components.length) {
			b(components[i]);
			b(cmyk || i == 0 ? 0 : 0x11);
		}
		b(0);
		b(63);
		b(0);
	}

	/**
		Writes the Adobe application marker describing CMYK component interpretation.
	**/
	function writeAdobe() {
		writeWord(0xffee);
		writeWord(14);
		byteout.writeString("Adobe");
		writeWord(100);
		writeWord(0);
		writeWord(0);
		b(0); // Inverted CMYK, with no color transform.
	}


	// Core processing
	var DU: Array<Float>;  //<- initialized in function new JPEGEncoder()

	/**
		Transforms and quantizes a block. Encodes its DC difference and the run lengths of zero AC weights in zigzag order. Returns the new DC predictor.
	**/
	function processDU(CDU: Array<Float>, fdtbl: Array<Float>, DC: Float, HTDC: Map<Int,BitString>, HTAC: Map<Int,BitString>): Float {
		var EOB: BitString = HTAC.get( 0x00 );
		var M16zeroes: BitString = HTAC.get( 0xF0 );

		var quantizedCoefficients: Array<Float> = fDCTQuant(CDU, fdtbl);
		//ZigZag reorder
		for (i in 0...64) {
			DU[ ZigZag[i] ] = quantizedCoefficients[i];
		}
		var tableIndex: Int;
		var dcDifference = Std.int( DU[0] - DC );
		DC = DU[0];
		//Encode DC
		if( dcDifference == 0 ) {
			writeBits( HTDC.get(0) ); // dcDifference might be 0
		} else {
			tableIndex = 32767 + dcDifference;
			writeBits(HTDC.get( category.get( tableIndex ) ));
			writeBits( bitcode.get( tableIndex ) );
		}

		//Encode ACs
		var lastNonzeroIndex = 63;
		//for (; (lastNonzeroIndex>0)&&(DU[lastNonzeroIndex]==0); lastNonzeroIndex--) {  };
		while( (lastNonzeroIndex > 0) && ( DU[lastNonzeroIndex] == 0.0 ) ) lastNonzeroIndex--;

		//lastNonzeroIndex = first element in reverse order !=0
		if ( lastNonzeroIndex == 0 ) {
			writeBits(EOB);
			return DC;
		}
		var i = 1;
		while ( i <= lastNonzeroIndex ) {
			var runStart = i;
			//for (; (DU[i]==0) && (i<=lastNonzeroIndex); i++) {  };  <- it's a 'while' loop
			while( ( DU[i] == 0.0 ) && ( i <= lastNonzeroIndex ) ) i++;

			var zeroCount: Int = i - runStart;
			if ( zeroCount >= 16 ) {
				//for (var zeroRunIndex: Int=1; zeroRunIndex <= zeroCount/16; zeroRunIndex++) {
				for( zeroRunIndex in 0...(zeroCount >> 4) ) writeBits(M16zeroes);
				zeroCount &= 0xF;
			}
			tableIndex = 32767 + Std.int( DU[i] );  //<- line added
			writeBits( HTAC.get( zeroCount * 16 + category.get( tableIndex ) ) );
			writeBits( bitcode.get( tableIndex ) );
			i++;
		}
		if( lastNonzeroIndex != 63 ) writeBits(EOB);
		return DC;
	}

	var YDU: Array<Float>;
	var UDU: Array<Float>;
	var VDU: Array<Float>;

	/**
		Converts the ARGB input to centered luma and chroma samples for one block. Repeats edge pixels when the block extends beyond the source.
	**/
	function RGB2YUV(img: haxe.io.Bytes, width : Int, height : Int, xpos: Int, ypos: Int) {
		var sampleIndex = 0;
		for( y in 0...8 ) {
			final row = (y + ypos < height ? y + ypos : height - 1) * width;
			for( x in 0...8 ) {
				var offset = ((row + (x + xpos < width ? x + xpos : width - 1)) << 2) + 1; // skip alpha
				var red = img.get(offset++);
				var green = img.get(offset++);
				var blue = img.get(offset++);
				YDU[sampleIndex] = ((( 0.29900) * red + ( 0.58700) * green + ( 0.11400) * blue)) -128;
				UDU[sampleIndex] = (((-0.16874) * red + (-0.33126) * green + ( 0.50000) * blue));
				VDU[sampleIndex] = ((( 0.50000) * red + (-0.41869) * green + (-0.08131) * blue));
				sampleIndex++;
			}
		}
	}

	/**
		Initializes the encoder tables and associates the output stream.
	**/
	public function new( out : haxe.io.Output ) {
	//begin : lines added to initialize variables
		YTable = new Array<Int>();
		UVTable = new Array<Int>();
		fdtbl_Y = new Array<Float>();
		fdtbl_UV = new Array<Float>();
		for (i in 0...64) {
			YTable.push(0); UVTable.push(0);
			fdtbl_Y.push(0.0); fdtbl_UV.push(0.0);
		}

		bitcode = new Map();  //<- 65535 elements <BitString>
		category = new Map();  //<- 65535 elements <Int>
		byteout = out;
		partialByte = 0;
		outputBitIndex = 7;

		YDC_HT = new Map();
		UVDC_HT = new Map();
		YAC_HT = new Map();
		UVAC_HT = new Map();

		YDU = new Array<Float>();  //<- 64 elements
		UDU = new Array<Float>();
		VDU = new Array<Float>();
		DU = new Array<Float>();
		for (i in 0...64) {
			YDU.push(0.0); UDU.push(0.0); VDU.push(0.0); DU.push(0.0);
		}
		initZigZag();
		initLuminance();
		initChrominance();
	//end : lines added to initialize variables

		// Create tables
		initHuffmanTbl();
		initCategoryNumber();
	}

	/**
		Builds one centered and inverted ink component block, repeating the nearest edge sample as needed.
	**/
	function cmykBlock(image:JpegData, x:Int, y:Int, channel:Int):Void {
		var position = 0;
		for (dy in 0...8) {
			final row = (y + dy < image.height ? y + dy : image.height - 1) * image.width;
			for (dx in 0...8) {
				final column = x + dx < image.width ? x + dx : image.width - 1;
				YDU[position++] = 127 - image.pixels.get((row + column) * 4 + channel);
			}
		}
	}

	/**
		Writes a complete baseline JPEG. In CMYK mode the input supplies four ink channels per pixel, otherwise it supplies ARGB.
	**/
	public function write(image:JpegData, cmyk:Bool = false) {
		// init quality table
		var quality = image.quality;
		if( quality <= 0 ) quality = 1;
		if( quality > 100 ) quality = 100;
		var qualityScale =
			if( quality < 50 ) Std.int( 5000 / quality )
			else Std.int( 200 - quality * 2 );
		initQuantTables(qualityScale);

		// Initialize bit writer
		partialByte = 0;
		outputBitIndex = 7;

		var width = image.width;
		var height = image.height;
		// Add JPEG headers
		writeWord(0xFFD8); // SOI
		final components = cmyk ? ["C".code, "M".code, "Y".code, "K".code] : [1, 2, 3];
		if (cmyk) writeAdobe(); else writeAPP0();
		writeDQT();
		writeSOF0(width, height, components, cmyk);
		writeDHT();
		writeSOS(components, cmyk);

		// Encode 8x8 macroblocks
		var DCY = 0.0;
		var DCU = 0.0;
		var DCV = 0.0;
		final inkPredictors = [0.0, 0.0, 0.0, 0.0];
		partialByte = 0;
		outputBitIndex = 7;
		var ypos = 0;
		while( ypos < height ) {
			var xpos = 0;
			while( xpos < width ) {
				if (cmyk) {
					for (channel in 0...4) {
						cmykBlock(image, xpos, ypos, channel);
						inkPredictors[channel] = processDU(YDU, fdtbl_Y, inkPredictors[channel], YDC_HT, YAC_HT);
					}
				} else {
					RGB2YUV(image.pixels, width, height, xpos, ypos);
					DCY = processDU(YDU, fdtbl_Y, DCY, YDC_HT, YAC_HT);
					DCU = processDU(UDU, fdtbl_UV, DCU, UVDC_HT, UVAC_HT);
					DCV = processDU(VDU, fdtbl_UV, DCV, UVDC_HT, UVAC_HT);
				}
				xpos += 8;
			}
			ypos += 8;
		}

		// Do the bit alignment of the EOI marker
		if( outputBitIndex < 7 ) {
			var fillbits = new BitString( outputBitIndex + 1, ( 1 << (outputBitIndex + 1) ) - 1 );
			writeBits(fillbits);
		}

		writeWord(0xFFD9); //EOI
	}
}

/**
	A code value together with the number of bits the entropy writer emits.
**/
private class BitString {
	public var length: Int;
	public var value: Int;

	/** Stores a code value and its encoded bit length. **/
	public function new( bitLength: Int, codeValue: Int ) {
		length = bitLength;
		value = codeValue;
	}
}
