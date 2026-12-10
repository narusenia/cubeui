// Temporary lifetimes: values in temp memory that know their pool. In builds with safety checks each thread keeps the
// generations of its live e3ct pools, and a Temp read after its pool ended stops the program.
module e3ct;

const int MAX_POOLS @private = 64;

tlocal ulong[MAX_POOLS] live_pools @private; // generations of the live pools, innermost last
tlocal int pool_depth @private;
tlocal ulong pools_made @private;

<*
 The standard `@pool`, which in builds with safety checks also records that the temp values made in it live until it
 ends: `e3ct::@pool() { Temp{String} t = e3ct::temp(string::tformat("%d", n)); ... };`
*>
macro void @pool(sz reserve = 0; @body) {
	$if env::COMPILER_SAFE_MODE:
		enter_pool();
		defer pool_depth--;
	$endif
	mem::@pool(reserve) {
		@body();
	};
}

fn void enter_pool() @private {
	// shortcut: a fixed depth of nested pools, enough for the call chains seen so far; grow it when one aborts here
	if (pool_depth == MAX_POOLS) abort("e3ct: more than %d pools nested", MAX_POOLS);
	live_pools[pool_depth++] = ++pools_made;
}

<* The generation of the innermost live e3ct pool of the thread; 0 outside every one. *>
fn ulong current_pool() => pool_depth ? live_pools[pool_depth - 1] : 0;

<* Whether the pool of `generation` has not ended; 0, outside every pool, lives as long as the thread. *>
fn bool pool_alive(ulong generation) {
	if (!generation) return true;
	for (int i = pool_depth - 1; i >= 0; i--) {
		if (live_pools[i] <= generation) return live_pools[i] == generation;
	}
	return false;
}

<*
 A value in temp memory, made here, which knows the e3ct pool around it: `Temp{String} t = e3ct::temp(text);`. A
 standard pool inside that e3ct pool counts as the e3ct pool, so reads after it ended are missed, never wrongly stopped.
*>
macro temp(value) => lifetime::temp_at{$Typeof(value)}(value, { $$FILE, $$FUNC, $$LINE });

module e3ct::lifetime <Type>;
import e3ct;

<* A value in the temp memory of a pool. In builds without safety checks it is only `Type`. *>
struct Temp {
	Type value; // read it with `get`, which checks the pool; reading the field skips the check
	ulong pool @if(env::COMPILER_SAFE_MODE); // the generation of the pool it was made in
	Place made @if(env::COMPILER_SAFE_MODE);
}

<* A Temp of `value`, in the current pool, made at `made`; `e3ct::temp` fills the place in. *>
fn Temp temp_at(Type value, Place made) {
	$if env::COMPILER_SAFE_MODE:
		return { value, e3ct::current_pool(), made };
	$else
		return { value };
	$endif
}

<* The value. In builds with safety checks, stops the program when its pool has ended. *>
fn Type Temp.get(&self) {
	$if env::COMPILER_SAFE_MODE:
		if (!e3ct::pool_alive(self.pool)) {
			abort(
				"e3ct: temp value read after its pool ended, made at %s:%d in %s",
				self.made.file,
				self.made.line,
				self.made.function
			);
		}
	$endif
	return self.value;
}
