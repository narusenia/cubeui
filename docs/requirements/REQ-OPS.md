# OPS requirements (Repository, tasks, tests, CI, distribution and documentation)

## REQ-OPS-001: c3ro workspace

| Item | Value |
|------|-------|
| ID | REQ-OPS-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- The repository is a c3ro workspace: a root `c3ro.json` with members and one `c3ro.lock` (ADR-0001)

### Acceptance criteria

- [x] From a fresh clone, `mise install && mise run test` passes (CI does this on every push)

### Dependencies

- None

## REQ-OPS-002: mise tools and tasks

| Item | Value |
|------|-------|
| ID | REQ-OPS-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- mise pins the tools (c3c 0.8.6) and holds the tasks (`build`, `test`, `check:*`)

### Acceptance criteria

- [x] From a fresh clone, `mise install && mise run test` passes (CI does this on every push)

### Dependencies

- REQ-OPS-001

## REQ-OPS-003: Boundary checks

| Item | Value |
|------|-------|
| ID | REQ-OPS-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Members meant to be split out (`libs/flex/`, `libs/text/`, `libs/rope/`, `libs/lucide/`) do not import qbui; the dependency direction of ADR-0012 holds

### Acceptance criteria

- [x] `mise run check:deps` fails on a boundary violation

### Dependencies

- REQ-OPS-001

## REQ-OPS-004: CI

| Item | Value |
|------|-------|
| ID | REQ-OPS-004 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- GitHub Actions on macOS, Linux and Windows, on pushes to branches and to main; Windows runs the members below `qbui` until its backend exists

### Acceptance criteria

- [x] CI runs `mise run test` on every push

### Dependencies

- REQ-OPS-002

## REQ-OPS-005: Usable as a c3ro git dependency

| Item | Value |
|------|-------|
| ID | REQ-OPS-005 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Other projects add qbui as a c3ro git dependency

### Acceptance criteria

- [x] A scaffold project in another directory runs `c3ro add` and an equivalent of `examples/hello` works

### Dependencies

- REQ-OPS-001

## REQ-OPS-006: API documentation and standalone examples

| Item | Value |
|------|-------|
| ID | REQ-OPS-006 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- The public API is documented and the examples run on their own, so qbui is usable as a library without reading its internals (a pain point of gpui)
- A reference for application authors in `docs/reference/`, one page per area, with examples that compile

### Acceptance criteria

- [x] Every example works as its README says (`mise run test:examples`)
- [x] `docs/reference/` covers entities, elements, styles, animation, themes, input, the App and testing, and its first app compiles

### Dependencies

- None

## REQ-OPS-007: Benchmarks

| Item | Value |
|------|-------|
| ID | REQ-OPS-007 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- Measure start-up time, frame time, memory and binary size

### Acceptance criteria

- [x] `mise run bench` prints the numbers

### Dependencies

- REQ-DBG-003

## REQ-OPS-008: Performance targets

| Item | Value |
|------|-------|
| ID | REQ-OPS-008 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Targets on the reference Mac (Apple silicon): smallest app at most 6 MiB, start-up to the first frame at most 300 ms in a release build, peak memory of `examples/style` at most 100 MiB, CPU time of a frame with 1000 rows of text at most 8 ms, and of a frame of a uniform list of 100 000 rows scrolled to a new place
- `mise run bench` fails when a target is missed; CI runs it and only warns, as shared runners vary
- The 300 ms start-up target is confirmed after finding where the current second goes: it is the first launch of a new binary, which macOS checks; later launches of `examples/style` reach their first frame in about 150 ms in its debug build

### Acceptance criteria

- [x] The targets are written in the docs, and the benchmarks fail when a target is missed

### Dependencies

- REQ-OPS-007

## REQ-OPS-009: Libraries for plain c3c in releases

| Item | Value |
|------|-------|
| ID | REQ-OPS-009 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- Publishing a GitHub Release attaches `qbui-<tag>-<target>.zip`, whose `lib/qbui.c3l` holds every library, so a project without c3ro builds with c3c alone (`.github/workflows/release.yml`, `mise run package:release`)
- `c3ro package --bundle` packs the qbui libraries and the recipe-built HarfBuzz, with its static library, into that one library
- c3c does not load the libraries a library depends on, so one library holding them all lets an app list only `qbui`

### Acceptance criteria

- [x] In CI, `examples/hello` builds with c3c alone against the zip's library, listing only `qbui` and draws a frame
- [x] The v0.2.0 release has the zip attached

### Dependencies

- REQ-OPS-004, REQ-OPS-005
