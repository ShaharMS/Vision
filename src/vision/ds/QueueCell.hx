package vision.ds;

#if (flash || cpp) @:generic #end
/**
	A value and its two links in a Queue. The next link leads toward older cells, and previous leads toward newer ones.
**/
class QueueCell<T> {
	/** Neighbor toward the newest end of the queue. **/
	public var previous:QueueCell<T>;

	public var value:T;

	/** Neighbor toward the oldest end of the queue. **/
	public var next:QueueCell<T>;

	/**
		Stores the value and the supplied links. Use null at either end of the list.
	**/
	public function new(value:T, next:QueueCell<T>, previous:QueueCell<T>) {
		this.previous = previous;
		this.value = value;
		this.next = next;
	}

	/** Returns the value carried by this cell. **/
	@:to @:noCompletion public function getValue():T {
		return value;
	}
}