# ADR-0048: e3ct, a library that makes failure, ownership and lifetimes visible in C3

- Status: Accepted
- Date: 2026-12-10

## Context

C3 checks that an optional is handled, but not that a handle is still alive, who frees a value, or that temporary memory is not used after its `@pool` ends. qbui shows the cost: 68 forced unwraps (`!!`) of handles in the kit, which crash when a handle went stale; 936 `@pool` scopes whose rule "do not return temp memory out of the pool" is kept by hand, and two fixes for temp memory freed per render and per event; fixes for buffers and fonts freed twice or never.

## Decision

- e3ct (read "effect") is a workspace member `libs/e3ct/` that never imports qbui, like synx (ADR-0047). qbui uses it; synx does not depend on it until its API settles. Both may move to repositories of their own later.
- Its first version has three parts, each a way of writing the effect plainly plus checks in debug builds where the compiler cannot help; in release builds the checks are gone and the types cost what their contents cost.
  - Failure: `e3ct::@with(optional; T* v) { ... }` runs its body only when the value is there, with `or_else` and `map` for optionals and handles. An absent value is skipped by default, since a stale handle is normal in a UI; `on_absent:` logs it in debug builds, returns a fault, or stops as `!!` does.
  - Ownership: `Own{T}` holds anything that must be freed, a heap pointer, a `String` or a type with a `free` method. `free` calls the right one and `move` empties the source. In debug builds each `Own` gets a number in a ledger guarded by one mutex; freeing a copy a second time, or using one after it was freed or moved, stops the program. The ledger is keyed by number, not address, so reused memory is not mistaken.
  - Lifetimes: `e3ct::@pool` wraps the standard `@pool` and, in debug builds, keeps a stack of the generations of the pools alive on the thread. `Temp{T}` records the innermost generation when it is made and stops the program when it is read after that pool ended. The standard pool reuses its allocator object and has no generation, so it cannot be told apart by address.
- Violations of ownership and lifetimes stop the program with a message, where the value was made, and a stack trace, as a failed `@require` does: going on would read freed memory and fail somewhere unrelated.
- Rejected: algebraic effect handlers first (C3's types cannot tell which effects are unhandled, so they would not make code safer yet; they may come later on synx's stacks); a boxed `any` for erased values (C3's `any` already carries its type); must-use results (C3's optionals already must be handled, and `(void)` is written on purpose); guessing temp lifetimes from the allocator's use count (false alarms and misses); asking for a pool generation in the standard library before e3ct shows it is useful.

## Consequences

- Pool scopes inside libraries that do not use e3ct are not counted: values made there are taken for the outer pool's, so a violation there is missed, never reported falsely.
- qbui moves to e3ct in v0.11, as a stage of its own, since it touches most of the code; its result is counted as forced unwraps removed and violations found by the existing tests.
