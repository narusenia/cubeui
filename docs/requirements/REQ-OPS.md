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

- Members meant to be split out (`flex/`, `text/`) do not import cubeui; the dependency direction of ADR-0012 holds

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

- GitHub Actions on macOS, on pushes to branches and to main; Linux and Windows are added with their backends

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

- Other projects add cubeui as a c3ro git dependency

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

- The public API is documented and the examples run on their own, so cubeui is usable as a library without reading its internals (a pain point of gpui)

### Acceptance criteria

- [x] Every example works as its README says (`mise run test:examples`)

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

- Set numeric targets from the v0.1 measurements

### Acceptance criteria

- [ ] The targets are written in the docs, and the benchmarks fail when a target is missed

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

- Publishing a GitHub Release attaches `cubeui-<tag>-<target>.zip`, whose `lib/` holds every library as `<name>.c3l`, so a project without c3ro builds with c3c alone (`.github/workflows/release.yml`, `mise run package:release`)
- The cubeui libraries come from `c3ro package`; SDL3 and HarfBuzz are the recipe-built libraries, with their static libraries inside
- c3c finds a library by its file name and does not load the libraries a library depends on, so the files carry no version and an app lists all of them

### Acceptance criteria

- [ ] In CI, `examples/hello` builds with c3c alone against the zip's libraries and draws a frame
- [ ] The v0.2.0 release has the zip attached

### Dependencies

- REQ-OPS-004, REQ-OPS-005
