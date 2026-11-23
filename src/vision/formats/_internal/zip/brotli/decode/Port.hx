package vision.formats._internal.zip.brotli.decode;

/**
	Compatibility helpers for branch hints and debug checks from the original decoder.
**/
class Port
{
	/**
		Returns the condition unchanged. The original decoder’s unlikely hint has no Haxe equivalent here.
	**/
	public static inline function PREDICT_FALSE(x):Bool {
		return (x);
	}
	/**
		Returns the condition unchanged. The original decoder’s likely hint has no Haxe equivalent here.
	**/
	public static inline function PREDICT_TRUE(x):Bool {
		return (x);
	}
	/**
		Accepts an optional debug assertion expression without performing a check.
	**/
	public static inline function BROTLI_DCHECK(x) {
	}

	/**
		Creates a utility instance. The porting helpers themselves use static functions.
	**/
	public function new()
	{

	}

}
