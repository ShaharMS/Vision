package tests.support;

import haxe.Exception;
import utest.Assert;

/**
	Helpers for testing thrown values, their types and diagnostic messages.
**/
class ExceptionAssertions {
	/**
		Returns the error thrown by the callback. Records a failed assertion if the callback returns normally.
	**/
	public static function capture(callback:Void->Void):Dynamic {
		try {
			callback();
		} catch (error:Dynamic) {
			return error;
		}
		Assert.isTrue(false);
		return null;
	}

	/**
		Reads an Exception message or stringifies another thrown value.
	**/
	public static function messageOf(error:Dynamic):String {
		return Std.isOfType(error, Exception) ? cast(error, Exception).message : Std.string(error);
	}

	/**
		Asserts the error type and exact message, then returns the captured exception.
	**/
	public static function expectMessage<T>(callback:Void->Void, expectedType:Class<T>, expectedMessage:String):T {
		var error = capture(callback);
		Assert.isTrue(Std.isOfType(error, expectedType));
		Assert.equals(expectedMessage, messageOf(error));
		return cast error;
	}

	/**
		Asserts that the callback throws a value.
	**/
	public static function throwsAny(callback:Void->Void):Void {
		var threw = false;
		try {
			callback();
		} catch (error:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw);
	}

	/**
		Asserts that the callback throws a non-null value of the expected type.
	**/
	public static function throwsType(callback:Void->Void, expectedType:Class<Dynamic>):Void {
		var caught = capture(callback);
		Assert.notNull(caught);
		Assert.isTrue(Std.isOfType(caught, expectedType));
	}
}