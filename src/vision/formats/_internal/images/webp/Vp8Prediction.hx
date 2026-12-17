package vision.formats._internal.images.webp;

// Adapted from golang.org/x/image/vp8, copyright The Go Authors. See VP8-LICENSE.

/**
	Fills VP8 intra-prediction blocks from already reconstructed border samples.
	Mean prediction fills with the edge average. Directional modes extend or interpolate
	edge values along a direction. A midpoint averages two references. A filtered
	sample weights the center reference twice as heavily as its neighbors. True-motion prediction adds the corresponding top
	and left values and subtracts their shared corner.
**/
@:noCompletion
class Vp8Prediction {
	/**
		Clamps the predicted value to the unsigned byte range.
	**/
	static inline function clip8(value:Int):Int return value < 0 ? 0 : value > 255 ? 255 : value;

	/**
		Predicts a 4 × 4 luma block at workspace column x and row y using the encoded mode.
	**/
	public static function predict4(mode:Int, workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		switch mode {
			case 0: predFunc4DC(workspace, y, x);
			case 1: predFunc4TM(workspace, y, x);
			case 2: predFunc4VE(workspace, y, x);
			case 3: predFunc4HE(workspace, y, x);
			case 4: predFunc4RD(workspace, y, x);
			case 5: predFunc4VR(workspace, y, x);
			case 6: predFunc4LD(workspace, y, x);
			case 7: predFunc4VL(workspace, y, x);
			case 8: predFunc4HD(workspace, y, x);
			case 9: predFunc4HU(workspace, y, x);
			default: throw WebpContainer.invalid("Invalid VP8 prediction mode.");
		}
	}

	/**
		Predicts an 8 × 8 chroma block, including mean variants for missing reference borders.
	**/
	public static function predict8(mode:Int, workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		switch mode {
			case 0: predFunc8DC(workspace, y, x);
			case 1: predFunc8TM(workspace, y, x);
			case 2: predFunc8VE(workspace, y, x);
			case 3: predFunc8HE(workspace, y, x);
			case 10: predFunc8DCTop(workspace, y, x);
			case 11: predFunc8DCLeft(workspace, y, x);
			case 12: predFunc8DCTopLeft(workspace, y, x);
			default: throw WebpContainer.invalid("Invalid VP8 prediction mode.");
		}
	}

	/**
		Predicts a 16 × 16 luma block, including mean variants for missing reference borders.
	**/
	public static function predict16(mode:Int, workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		switch mode {
			case 0: predFunc16DC(workspace, y, x);
			case 1: predFunc16TM(workspace, y, x);
			case 2: predFunc16VE(workspace, y, x);
			case 3: predFunc16HE(workspace, y, x);
			case 10: predFunc16DCTop(workspace, y, x);
			case 11: predFunc16DCLeft(workspace, y, x);
			case 12: predFunc16DCTopLeft(workspace, y, x);
			default: throw WebpContainer.invalid("Invalid VP8 prediction mode.");
		}
	}

	/** Fills the block with the rounded mean of the available top and left reference samples. **/
	static function predFunc4DC(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (4);
		for (i in 0...4) {
			sum += (workspace[y-1][x+i]);
		}
		for (j in 0...4) {
			sum += (workspace[y+j][x-1]);
		}
		var average = (sum >> 3);
		for (j in 0...4) {
			for (i in 0...4) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Adds the matching top and left samples and subtracts their shared corner, clamping to the sample range. **/
	static function predFunc4TM(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var negativeCorner = -(workspace[y-1][x-1]);
		for (j in 0...4) {
			var relativeLeftSample = negativeCorner + (workspace[y+j][x-1]);
			for (i in 0...4) {
				var predictedSample = relativeLeftSample + (workspace[y-1][x+i]);
				workspace[y+j][x+i] = clip8(predictedSample);
			}
		}
	}

	/** Extends filtered top reference samples down each column. **/
	static function predFunc4VE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var corner = (workspace[y-1][x-1]);
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var top3 = (workspace[y-1][x+3]);
		var top4 = (workspace[y-1][x+4]);
		var filteredTop0 = ((corner + 2*top0 + top1 + 2) >> 2);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		var filteredTop2 = ((top1 + 2*top2 + top3 + 2) >> 2);
		var filteredTop3 = ((top2 + 2*top3 + top4 + 2) >> 2);
		for (j in 0...4) {
			workspace[y+j][x+0] = filteredTop0;
			workspace[y+j][x+1] = filteredTop1;
			workspace[y+j][x+2] = filteredTop2;
			workspace[y+j][x+3] = filteredTop3;
		}
	}

	/** Extends filtered left reference samples across each row. **/
	static function predFunc4HE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var left3 = (workspace[y+3][x-1]);
		var left2 = (workspace[y+2][x-1]);
		var left1 = (workspace[y+1][x-1]);
		var left0 = (workspace[y+0][x-1]);
		var corner = (workspace[y-1][x-1]);
		var filteredLeft3 = ((left3 + 2*left3 + left2 + 2) >> 2);
		var filteredLeft2 = ((left3 + 2*left2 + left1 + 2) >> 2);
		var filteredLeft1 = ((left2 + 2*left1 + left0 + 2) >> 2);
		var filteredLeft0 = ((corner + 2*left0 + left1 + 2) >> 2);
		for (i in 0...4) {
			workspace[y+0][x+i] = filteredLeft0;
			workspace[y+1][x+i] = filteredLeft1;
			workspace[y+2][x+i] = filteredLeft2;
			workspace[y+3][x+i] = filteredLeft3;
		}
	}

	/** Projects weighted references down and right from the top-left edge. **/
	static function predFunc4RD(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var left3 = (workspace[y+3][x-1]);
		var left2 = (workspace[y+2][x-1]);
		var left1 = (workspace[y+1][x-1]);
		var left0 = (workspace[y+0][x-1]);
		var corner = (workspace[y-1][x-1]);
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var top3 = (workspace[y-1][x+3]);
		var filteredLeft2 = ((left3 + 2*left2 + left1 + 2) >> 2);
		var filteredLeft1 = ((left2 + 2*left1 + left0 + 2) >> 2);
		var filteredLeft0 = ((left1 + 2*left0 + corner + 2) >> 2);
		var filteredCorner = ((left0 + 2*corner + top0 + 2) >> 2);
		var filteredTop0 = ((corner + 2*top0 + top1 + 2) >> 2);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		var filteredTop2 = ((top1 + 2*top2 + top3 + 2) >> 2);
		workspace[y+0][x+0] = filteredCorner;
		workspace[y+0][x+1] = filteredTop0;
		workspace[y+0][x+2] = filteredTop1;
		workspace[y+0][x+3] = filteredTop2;
		workspace[y+1][x+0] = filteredLeft0;
		workspace[y+1][x+1] = filteredCorner;
		workspace[y+1][x+2] = filteredTop0;
		workspace[y+1][x+3] = filteredTop1;
		workspace[y+2][x+0] = filteredLeft1;
		workspace[y+2][x+1] = filteredLeft0;
		workspace[y+2][x+2] = filteredCorner;
		workspace[y+2][x+3] = filteredTop0;
		workspace[y+3][x+0] = filteredLeft2;
		workspace[y+3][x+1] = filteredLeft1;
		workspace[y+3][x+2] = filteredLeft0;
		workspace[y+3][x+3] = filteredCorner;
	}

	/** Projects weighted reference values in the vertical-right direction, alternating half-step and filtered samples. **/
	static function predFunc4VR(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var left2 = (workspace[y+2][x-1]);
		var left1 = (workspace[y+1][x-1]);
		var left0 = (workspace[y+0][x-1]);
		var corner = (workspace[y-1][x-1]);
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var top3 = (workspace[y-1][x+3]);
		var betweenCornerAndTop0 = ((corner + top0 + 1) >> 1);
		var betweenTop0AndTop1 = ((top0 + top1 + 1) >> 1);
		var betweenTop1AndTop2 = ((top1 + top2 + 1) >> 1);
		var betweenTop2AndTop3 = ((top2 + top3 + 1) >> 1);
		var filteredLeft1 = ((left2 + 2*left1 + left0 + 2) >> 2);
		var filteredLeft0 = ((left1 + 2*left0 + corner + 2) >> 2);
		var filteredCorner = ((left0 + 2*corner + top0 + 2) >> 2);
		var filteredTop0 = ((corner + 2*top0 + top1 + 2) >> 2);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		var filteredTop2 = ((top1 + 2*top2 + top3 + 2) >> 2);
		workspace[y+0][x+0] = betweenCornerAndTop0;
		workspace[y+0][x+1] = betweenTop0AndTop1;
		workspace[y+0][x+2] = betweenTop1AndTop2;
		workspace[y+0][x+3] = betweenTop2AndTop3;
		workspace[y+1][x+0] = filteredCorner;
		workspace[y+1][x+1] = filteredTop0;
		workspace[y+1][x+2] = filteredTop1;
		workspace[y+1][x+3] = filteredTop2;
		workspace[y+2][x+0] = filteredLeft0;
		workspace[y+2][x+1] = betweenCornerAndTop0;
		workspace[y+2][x+2] = betweenTop0AndTop1;
		workspace[y+2][x+3] = betweenTop1AndTop2;
		workspace[y+3][x+0] = filteredLeft1;
		workspace[y+3][x+1] = filteredCorner;
		workspace[y+3][x+2] = filteredTop0;
		workspace[y+3][x+3] = filteredTop1;
	}

	/** Projects weighted top reference values diagonally down and left. **/
	static function predFunc4LD(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var top3 = (workspace[y-1][x+3]);
		var top4 = (workspace[y-1][x+4]);
		var top5 = (workspace[y-1][x+5]);
		var top6 = (workspace[y-1][x+6]);
		var top7 = (workspace[y-1][x+7]);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		var filteredTop2 = ((top1 + 2*top2 + top3 + 2) >> 2);
		var filteredTop3 = ((top2 + 2*top3 + top4 + 2) >> 2);
		var filteredTop4 = ((top3 + 2*top4 + top5 + 2) >> 2);
		var filteredTop5 = ((top4 + 2*top5 + top6 + 2) >> 2);
		var filteredTop6 = ((top5 + 2*top6 + top7 + 2) >> 2);
		var filteredTop7 = ((top6 + 2*top7 + top7 + 2) >> 2);
		workspace[y+0][x+0] = filteredTop1;
		workspace[y+0][x+1] = filteredTop2;
		workspace[y+0][x+2] = filteredTop3;
		workspace[y+0][x+3] = filteredTop4;
		workspace[y+1][x+0] = filteredTop2;
		workspace[y+1][x+1] = filteredTop3;
		workspace[y+1][x+2] = filteredTop4;
		workspace[y+1][x+3] = filteredTop5;
		workspace[y+2][x+0] = filteredTop3;
		workspace[y+2][x+1] = filteredTop4;
		workspace[y+2][x+2] = filteredTop5;
		workspace[y+2][x+3] = filteredTop6;
		workspace[y+3][x+0] = filteredTop4;
		workspace[y+3][x+1] = filteredTop5;
		workspace[y+3][x+2] = filteredTop6;
		workspace[y+3][x+3] = filteredTop7;
	}

	/** Projects weighted top reference values in the vertical-left direction. **/
	static function predFunc4VL(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var top3 = (workspace[y-1][x+3]);
		var top4 = (workspace[y-1][x+4]);
		var top5 = (workspace[y-1][x+5]);
		var top6 = (workspace[y-1][x+6]);
		var top7 = (workspace[y-1][x+7]);
		var betweenTop0AndTop1 = ((top0 + top1 + 1) >> 1);
		var betweenTop1AndTop2 = ((top1 + top2 + 1) >> 1);
		var betweenTop2AndTop3 = ((top2 + top3 + 1) >> 1);
		var betweenTop3AndTop4 = ((top3 + top4 + 1) >> 1);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		var filteredTop2 = ((top1 + 2*top2 + top3 + 2) >> 2);
		var filteredTop3 = ((top2 + 2*top3 + top4 + 2) >> 2);
		var filteredTop4 = ((top3 + 2*top4 + top5 + 2) >> 2);
		var filteredTop5 = ((top4 + 2*top5 + top6 + 2) >> 2);
		var filteredTop6 = ((top5 + 2*top6 + top7 + 2) >> 2);
		workspace[y+0][x+0] = betweenTop0AndTop1;
		workspace[y+0][x+1] = betweenTop1AndTop2;
		workspace[y+0][x+2] = betweenTop2AndTop3;
		workspace[y+0][x+3] = betweenTop3AndTop4;
		workspace[y+1][x+0] = filteredTop1;
		workspace[y+1][x+1] = filteredTop2;
		workspace[y+1][x+2] = filteredTop3;
		workspace[y+1][x+3] = filteredTop4;
		workspace[y+2][x+0] = betweenTop1AndTop2;
		workspace[y+2][x+1] = betweenTop2AndTop3;
		workspace[y+2][x+2] = betweenTop3AndTop4;
		workspace[y+2][x+3] = filteredTop5;
		workspace[y+3][x+0] = filteredTop2;
		workspace[y+3][x+1] = filteredTop3;
		workspace[y+3][x+2] = filteredTop4;
		workspace[y+3][x+3] = filteredTop6;
	}

	/** Projects weighted top-left reference values in the horizontal-down direction. **/
	static function predFunc4HD(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var left3 = (workspace[y+3][x-1]);
		var left2 = (workspace[y+2][x-1]);
		var left1 = (workspace[y+1][x-1]);
		var left0 = (workspace[y+0][x-1]);
		var corner = (workspace[y-1][x-1]);
		var top0 = (workspace[y-1][x+0]);
		var top1 = (workspace[y-1][x+1]);
		var top2 = (workspace[y-1][x+2]);
		var betweenLeft3AndLeft2 = ((left3 + left2 + 1) >> 1);
		var betweenLeft2AndLeft1 = ((left2 + left1 + 1) >> 1);
		var betweenLeft1AndLeft0 = ((left1 + left0 + 1) >> 1);
		var betweenLeft0AndCorner = ((left0 + corner + 1) >> 1);
		var filteredLeft2 = ((left3 + 2*left2 + left1 + 2) >> 2);
		var filteredLeft1 = ((left2 + 2*left1 + left0 + 2) >> 2);
		var filteredLeft0 = ((left1 + 2*left0 + corner + 2) >> 2);
		var filteredCorner = ((left0 + 2*corner + top0 + 2) >> 2);
		var filteredTop0 = ((corner + 2*top0 + top1 + 2) >> 2);
		var filteredTop1 = ((top0 + 2*top1 + top2 + 2) >> 2);
		workspace[y+0][x+0] = betweenLeft0AndCorner;
		workspace[y+0][x+1] = filteredCorner;
		workspace[y+0][x+2] = filteredTop0;
		workspace[y+0][x+3] = filteredTop1;
		workspace[y+1][x+0] = betweenLeft1AndLeft0;
		workspace[y+1][x+1] = filteredLeft0;
		workspace[y+1][x+2] = betweenLeft0AndCorner;
		workspace[y+1][x+3] = filteredCorner;
		workspace[y+2][x+0] = betweenLeft2AndLeft1;
		workspace[y+2][x+1] = filteredLeft1;
		workspace[y+2][x+2] = betweenLeft1AndLeft0;
		workspace[y+2][x+3] = filteredLeft0;
		workspace[y+3][x+0] = betweenLeft3AndLeft2;
		workspace[y+3][x+1] = filteredLeft2;
		workspace[y+3][x+2] = betweenLeft2AndLeft1;
		workspace[y+3][x+3] = filteredLeft1;
	}

	/** Projects weighted left references upward across the block, extending the final left sample. **/
	static function predFunc4HU(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var left3 = (workspace[y+3][x-1]);
		var left2 = (workspace[y+2][x-1]);
		var left1 = (workspace[y+1][x-1]);
		var left0 = (workspace[y+0][x-1]);
		var betweenLeft0AndLeft1 = ((left0 + left1 + 1) >> 1);
		var betweenLeft1AndLeft2 = ((left1 + left2 + 1) >> 1);
		var betweenLeft2AndLeft3 = ((left2 + left3 + 1) >> 1);
		var filteredLeft1 = ((left0 + 2*left1 + left2 + 2) >> 2);
		var filteredLeft2 = ((left1 + 2*left2 + left3 + 2) >> 2);
		var filteredLeft3 = ((left2 + 2*left3 + left3 + 2) >> 2);
		var extendedLeft3 = (left3);
		workspace[y+0][x+0] = betweenLeft0AndLeft1;
		workspace[y+0][x+1] = filteredLeft1;
		workspace[y+0][x+2] = betweenLeft1AndLeft2;
		workspace[y+0][x+3] = filteredLeft2;
		workspace[y+1][x+0] = betweenLeft1AndLeft2;
		workspace[y+1][x+1] = filteredLeft2;
		workspace[y+1][x+2] = betweenLeft2AndLeft3;
		workspace[y+1][x+3] = filteredLeft3;
		workspace[y+2][x+0] = betweenLeft2AndLeft3;
		workspace[y+2][x+1] = filteredLeft3;
		workspace[y+2][x+2] = extendedLeft3;
		workspace[y+2][x+3] = extendedLeft3;
		workspace[y+3][x+0] = extendedLeft3;
		workspace[y+3][x+1] = extendedLeft3;
		workspace[y+3][x+2] = extendedLeft3;
		workspace[y+3][x+3] = extendedLeft3;
	}

	/** Fills the block with the rounded mean of the available top and left reference samples. **/
	static function predFunc8DC(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (8);
		for (i in 0...8) {
			sum += (workspace[y-1][x+i]);
		}
		for (j in 0...8) {
			sum += (workspace[y+j][x-1]);
		}
		var average = (sum >> 4);
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Adds the matching top and left samples and subtracts their shared corner, clamping to the sample range. **/
	static function predFunc8TM(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var negativeCorner = -(workspace[y-1][x-1]);
		for (j in 0...8) {
			var relativeLeftSample = negativeCorner + (workspace[y+j][x-1]);
			for (i in 0...8) {
				var predictedSample = relativeLeftSample + (workspace[y-1][x+i]);
				workspace[y+j][x+i] = clip8(predictedSample);
			}
		}
	}

	/** Extends the top samples down each column. **/
	static function predFunc8VE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = workspace[y-1][x+i];
			}
		}
	}

	/** Extends the left samples across each row. **/
	static function predFunc8HE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = workspace[y+j][x-1];
			}
		}
	}

	/** Fills the block with the rounded mean of the left edge because the top edge is missing. **/
	static function predFunc8DCTop(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (4);
		for (j in 0...8) {
			sum += (workspace[y+j][x-1]);
		}
		var average = (sum >> 3);
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Fills the block with the rounded mean of the top edge because the left edge is missing. **/
	static function predFunc8DCLeft(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (4);
		for (i in 0...8) {
			sum += (workspace[y-1][x+i]);
		}
		var average = (sum >> 3);
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Uses the neutral sample value 128 when both reference edges are missing. **/
	static function predFunc8DCTopLeft(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...8) {
			for (i in 0...8) {
				workspace[y+j][x+i] = 0x80;
			}
		}
	}

	/** Fills the block with the rounded mean of the available top and left reference samples. **/
	static function predFunc16DC(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (16);
		for (i in 0...16) {
			sum += (workspace[y-1][x+i]);
		}
		for (j in 0...16) {
			sum += (workspace[y+j][x-1]);
		}
		var average = (sum >> 5);
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Adds the matching top and left samples and subtracts their shared corner, clamping to the sample range. **/
	static function predFunc16TM(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var negativeCorner = -(workspace[y-1][x-1]);
		for (j in 0...16) {
			var relativeLeftSample = negativeCorner + (workspace[y+j][x-1]);
			for (i in 0...16) {
				var predictedSample = relativeLeftSample + (workspace[y-1][x+i]);
				workspace[y+j][x+i] = clip8(predictedSample);
			}
		}
	}

	/** Extends the top samples down each column. **/
	static function predFunc16VE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = workspace[y-1][x+i];
			}
		}
	}

	/** Extends the left samples across each row. **/
	static function predFunc16HE(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = workspace[y+j][x-1];
			}
		}
	}

	/** Fills the block with the rounded mean of the left edge because the top edge is missing. **/
	static function predFunc16DCTop(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (8);
		for (j in 0...16) {
			sum += (workspace[y+j][x-1]);
		}
		var average = (sum >> 4);
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Fills the block with the rounded mean of the top edge because the left edge is missing. **/
	static function predFunc16DCLeft(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		var sum = (8);
		for (i in 0...16) {
			sum += (workspace[y-1][x+i]);
		}
		var average = (sum >> 4);
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = average;
			}
		}
	}

	/** Uses the neutral sample value 128 when both reference edges are missing. **/
	static function predFunc16DCTopLeft(workspace:Array<Array<Int>>, y:Int, x:Int):Void {
		for (j in 0...16) {
			for (i in 0...16) {
				workspace[y+j][x+i] = 0x80;
			}
		}
	}
}
