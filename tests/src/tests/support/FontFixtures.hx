package tests.support;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.io.File;
#end

/** Embeds small shaping fixtures independently of the test target or working directory. **/
class FontFixtures {
	/** Registers the named fonts as compiler resources and leaves the suite’s members intact. **/
	public static macro function embed():Array<Field> {
		for (name in ["Bengali", "Khmer", "Tibetan", "Javanese", "Sinhala"]) {
			final path = Context.resolvePath("tests/support/font_fixtures/" + name + ".ttf");
			Context.addResource("vision-font-" + name, File.getBytes(path));
		}
		return Context.getBuildFields();
	}
}
