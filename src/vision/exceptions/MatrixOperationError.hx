package vision.exceptions;

import vision.tools.MathTools;
import vision.ds.Matrix2D;
using StringTools;

/**
	Reports incompatible operands for a binary matrix operation and displays their shapes.
**/
class MatrixOperationError extends VisionException {
    
    /**
        Describes the named operation, its two operands and the dimension rule they violate.
    **/
    public function new(operation:String, matrices:Array<Matrix2D>, offense:MatrixError) {
        super(MatrixOperationError.errorByType(operation, matrices, offense), 'Matrix ${operation.charAt(0).toUpperCase() + operation.substr(1)} Error');
    }

    /**
        Formats two operands and the corresponding dimension mismatch for the named binary operation.
    **/
    public static function errorByType(type:String, matrices:Array<Matrix2D>, mismatch:MatrixError):String {
        var sign = "";
        switch type {
            case "mult" | "multiplication" | "Mult" | "Multiplication": sign = "×";
            case "div" | "division" | "Div" | "Division": sign = "÷";
            case "add" | "addition" | "Add" | "Addition": sign = "+";
            case "sub" | "subtraction" | "Sub" | "Subtraction": sign = "-";
        }

        var message = "Cannot calculate:\n\n";
        var rows = [for (i in 0...MathTools.max(matrices[0].toString(3).split("\n").length, matrices[1].toString(3).split("\n").length)) [if (matrices[0].rows + 3 > i) matrices[0].toString(3).split("\n")[i] else "", if (matrices[1].rows + 3 > i) matrices[1].toString(3).split("\n")[i] else ""]];
        var signRow = MathTools.ceil(MathTools.max(matrices[0].rows + 2, matrices[1].rows + 2) / 2);
        var currentRow = 0;
        for (r in rows) {
            if (r[0].length == 0) r[0] = [for (i in 0...r[1].length) " "].join("");
            if (r[1].length == 0) r[1] = [for (i in 0...r[0].length) " "].join("");

            message += "\t" + r[0] + "  ";

            if (currentRow == signRow)
                message += sign;
            else
                message += " ";

            message += "  " + r[1];
            currentRow++;
            message += "\n";
        }

        message += "\n\t";

        switch mismatch {
            case Mult_MismatchingDimensions: message += 'Width of first matrix (${matrices[0].columns}) is different from the height of the second (${matrices[1].rows})';
            case Add_MismatchingDimensions: message += 'Width & height of first matrix (${matrices[0].columns}×${matrices[0].rows}) are different from those of the second matrix (${matrices[1].columns}×${matrices[1].rows})';
            case Sub_MismatchingDimensions: message += 'Width & height of first matrix (${matrices[0].columns}×${matrices[0].rows}) are different from those of the second matrix (${matrices[1].columns}×${matrices[1].rows})';
            case Div_MismatchingDimensions: message += 'Width of first matrix (${matrices[0].columns}) is different from the height of the second (${matrices[1].rows})';
        }

        return message;
    }
}

/**
	Identifies the binary matrix operation whose dimension check failed.
**/
enum abstract MatrixError(Int) {
    var Mult_MismatchingDimensions;
    var Add_MismatchingDimensions;
    var Sub_MismatchingDimensions;
    var Div_MismatchingDimensions;
}
