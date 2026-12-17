package vision.native.apple;

#if macro
import haxe.macro.Context;
import haxe.io.Path;

/**
	Compile-time setup for Metal image storage and macOS presentation.
**/
class MetalBuild {
	/**
		Adds the native header dependency and links Metal, Foundation, and the Objective-C runtime. macOS windows also require AppKit and QuartzCore.
	**/
	public static function configure():Array<haxe.macro.Expr.Field> {
		final header = sys.FileSystem.absolutePath(Context.resolvePath("vision/native/apple/MetalDevice.hpp"));
		final directory = Path.directory(header);
		final window = Context.defined("mac") ? '<depend name="' + StringTools.htmlEscape(directory + "/MetalWindow.hpp", true) + '" />' : "";
		final frameworks = Context.defined("mac") ? '<lib name="-Wl,-framework,AppKit" /><lib name="-Wl,-framework,QuartzCore" />' : "";
		final xml = '<files id="haxe"><compilerflag value="-I' + StringTools.htmlEscape(directory, true)
			+ '" /><depend name="' + StringTools.htmlEscape(header, true)
			+ '" />' + window + '</files><target id="haxe"><lib name="-Wl,-framework,Metal" />'
			+ '<lib name="-Wl,-framework,Foundation" /><lib name="-lobjc" />' + frameworks + '</target>';
		Context.getLocalClass().get().meta.add(":buildXml", [macro $v{xml}], Context.currentPos());
		return Context.getBuildFields();
	}
}
#end
