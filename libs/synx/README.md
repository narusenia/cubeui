# synx

Coroutines for C3. It does not import qbui, so it can be split out.

So far it has the low layer: a `Fiber` runs a function on a stack of its own, which `suspend` stops and `resume` goes on with. Stacks are reserved from the system with a guard page below (256 KiB by default, of which only the touched pages take memory), so an overflow stops the program. Stacks are switched by a naked function per calling convention: AAPCS64 (macOS and Linux on arm64), System V x64 (Linux) and Windows x64, which also moves the stack's bounds in the thread information block.

```c3
fn void count(void* arg) {
	Fiber* self = arg;
	for (int i = 0; i < 3; i++) {
		io::printfn("%d", i);
		self.suspend();
	}
}

Fiber f;
f.init(&count, &f)!!;
defer f.free();
while (!f.done) f.resume(); // prints 0, 1 and 2, one for each resume
```

```sh
c3ro test -p synx
```
