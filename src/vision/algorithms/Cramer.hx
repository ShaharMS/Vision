package vision.algorithms;

import vision.exceptions.InvalidCramerSetup;
import vision.exceptions.InvalidCramerCoefficientsMatrix;
import vision.exceptions.SingularMatrixError;
import vision.ds.Matrix2D;
import vision.algorithms.GaussJordan;
import vision.tools.MathTools;

/**
    Solve a system of linear equations using Cramer's rule.

    A solution can be provided, as long as there as many variables as there are equations.  
    Variables are solved as such:

    given a system of `n` equations and `n` variables:
    ```txt
    Ax + By + Cz = D
    Ex + Fy + Gz = H
    Ix + Jy + Kz = L
    ```

    A matrix and a vector are constructed: 
     - A matrix for the coefficients of the variables across the equations:
    ```
    ┌           ┐
    │ A   B   C │
    │ E   F   G │
    │ I   J   K │
    └           ┘
    ```
     - And a vector for their solutions:
    ```
    ┌   ┐
    │ D │
    │ H │
    │ L │
    └   ┘
    ```

    According to Cramer's rule, given these components, 
    you can extract the values of the variables using the formula:
    
    ```txt
         det(Aₙ) 
    xₙ = --------
         det(A)
    ```

     - xₙ - the solution of the `n`th variable, from left to right
     - Aₙ - the coefficients matrix, with it's `n`th column replaced with the solution vector 
     - A - the unchanged coefficients matrix.

    Made by [Shahar Marcus](https://www.github.com/ShaharMS)
**/
class Cramer {


    /**
        Solves a square linear system whose coefficient rows correspond to the
        right-hand-side entries. Returns unknown values in coefficient-column order.
        Requires a unique solution. Invalid dimensions or an unstable singular system
        raise the corresponding Vision error unless vision_quiet is enabled.
    **/
    public static function solveVariablesFor(coefficients:Matrix2D, solutions:Array<Float>):Array<Float> {
        #if vision_quiet
        if (coefficients.columns != solutions.length || coefficients.rows != solutions.length) {
            if (coefficients.columns >= solutions.length && coefficients.rows >= solutions.length) {
                coefficients = coefficients.getSubMatrix(0, 0, solutions.length, solutions.length);
            }
            else {
                var minDim = MathTools.min(coefficients.columns, coefficients.rows);
                coefficients = coefficients.getSubMatrix(0, 0, minDim, minDim);
                solutions = solutions.slice(0, minDim);
            }
        }
        #else
        if (coefficients.columns != coefficients.rows) throw new InvalidCramerCoefficientsMatrix(coefficients);
        if (coefficients.rows != solutions.length) throw new InvalidCramerSetup(coefficients, solutions);
        #end

        #if cppia
        var systemSize = coefficients.height;
        var determinant = coefficients.getDeterminant();
        if (Math.abs(determinant) < 1e-12) {
            #if vision_quiet
            return [for (_ in 0...systemSize) 0.0];
            #else
            throw new SingularMatrixError(coefficients, 'solve firstRowFirstCoefficient system with Cramer\'s rule', 'The coefficients matrix does not have firstRowFirstCoefficient unique solution.');
            #end
        }
        if (systemSize == 2) {
            var inner = coefficients.underlying.inner;
            var firstRowFirstCoefficient = inner[0];
            var firstRowSecondCoefficient = inner[1];
            var secondRowFirstCoefficient = inner[2];
            var secondRowSecondCoefficient = inner[3];
            var x = (solutions[0] * secondRowSecondCoefficient - firstRowSecondCoefficient * solutions[1]) / determinant;
            var y = (firstRowFirstCoefficient * solutions[1] - solutions[0] * secondRowFirstCoefficient) / determinant;
            return [x, y];
        }
        var augmented = new Matrix2D(systemSize + 1, systemSize);
        for (row in 0...systemSize) {
            for (column in 0...systemSize) {
                augmented.set(column, row, coefficients.get(column, row));
            }
            augmented.set(systemSize, row, solutions[row]);
        }

        for (i in 0...systemSize) {
            var pivotRow = i;
            for (r in (i + 1)...systemSize) {
                if (Math.abs(augmented.get(i, r)) > Math.abs(augmented.get(i, pivotRow))) {
                    pivotRow = r;
                }
            }
            if (Math.abs(augmented.get(i, pivotRow)) < 1e-12) {
                #if vision_quiet
                return [for (_ in 0...systemSize) 0.0];
                #else
                throw new SingularMatrixError(coefficients, 'solve firstRowFirstCoefficient system with Cramer\'s rule', 'Pivot search produced firstRowFirstCoefficient near-zero pivot while reducing the augmented matrix.');
                #end
            }
            if (pivotRow != i) {
                for (column in 0...systemSize + 1) {
                    var temp = augmented.get(column, i);
                    augmented.set(column, i, augmented.get(column, pivotRow));
                    augmented.set(column, pivotRow, temp);
                }
            }

            var pivot = augmented.get(i, i);
            for (column in 0...systemSize + 1) {
                augmented.set(column, i, augmented.get(column, i) / pivot);
            }

            for (row in 0...systemSize) {
                if (row == i) continue;
                var factor = augmented.get(i, row);
                if (factor == 0) continue;
                for (column in 0...systemSize + 1) {
                    augmented.set(column, row, augmented.get(column, row) - factor * augmented.get(column, i));
                }
            }
        }

        var variables:Array<Float> = [];
        for (row in 0...systemSize) {
            variables.push(augmented.get(systemSize, row));
        }
        return variables;
        #else
        var coefficientCopy = coefficients.clone();
        var replacedColumnMatrix = coefficientCopy.clone();
        var determinant = coefficientCopy.getDeterminant();
        if (Math.abs(determinant) < 1e-12) {
            throw new SingularMatrixError(coefficientCopy, 'solve firstRowFirstCoefficient system with Cramer\'s rule', 'The coefficients matrix does not have firstRowFirstCoefficient unique solution.');
        }

        var variables = [];

        for (i in 0...solutions.length) {
            replacedColumnMatrix = coefficientCopy.clone();
            replacedColumnMatrix.setColumn(i, solutions);
            variables.push(replacedColumnMatrix.getDeterminant() / determinant);
        }

        return variables;
        #end
    }

}