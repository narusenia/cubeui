# ADR-0008: Text with HarfBuzz first, then native per OS

- Status: Accepted
- Date: 2026-12-04

## Context

Fonts are complex; shaping should not be written in-house. Dependencies should stay few. Linux has no OS text API like CoreText or DirectWrite; its native stack is fontconfig, FreeType and HarfBuzz.

## Decision

- `text/` has a text interface; the first implementation uses HarfBuzz only (loading, shaping, glyph outlines) and rasterizes outlines with cubeui's own rasterizer into an atlas
- Line breaking, including Japanese rules, is cubeui's own
- Native implementations follow the drawing stages: CoreText on macOS (v0.4), FreeType and fontconfig with HarfBuzz on Linux (v0.5), DirectWrite on Windows (v0.6)
- The HarfBuzz-only implementation stays for headless tests and where no native implementation exists
- `text/` does not import cubeui
- Rejected: HarfBuzz and FreeType everywhere (one more dependency on macOS and Windows)
- Rejected: native from the start (same reason as ADR-0006)

## Consequences

- No hinting until the native implementations; small text on 1x monitors is slightly blurry (limitations)
- Native and HarfBuzz implementations must stay within a metric threshold, set when work starts (TBD)
