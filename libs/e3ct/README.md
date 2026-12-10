# e3ct

e3ct (read "effect") makes failure, ownership and the lifetime of temporary memory visible in C3 code, with checks in builds with safety checks that cost nothing in release builds. It does not import qbui, so it can be split out.

So far it has absent values: an optional, such as a handle's lookup, worked on without forcing it.

```c3
e3ct::@with(h.try_get(cx); Doc* doc) {   // runs only when the handle is live
	doc.size++;
};
e3ct::@with(find(id), FAULT; Doc* doc) { ... }!;   // or pass the fault on
Doc* d = e3ct::@or_else(find(id), &empty);
int? size = e3ct::@map(find(id), fn int(Doc* d) => d.size);
```

An absent value is skipped by default; `OnAbsent` chooses `LOG` (a warning in builds with safety checks), `FAULT` (the call carries the fault) or `STOP` (the program stops, as `!!` does).

```sh
c3ro test -p e3ct
```
