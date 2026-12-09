# E3CT requirements (e3ct, failure, ownership and lifetimes)

e3ct (read "effect") makes failure, ownership and the lifetime of temporary memory visible in C3 code, with checks in debug builds that cost nothing in release builds. It is the workspace member `libs/e3ct/`, which never imports qbui (ADR-0048).

## REQ-E3CT-001: Absent values

| Item | Value |
|------|-------|
| ID | REQ-E3CT-001 |
| Priority | Should |
| Stage | v0.10 |
| Status | Draft |

### Description

- `e3ct::@with(optional; T* v) { ... }` runs its body only when the value is there; `or_else` and `map` work on optionals and on handles that may be stale
- An absent value is skipped by default; `on_absent:` chooses to log it in debug builds, return a fault, or stop

### Acceptance criteria

- [ ] Unit test: the body runs with the value when it is there and not otherwise, and each `on_absent` choice does what it says

### Dependencies

- None

## REQ-E3CT-002: Owned values

| Item | Value |
|------|-------|
| ID | REQ-E3CT-002 |
| Priority | Should |
| Stage | v0.10 |
| Status | Draft |

### Description

- `Own{T}` holds a heap pointer, a `String` or a value with a `free` method; `free` frees it the right way and `move` hands it on, leaving the source empty
- In debug builds a ledger of numbered owners, safe across threads, stops the program on a second free of a copy, a use after free, or a use after move, saying where the value was made; release builds keep only the contents

### Acceptance criteria

- [ ] Unit test: `free` calls the contents' own `free` or frees the pointer, and `move` empties the source
- [ ] Tests in a child process: a second free of a copy, a use after free and a use after move each stop the program with the place the value was made
- [ ] A release build of an `Own{T}` has the size of `T`

### Dependencies

- None

## REQ-E3CT-003: Temporary lifetimes

| Item | Value |
|------|-------|
| ID | REQ-E3CT-003 |
| Priority | Should |
| Stage | v0.10 |
| Status | Draft |

### Description

- `e3ct::@pool` is the standard `@pool` that, in debug builds, keeps the generations of the pools alive on the thread
- `Temp{T}` records the pool it was made in and stops the program when it is read after that pool ended; values made under a pool that is not e3ct's count for the e3ct pool around it

### Acceptance criteria

- [ ] Unit test: a `Temp` read inside its pool, or inside a pool nested in it, passes
- [ ] A test in a child process: a `Temp` read after its pool ended stops the program

### Dependencies

- None

## REQ-E3CT-004: qbui on e3ct

| Item | Value |
|------|-------|
| ID | REQ-E3CT-004 |
| Priority | Should |
| Stage | v0.11 |
| Status | Draft |

### Description

- qbui's pools are e3ct's, its forced unwraps of handles become `@with` where an absent value is normal, and values it hands over to be freed are `Own`
- The result is counted: forced unwraps removed, and violations the existing tests find

### Acceptance criteria

- [ ] Every test passes on macOS, Linux and Windows with qbui on e3ct, in debug and release builds
- [ ] The roadmap records the forced unwraps removed and the violations found, and each violation is fixed

### Dependencies

- REQ-E3CT-001
- REQ-E3CT-002
- REQ-E3CT-003
