# e3ct

e3ct (read "effect") makes failure, ownership and the lifetime of temporary memory visible in C3 code, with checks in builds with safety checks that cost nothing in release builds. It does not import qbui, so it can be split out.

It has three parts.

Absent values: an optional, such as a handle's lookup, worked on without forcing it.

```c3
e3ct::@with(h.try_get(cx); Doc* doc) {   // runs only when the handle is live
	doc.size++;
};
e3ct::@with(find(id), FAULT; Doc* doc) { ... }!;   // or pass the fault on
Doc* d = e3ct::@or_else(find(id), &empty);
int? size = e3ct::@map(find(id), fn int(Doc* d) => d.size);
```

An absent value is skipped by default; `OnAbsent` chooses `LOG` (a warning in builds with safety checks), `FAULT` (the call carries the fault) or `STOP` (the program stops, as `!!` does).

Owned values: `Own{T}` holds a heap pointer, a `String` or a value with a `free` method, with one owner that frees it or hands it on.

```c3
Own{Doc*} doc = e3ct::own(new_doc());
Own{Doc*} kept = doc.move();   // doc is empty now
kept.get().size++;
kept.free();                   // Doc.free, String.free(mem) or mem::free, as the contents need
```

In builds with safety checks a ledger of numbered owners, guarded by a mutex, stops the program when a copy frees the value a second time, or uses, frees or moves it after a free or a move, with the place the value was made and a stack trace. In builds without them `Own{T}` is only `T`; `mise run check:e3ct-release` checks that.

Temporary lifetimes: `e3ct::@pool` is the standard `@pool` that, in builds with safety checks, keeps the generations of the live pools of the thread, and `Temp{T}` remembers the pool it was made in.

```c3
Temp{String} name;
e3ct::@pool() {
	name = e3ct::temp(string::tformat("row %d", i));
	draw(name.get());   // fine, here and in pools nested in this one
};
name.get();             // stops the program: its pool ended
```

A standard `@pool` inside an e3ct pool has no generation, so values made there count for the e3ct pool around it: a read after the inner pool ended is missed, never stopped wrongly.

```sh
c3ro test -p e3ct
```
