package vision.ds;

/**
	Represents a queue, as a doubly linked list.
**/
#if (flash || cpp) @:generic #end
/**
	A first-in, first-out queue stored as a doubly linked list. The first field
	holds the newest cell, and following next links leads toward the oldest cell.
	Enqueue pushes at the newest end. Dequeue traverses to the oldest end and
	removes it. Iteration visits newest to oldest.
**/
class Queue<T> {
	public var length(default, null):Int = 0;
	public var first:QueueCell<T>;
	public var last(get, set):QueueCell<T>;

	/**
		Creates a new `Queue` with 0 elements. 
		
		use `enqueue()`/`dequeue()` to add/remove elements.
	**/
	public function new() {}

	/**
		Returns an iterator following next links from the newest value toward the oldest.
	**/
	public function iterator():Iterator<T> {
		var nextCell = first;
		return {
			hasNext: function() {
				return nextCell != null;
			},
			next: function() {
				var currentCell = nextCell;
				nextCell = currentCell.next;
				return currentCell.value;
			}
		};
	}

	/**
		Removes and returns the oldest value. Call only when length is positive. Traverses the list to find the oldest cell.
	**/
	public function dequeue():T {
		var oldestCell = last;
		var oldestValue = oldestCell.value;
		// Handle the case where this is the only element
		if (oldestCell.previous == null) {
			first = null;
		} else {
			oldestCell.previous.next = null;
		}
		length--;
		return oldestValue;
	}

	/**
		Adds a value at the newest end in constant time and returns it.
	**/
	public function enqueue(value:T):T {
		if (first == null) {
			first = new QueueCell(value, null, null);
			length++;
			return value;
		}
		first.previous = new QueueCell(value, first, null);
		first = first.previous;
		length++;
		return value;
	}

	/**
		Whether or not this `Queue` contains `value`.

		This function iterates over the elements from the end of the queue to the start,
		and checks for equality using standard equality (`==`).

		@param value the value to check with
		@returns Whether or not `value` is present in this `Queue`.
	**/
	public function has(value:T):Bool {
		var processed:QueueCell<T> = first;

		if (processed == null)
			return false;

		while (processed.next != null) {
			if (processed.value == value)
				return true;
			processed = processed.next;
		}
		return processed.value == value;
	}

	/**
		Returns a `String` representation of this `Queue`, for example:

		```haxe
		var queue = new Queue<Int>();
		queue.enqueue(5);
		queue.enqueue(7);
		queue.enqueue(4);
		trace(queue.toString());
		```
		
		Outputs:

		```txt
		[4 -> 7 -> 5]
		```
	**/
	public function toString():String {
		var description = "[";
		var processed:QueueCell<T> = first;

		while (processed.next != null) {
			description += '${processed.value} -> ';
			processed = processed.next;
		}
		description += '${processed.value}]';
		return description;
	}

	/**
		Traverses next links to the oldest cell. Call with a nonempty queue.
	**/
	function get_last():QueueCell<T> {
		var processed:QueueCell<T> = first;

		while (processed.next != null) {
			processed = processed.next;
		}
		return processed;
	}

	/**
		Returns the supplied cell after traversing to the oldest cell. The current implementation only reassigns its local reference.
	**/
	function set_last(value:QueueCell<T>):QueueCell<T> {
		var processed:QueueCell<T> = first;

		while (processed.next != null) {
			processed = processed.next;
		}
		processed = value;
		return value;
	}
}
