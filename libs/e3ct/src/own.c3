// Owned values: something that must be freed, with one owner that frees it or hands it on. In builds with safety
// checks a ledger of numbered owners stops the program when a copy frees it twice, or uses it after a free or a move.
module e3ct;
import std::collections::list, std::thread;

<* Where a value was made, for the message when it is misused. *>
struct Place {
	String file;
	String function;
	int line;
}

<* What became of an owner in the ledger. *>
enum OwnerState : char {
	LIVE,
	FREED,
	MOVED,
}

struct Owner @private {
	OwnerState state;
	Place made;
}

// Owner numbers start at 1, so 0 is an owner that was never made. Not freed: it lives as long as the program,
// outside the allocator that tests check for leaks.
// shortcut: the ledger keeps every owner, about 40 bytes each, to name a misuse long after; reuse ended entries when a
// long-running program in a build with safety checks makes millions of owners
List{Owner} ledger @private;
Mutex ledger_lock @private;

fn void init_ledger() @init @private {
	ledger.init(&allocators::LIBC_ALLOCATOR);
	ledger.push({ });
	ledger_lock.init()!!;
}

<* A new owner in the ledger, live, of a value made at `made`; its number. *>
fn uint add_owner(Place made) {
	ledger_lock.lock();
	defer ledger_lock.unlock();
	ledger.push({ LIVE, made });
	return (uint)ledger.len() - 1;
}

<* Stop the program unless owner `id` is live; `action` names what was tried, such as "use". *>
fn void check_owner(uint id, String action) {
	ledger_lock.lock();
	defer ledger_lock.unlock();
	stop_unless_live(id, action);
}

<* End owner `id` as `state` after checking it is live; `action` names what was tried. Its place. *>
fn Place end_owner(uint id, OwnerState state, String action) {
	ledger_lock.lock();
	defer ledger_lock.unlock();
	stop_unless_live(id, action);
	ledger[id].state = state;
	return ledger[id].made;
}

fn void stop_unless_live(uint id, String action) @private {
	if (!id) abort("e3ct: %s of an owner that was never made", action);
	Owner o = ledger[id];
	if (o.state == LIVE) return;
	abort(
		"e3ct: %s of a value already %s, made at %s:%d in %s",
		action,
		o.state == FREED ? "freed" : "moved",
		o.made.file,
		o.made.line,
		o.made.function
	);
}

<* Own `value`, made here: `Own{Doc*} doc = e3ct::own(new_doc());`. Free it once with `free`, or `move` it on. *>
macro own(value) => own_at{$Typeof(value)}(value, { $$FILE, $$FUNC, $$LINE });

module e3ct <Type>;

<*
 The one owner of `value`, which must be freed: a heap pointer from `mem`, a `String` from `mem`, or a value with a
 `free` method. Copies share the owner: freeing one ends them all. In builds without safety checks it is only `Type`.
*>
struct Own {
	Type value; // read it with `get`, which checks the owner; reading the field skips the check
	uint owner @if(env::COMPILER_SAFE_MODE); // its number in the ledger
}

<* An owner of `value`, made at `made`; `e3ct::own` fills the place in. *>
fn Own own_at(Type value, Place made) {
	$if env::COMPILER_SAFE_MODE:
		return { value, e3ct::add_owner(made) };
	$else
		return { value };
	$endif
}

<* The value. In builds with safety checks, stops the program when it was freed or moved. *>
fn Type Own.get(&self) {
	$if env::COMPILER_SAFE_MODE:
		e3ct::check_owner(self.owner, "use");
	$endif
	return self.value;
}

<*
 Free the value: its `free` method, `String.free(mem)` or `mem::free`, then empty this owner. In builds with safety
 checks, stops the program when a copy already freed or moved it.
*>
fn void Own.free(&self) {
	$if env::COMPILER_SAFE_MODE:
		e3ct::end_owner(self.owner, FREED, "free");
	$endif
	$switch:
		$case Type::typeid == String::typeid:
			self.value.free(mem);
		$case Type::kind == POINTER:
			// a heap value with a free method frees what it holds, then goes itself
			$if $defined(self.value.free()):
				if (self.value) self.value.free();
			$endif
			mem::free(self.value);
		$case $defined(self.value.free()):
			self.value.free();
		$default:
			$error "Own holds a heap pointer, a String or a value with a free method";
	$endswitch
	self.value = { };
}

<*
 Hand the value to a new owner and empty this one: `Own{Doc*} kept = doc.move();`. In builds with safety checks,
 this owner and its copies stop the program when they use, free or move it again.
*>
fn Own Own.move(&self) {
	Own moved = { .value = self.value };
	$if env::COMPILER_SAFE_MODE:
		moved.owner = e3ct::add_owner(e3ct::end_owner(self.owner, MOVED, "move"));
	$endif
	self.value = { };
	return moved;
}
