package vision.formats._internal.zip.brotli;
import haxe.ds.Vector;
/*@:coreType abstract Size_t from UInt { }
@:coreType abstract UInt8_t from UInt { }
@:coreType abstract UInt16_t from UInt { }
@:coreType abstract UInt32_t from UInt { }
@:coreType abstract UInt64_t from UInt { }*/

/**
	Element-wise memory helpers used by the portable Brotli decoder.
**/
class DefaultFunctions
{
	/** Fills count consecutive vector slots with the supplied value. **/
	@:generic public static function memset<T>(vector:Vector<T>, offset:Int, value:T, count) {
		for (i in 0...count)
		vector[offset+i] = value;
	}
	/** Copies count vector elements in forward order. Use compatible source and destination ranges. **/
	@:generic public static function memcpy<T>(destination:Vector<T>, destinationOffset:Int, source:Vector<T>, sourceOffset:Int, count) {
		for (i in 0...count)
		destination[destinationOffset+i] = source[sourceOffset+i];
	}
	/**
		Copies count unsigned values from one array range to another in forward order.
	**/
	public static function memcpyArray(destination:Array<UInt>, destinationOffset:Int, source:Array<UInt>, sourceOffset:Int, count) {
		for (i in 0...count)
		destination[destinationOffset+i] = source[sourceOffset+i];
	}
	/**
		Copies unsigned values from an array range to a vector range.
	**/
	public static function memcpyVectorArray(destination:Vector<UInt>, destinationOffset:Int, source:Array<UInt>, sourceOffset:Int, count) {
		for (i in 0...count)
		destination[destinationOffset+i] = source[sourceOffset+i];
	}
	/**
		Copies unsigned values from a vector range to an array range.
	**/
	public static function memcpyArrayVector(destination:Array<UInt>, destinationOffset:Int, source:Vector<UInt>, sourceOffset:Int, count) {
		for (i in 0...count)
		destination[destinationOffset+i] = source[sourceOffset+i];
	}


	/**
		Creates an empty helper. The memory operations are static.
	**/
	public function new()
	{

	}

}
