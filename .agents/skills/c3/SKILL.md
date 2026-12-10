---
name: c3
description: Write, read, fix and build C3 code (c3-lang.org, c3c 0.8.x) without falling back on C, Rust, Zig, Go or C++ habits. Use whenever a task touches .c3 / .c3i files, project.json for c3c, the c3c compiler, or the C3 standard library — before writing any C3, and when a c3c error needs explaining.
---

# C3 (c3c 0.8.x)

C3 looks like C but is not C. Most mistakes come from guessing syntax or stdlib APIs from another language. Everything here was verified with c3c 0.8.6.

## Workflow

1. Before writing, read the reference for each feature you use (table below). Do not guess an API: check `references/stdlib.md`, then the installed stdlib (`$(dirname $(which c3c))/lib/std`, or `c3c --version` → `Installed directory`).
2. After writing, check it: `c3c compile -C file.c3` (one file) or `c3c build` in a project. Run with `c3c compile-run file.c3 -- args`.
3. When c3c reports an error, search `examples/errors/` for the message: each file there is a wrong habit, its fix, and the exact error text (`grep -rl "<message part>" examples/errors`).

## Where to look

| Topic | Read |
|---|---|
| Functions, statements, `switch`, modules and imports, naming rules | `references/syntax.md` |
| Integer types, casts, structs, enums, arrays and slices, strings, `alias` / `typedef`, `any` | `references/types.md` |
| Optionals `T?`, faults (`excuse`), `!` `!!` `??`, `if (catch ...)`, `defer` | `references/errors-optionals.md` |
| Heap, allocators, temp allocator and `@pool`, arenas, leak checks | `references/memory-allocators.md` |
| `<* *>` doc contracts, `@require` / `@ensure`, `assert` | `references/contracts.md` |
| Generics `{}`, methods, interfaces, operator overloading | `references/generics.md` |
| Macros, `$if` / `$for`, reflection, attributes, `@feat` | `references/macros.md` |
| `c3c` commands, `project.json`, tests, libraries, calling C | `references/c3c-cli.md` |
| io, String / DString, List / HashMap, files and paths, process, json, threads | `references/stdlib.md` |

A project skeleton that builds and tests is in `templates/project/`.

## Idiomatic shape

```c3
module idioms;
import std::io, std::collections::list;

excuse PARSE_FAILED;                       // a fault; not an enum, not an exception

struct Counter { int total; }
fn void Counter.add(&self, int n) => self.total += n;   // method: fn Type.name(&self)

fn int? parse(String s)                    // `int?` = int or a fault
{
	int? n = s.to_int();
	if (catch n) return PARSE_FAILED~;     // `~` turns a fault into an optional result
	return n;
}

fn void main()
{
	List{int} values;                      // generics use {}, not <>
	defer values.free();
	foreach (s : (String[]){ "1", "2", "3" }) values.push(parse(s)!!);
	Counter c;
	foreach (v : values) c.add(v);
	io::printfn("total %d", c.total);
	if (catch err = parse("x")) io::printfn("failed: %s", err == PARSE_FAILED);
	@pool()                                // temp allocations freed at the end of the block
	{
		io::printn("a".tconcat("-").tconcat("b"));
	};
}
```

Full version: `examples/smoke/idioms.c3`.

## Habits that break C3

Each line: wrong habit → correct C3. Exact errors are in `examples/errors/`.

### Declarations and statements

- C function `int f(int a)` → `fn int f(int a)`. Short body: `fn int f(int a) => a + 1;`
- `int a[3];` → `int[3] a;`. `int a, b = 4;` → one variable per declaration (`int a, b;` without initializers is fine)
- Closures → lambdas capture nothing: `fn (x) => x * 2` takes its types from the target alias; pass state as a parameter (`examples/syntax/lambdas.c3`)
- An `else if` chain on one value → `switch (v) { case a: ... case b: ... }`: cases may be runtime values, the first match wins
- `list[list.len() - 1]` → `list[^1]` (works on `List` too). Element loops to fill or copy → `a[0..1] = 7;`, `a[2..3] = b[..];`
- A method named like a field (`fn float Foo.width(&self)` beside `float width`) fails: `already has a field with the same name`. For a builder with methods named as the fields, wrap the struct as an `inline` member (`struct FooB { inline Foo foo; }`): its methods may take the fields' names, and it converts to `Foo` where one is taken. There `$defined(v.width)` also finds the inner field; test for the method with `$defined(FooB.$eval("width"))`
- `var x = 1;` in a normal `fn` → write the type. `var` only works in macros and lambdas
- `p->x` → `p.x` (`.` dereferences pointers)
- `if (c) a(); else { ... }` → braces on every branch once there is an `else`; `else if` needs braces too, and `} else foreach (...) {` fails: wrap the loop in `else { }`
- `switch` cases do not fall through; use `nextcase;` to fall through. Not `fallthrough`
- `for (int i = 0, j = 0; ...)` → `for (int i = 0, int j = 0; ...)`
- `do x(); while (c);` → `do { x(); } while (c);`: a do loop needs braces
- No comma operator: `(n++, x)` fails with `Expected ')'.`; call a helper that does both (`examples/errors/comma_operator.c3`)
- `@private` on a method is ignored (a warning): make a private helper a function, `fn void helper(Foo* self) @private`
- No overloading of functions or methods: use different names, default arguments, or a macro
- Calling a generic function or macro from inside another generic module → give its parameters: `entity::create{Cell}(ctx, v)`; inference from the assigned type does not work there
- Named arguments must be in declaration order: `f(w: 4, h: 5)`
- Functions from other modules need their last module name: `io::printn`, `geom::area()`. Methods do not: `list.push(x)`
- Do not name a type `List`, `HashMap` or another std type in a submodule (tests too): it hides the std type in the parent module
- Constants are `UPPER_CASE`, types `PascalCase`, functions and variables `snake_case`; the compiler enforces it
- Type names are not variable names: `bool any`, `Element* short` fail (`A type cannot be used as a variable name`)
- `@private` does not reach submodules (tests in `foo::x_test` cannot name a private type of `foo`); a generic type cannot be aliased without parameters, but `module foo <Type>;` may sit beside `module foo;` (`references/generics.md`)
- `@private` functions are private to the module, not the file: the same name in two files of one module clashes

### Types and conversions

- Mixed-width or int→float arithmetic often needs an explicit cast: `(long)a + b`, not `long g = a + b;`
- Narrowing needs a cast: `(uint)x`. Sizes and lengths are signed `sz` (`usz` still exists)
- Arrays do not decay to pointers: `&arr` or `arr[..]` for a slice
- C `m[2][3]` is C3 `int[3][2] m`. `int[2][3]` is three `int[2]`
- `0777` is decimal 777 (no octal shorthand); use `0o777`
- `int c = 0xFF000000;` fails (`out of range for 'int'`): a hex literal above `int::max` is a `uint`. Use `uint`, or `(int)0xFF000000`
- `.` dereferences `Foo*` and `Foo**`, not `Foo***`: write `(*ppp).x`
- Vectors: `iv < jv` → `iv.comp_lt(jv)` (`==` gives one bool). Blend with `a.lerp(b, t)` on float vectors (`math::lerp` is private); `math::clamp(v, (float[<4>])0, (float[<4>])255)` needs vector bounds. `.length()`, `.dot`, `.normalize`, `.sum()` exist (`examples/types/vector_math.c3`)
- Flag sets → a bitstruct of bools: `a | b`, `a & b`, `~a`, `a == b` work on it (structs have no `==`)
- A loop over `Enum::values` to find a value by an associated field → `Status::lookup_field(code, 404)`, which returns `Status?`
- Enum values: `Color.RED` or `RED`, not `Color::RED`. No `enum { A = 1 }`: use `constset` for explicit values. Convert with `.ordinal` / `(int)e` / `(Color)n`
- A character or number passed where a constset is taken needs a cast, even for `: inline uint`: `key_of((Key)'s')`
- Data per enum value → associated values, not a parallel table or a `switch`: `enum Icon : (String svg) { CHECK { $embed("check.svg") } }`, read `Icon.CHECK.svg`
- Type properties use `::`: `int::max`, `Foo::size`, `Color::values`. Not `sizeof(Foo)`, `Foo.sizeof`, `int.max`
- C's `typedef` is `alias`. C3's `typedef` makes a distinct type (literals need a cast unless `@constinit`)
- `String` is a slice (`char[]`), not NUL-terminated. `ZString` is the C string; convert with `(ZString)s` / `z.str_view()`
- A positional struct initializer lists every field, and cannot be mixed with `.field = value`: `{ 100, 2 }` for a three-field struct fails; write `{ .duration = 100, .ease = 2 }`
- Rust `Default` / field defaults `int a = 3;` / `Foo::default()` → none exist (`default` is a keyword, a method needs `self`). Keep defaults in a module constant and splat it first: `{ ...FOO_DEFAULT, .b = 0 }` (an explicit 0 overrides)
- `?:` and `??` bind tighter than `+ -`: `w ?: a - b` is `(w ?: a) - b`; write `w ?: (a - b)`
- `"a" + "b"` does not exist: `s.tconcat(t)`, `string::tformat(...)`, or a `DString`
- `"\u{e9}"` → `"\u00e9"` (four hex digits) or `"\U0001F600"` (eight)
- `Duration` (std::time) is microseconds and a distinct type: `530 * time::MS`, `(Duration)0`

### Errors and optionals

- No exceptions, no `try { }`, no Rust `?`, no Zig `try expr`. A function that can fail returns `T?`
- Declare faults with `excuse A, B;` (older code: `faultdef`). Not `enum E : fault`
- Return a fault with `return A~;` (the `~` is required)
- Propagate with `f()!` (only inside a function that itself returns an optional). Force with `f()!!`. Default with `f() ?? 0`
- Unwrap: `if (try v = f())` / `if (catch err = f())`. `if (opt)` is an error
- `if (catch x = f()) return;` binds the fault, not the value: write `T? x = f(); if (catch x) return;`, then `x` is the value
- `if (a && catch f())` fails: `catch` is the whole condition. Nest the `if`s, or use `@catch(f())` inside an expression
- `@catch(f()) != null` fails (`You cannot cast 'void*' to 'fault'`): test a failure with `!@ok(f())`, or one fault with `@catch(f()) == NEG`
- An optional result cannot be ignored: handle it or `(void)f();`
- `main` cannot return an optional

### Memory

- Allocation functions take an allocator: `string::format(mem, ...)`, `s.split(mem, ",")`, `file::load(mem, path)`. `mem` is the heap. The `t`-prefixed versions use the temp allocator: `tformat`, `tsplit`, `tconcat`, `treadline`, `file::load_temp`
- `int x = @pool() => f();` does not exist: assign inside `@pool() { ... };`. `fn T f() => @pool() { ... }` is fine, with no `;` after the body
- Temp allocations must happen inside `@pool() { ... };` (note the `;`) or they live until program exit. Do not return temp memory out of its `@pool`
- `mem::new(Foo)` returns `Foo*`; free with `free(p)`. Heap `String`s are freed with `s.free(mem)` or `free(s)`. Containers: `.free()`; `defer` it

### Generics, methods, interfaces

- `List{int}`, not `List<int>`. Generic functions are never inferred from arguments: `sum{int}(list)`
- Declare type parameters as `<Type>` style names (not single letters); value parameters `UPPER_CASE`
- No `impl`, `trait`, `this`. Methods: `fn void Foo.bar(&self)`; call `foo.bar()` or `Foo.bar(&foo)`
- Interfaces: `interface Shape { fn double area(); }`, implement with `struct Circle (Shape) { ... }` and mark each implementing method `@dynamic`. Store `&circle` in a `Shape`; never `Shape*`
- Operators: `fn Vec Vec.add(self, Vec o) @operator(+)`; define `==` and `<`, not `!=`
- Every function of a generic module is compiled for every instance, used or not: gate the ones that need more of `Type` with `@if($defined(Type.method))`
- A `return` inside a macro's `$if` does not drop the code after `$endif`, which is still checked: put the other case in `$else` (`examples/errors/macro_ct_if_return.c3`). A pointer type has no `::typeid` literal (`Canvas*::typeid` fails); compare a parameter's `.type.inner == Canvas::typeid`
- A generic instantiated over a struct inside that struct's own fields (a self handle) must not gate declarations with `@if($defined(Type.method))`: c3c reports "Recursive definition" depending on file order. Put the `$if` inside the function body instead (`examples/errors/generic_if_self_reference.c3`)
- Generic modules of one name (`gen <Type>` and `gen <Type, Arg>`) share a namespace: the same function name in both `would shadow a previous declaration`
- `$$LINE` / `$$FILE` in a macro called from another macro are the outermost call's: state keyed by call site needs another tie-breaker
- Function pointers convert only between identical signatures: assign a method to a typed alias to check its shape at compile time
- A method as a value: `&Foo.bar` is a function pointer (`$Typeof(f)::kind == FUNC`); its self type is `$Typefrom($Typeof(f)::params[0].type.inner)`
- No static or associated methods (`fn Foo Foo.make()` fails): use a module function `foo_make()` or a constant
- A method's parameter type by reflection: `$Typefrom($Typeof(&Foo.update)::params[2].type)` (`params` counts `self`)
- A macro's return type cannot name a `$Type` parameter: leave it out and return a typed local

### Macros and compile time

- Macros that take `#expr` or a trailing body are named `@name`
- A macro with a normal parameter is not constant in a `const` initializer (`The expression must be a constant value.`), even with constant arguments. For both constant and runtime arguments take `long #n` and mark it `@safemacro` (no `@` in the name needed); `$n` takes constants only
- `$eval` of a built name resolves where the macro is written, not at the caller: a library cannot find the caller's constants by name
- `$assert cond : "msg";`, not `$assert(cond, "msg")`. `$for ...: ... $endfor`, no braces
- An empty `$case A:` shares the next `$case`'s body: to do nothing for one value, leave it to `$default:` (`examples/macros/ct_switch_empty_case.c3`)
- No top-level `$if`: mark declarations with `@feat(NAME)`
- A wrapper that forwards a format string is not checked unless it has `@format(index)`; the index counts `self` in a method: `macro void Cx.textf(&self, String format, ...) @format(1)`
- Per-field data for reflection → `@tag("unit", "px")` on members, read in `$foreach $m : T::members:` with `$m.has_tag`, `$m.get_tag`, `$m.name`, `value.$m`. A `$foreach` body is not a scope: wrap locals in `{ }` (`examples/macros/tag_members.c3`)
- Startup and shutdown code → `fn void f() @init(1024)` / `@finalizer` (best effort; larger numbers run later)
- `$assignable(v, T)` (in the docs) does not exist → `$defined(T x = v)`. `@assert_always` and `::paramsof` do not exist either (`::params`)
- `$stringify(param)` of a normal macro parameter gives its name (`"method"`). For the caller's text take the argument through `...` and use `$stringify($vaarg[0])`; it survives forwarding with `...$vaarg`

### stdlib and tooling

- `io::printn` (line), `io::printfn` (formatted line), `io::print`, `io::printf`. Not `println`, `printf` without `io::`
- `%d` for every integer type (no `%u`, `%lu`); `%s` for strings and anything printable. Format strings are checked at compile time
- `%s` on a struct prints `<struct type:..., addr:...>`. Give the type `fn sz? T.to_format(&self, Formatter* f) @dynamic` (`sz?`, with `import std::io`), or list fields with `$foreach $m : T::members:` and `value.$m`
- A `DString`'s `str_view()` points into the builder: `copy(alloc)` it to keep it; freeing the view crashes
- No `equals_ignore_case`: `a.compare_to_ignore_case(b) == 0`
- `sort::quicksort(&list, cmp)`: pass a list by pointer. Also builtins after `import std::sort`: `insertionsort`, `mergesort` (stable), `binarysearch`, `is_sorted`. These builtins win over an imported module's function of the same name: call yours qualified (`qbui::is_sorted(runs)`)
- Your own worker pool → `std::thread::ThreadPool` (0.8.4; only `FixedThreadPool` is deprecated): `init(mem, n)!`, `add_task(&f, arg)!`, `destroy()` / `destroy_now()`. Shared counters → `Atomic{int}` (`import std::atomic`) (`examples/stdlib/thread_pool.c3`)
- Hand-written ASCII ranges and UTF-8 bit tests → `c.is_upper()`, `is_digit()`, `to_lower()`; `conv::is_cont(b)`. `(double)d / 1_000_000` on a `Duration` → `d.to_sec()`, `d.to_ms()`; `nanos.to_duration()`
- Declaring AppKit, Metal or CoreGraphics constants and structs by hand → `std::os::macos` (`NSEventType`, `NSEventModifierFlags`), `std::os::macos::cg` (`CGRect`), `std::os::darwin` (`MTLPixelFormat`), `std::os::darwin::cf`
- `@nodiscard` works on functions too: give it to functions that return memory the caller must free
- Debug builds: `-D VMEM_TEMP` crashes on a temp allocation used after its `@pool`; `"trap-on-wrap": true` in project.json (not a CLI flag) panics on integer overflow, unsigned too, so it also stops at intended wraps such as FNV hashing (`Integer multiplication overflow`), std's included: impractical for code that hashes; `--sanitize=address` works on macOS
- `mem` is per thread, and tests track it on the test thread only: free on the thread that allocated
- `Thread.create` keeps a pointer to the `Thread`: create it where it stays, not in a local pushed into a list later
- In `module x @test;` every function is a test: put helpers with parameters in another module section
- A file with several `module` sections: code appended at the end belongs to the last one
- `test::eq(x, 4)` with an unsigned `x` fails when tests build (`values must be equatable`): `test::eq(x, (uint)4)`
- Calling C: one `@link("A.framework", "B.framework")` per module, not one per library; a C global is `extern void* name @cname("sym");`
- `s.len` is a field, not `s.len()`
- `math::min` / `math::max` / `math::clamp` take one type: `math::max(w, 0f)` for a float `w`, not `math::max(w, 0)`
- `io::printn(3.75)` prints `3.750000`; use `io::printfn("%.2f", x)` for a fixed format
- `import std::thread;` (not `threads`), `import std::collections::list;` / `std::collections::map;`
- `c3c build` writes executables to `out/` unless `project.json` sets `"output"`
- Program arguments after `--`: `c3c compile-run main.c3 -- a b`
- A function wholly in assembly (a stack switch) → `fn ... @naked @noinline @feat(AARCH64)` whose body is one text `asm` statement in a raw string; on x64 wrap Intel syntax in `.intel_syntax noprefix` ... `.att_syntax prefix`, gated `@feat(X86_64 & !WIN32)` and `@feat(X86_64 & WIN32)`. Check another target's assembly with `c3c compile-only --target windows-x64 --obj-out dir` and a `main` that calls it: only modules `main` uses are emitted (`examples/cli/naked_asm.c3`)
- One test in a child process: run the test program with `--test-filter name` and a variable set with `env::set_var` and `INHERIT_ENV`; a crash gives exit status 1. Its own path: `env::executable_path()` (macOS only), `libc::readlink("/proc/self/exe", ...)` on Linux, `win32::getModuleFileNameA(null, (Win32_LPSTR)&buf, buf.len)` on Windows; `import std::os::win32` compiles everywhere
- `vm::alloc(size, PROTECTED)` only reserves on Windows: `vm::commit(ptr, len)` before writing (a guard page is the part left uncommitted)

## Docs versus compiler

The online docs lag behind the compiler in places. Where they disagree, trust c3c 0.8.6 and this skill. Current names since 0.8.5: `excuse`, `constset`, `attrmacro`, `@feat` / `$feat` (older: `faultdef`, `constdef`, `attrdef`, top-level `@if`, `$feature`). Removed: `distinct`, `def`, `.nameof`. Doc examples that do not compile: `$assignable`, `@assert_always`, `::paramsof`, `allocator::new` (use `alloc::new`), `int[4].len` (use `int[4]::len`), `typedef Foo = int; Foo f = 0;` (needs a cast).

## Re-verifying

`bash examples/check.sh` compiles and runs every example and checks every error example against the installed c3c. Run it after upgrading c3c.
