package vision.formats._internal.zip.brotli;
import haxe.ds.Vector;

import vision.formats._internal.zip.brotli.DefaultFunctions;
import haxe.Constraints.Constructible;

/**
	Allocation helpers for initializing decoder working arrays and vectors before use.
**/
class FunctionMalloc
{
	/**
		Allocates an unsigned vector with every element initialized to zero.
	**/
	public static function mallocUInt(count):Vector<UInt> {
		var items:Vector<UInt> = new Vector<UInt>(count);
		for (i in 0...count)
		items[i] = 0;
		return items;
	}
	/**
		Allocates an integer vector with every element initialized to zero.
	**/
	public static function mallocInt(count):Vector<Int> {
		var items:Vector<Int> = new Vector<Int>(count);
		for (i in 0...count)
		items[i] = 0;
		return items;
	}
	/**
		Allocates count floating-point vector with every element initialized to zero.
	**/
	public static function mallocFloat(count):Vector<Float> {
		var items:Vector<Float> = new Vector<Float>(count);
		for (i in 0...count)
		items[i] = 0;
		return items;
	}
	/**
		Allocates count boolean vector with every element initialized to false.
	**/
	public static function mallocBool(count):Vector<Bool> {
		var items:Vector<Bool> = new Vector<Bool>(count);
		for (i in 0...count)
		items[i] = false;
		return items;
	}
	/** Allocates count vector with count separate default-constructed instance at each index. **/
	@:generic public static function malloc<T:Constructible<Void->Void>>(itemType:Class<T>, count):Vector<T> {
		var items:Vector<T> = new Vector<T>(count);
		for (i in 0...count)
		items[i] = new T();
		return items;
	}
	/** Allocates an array with count separate default-constructed instance at each index. **/
	@:generic public static function mallocArray<T:Constructible<Void->Void>>(itemType:Class<T>, count):Array<T> {
		var items:Array<T> = new Array<T>();
		for (i in 0...count)
		items[i] = new T();
		return items;
	}
	/** Allocates count vector of separate instances constructed from two integer zeros. **/
	@:generic public static function malloc2<T:Constructible<Int->Int->Void>>(itemType:Class<T>, count):Vector<T> {
		var items:Vector<T> = new Vector<T>(count);
		for (i in 0...count)
		items[i] = new T(0,0);
		return items;
	}
	/** Allocates count vector of separate instances constructed from an integer zero and count floating-point zero. **/
	@:generic public static function malloc2_<T:Constructible<Int->Float->Void>>(itemType:Class<T>, count):Vector<T> {
		var items:Vector<T> = new Vector<T>(count);
		for (i in 0...count)
		items[i] = new T(0,0);
		return items;
	}
	/**
		Creates an empty helper. The allocation operations are static.
	**/
	public function new()
	{

	}

}
