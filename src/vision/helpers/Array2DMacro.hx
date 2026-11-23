package vision.helpers;

#if (macro)
import haxe.macro.Expr;
import haxe.macro.Context;
import haxe.macro.Compiler;
using haxe.macro.ExprTools;

/**
	Optional compile-time rewrite for two-coordinate array access. Replaces the bracket expression with the container’s get or set call.
**/
class Array2DMacro {
	/**
		When enabled, visits the body of every method in the class being built and rewrites matching expressions.
	**/
	public static function build() {
		if (!Context.defined('vision_fancy_array_access')) return null;
		var fields = Context.getBuildFields();

		for (field in fields) {
			switch field.kind {
				case FFun(method): if (method.expr != null) {
						checkForFancyAccess(method.expr);
					}
				case _:
			}
		}
		return fields;
	}

	/**
		Rewrites two-coordinate reads and assignments, or recursively visits child expressions when the current expression does not match.
	**/
	static function checkForFancyAccess(expression:Expr) {
		switch expression {
			case macro $container[[$column, $row]]:
				var fancy = macro $container.get($column, $row);
				expression.expr = fancy.expr;
			case macro $container[[$column, $row]] = $value:
				var fancy = macro $container.set($column, $row, $value);
				expression.expr = fancy.expr;
			case _: expression.iter(checkForFancyAccess);
		}
	}
}
#end