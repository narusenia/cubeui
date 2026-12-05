# ADR-0023: Icons are rasterized into the atlas, canvases are drawn as triangles

- Status: Accepted
- Date: 2026-12-05

## Context

The renderer draws rounded rectangles in a shader and cuts glyphs and images from an atlas; glyphs are rasterized on the CPU. Vector paths (REQ-GFX-006) serve icons (REQ-GFX-011), which keep their shape and are drawn many times, and canvases (REQ-GFX-012), such as charts, whose shapes change as their data does.

## Decision

- Icons are rasterized on the CPU into anti-aliased masks in the atlas, as glyphs are, and cached by shape and size; they need no new pipeline
- Canvases are cut into triangles on the CPU and drawn on the GPU in a new pipeline, with a band along the edges for anti-aliasing, so a canvas that changes every frame needs no new rasterizing
- Both read the same path type
- Rejected: the atlas for everything (a large canvas that changes every frame would be rasterized again each frame)
- Rejected: triangles for everything (icons are small and drawn often; the atlas draws them as one quad each)

## Consequences

- Two ways to fill a path to keep and test; reference images cover both
- The native backends (v0.5 to v0.7) must provide the triangle pipeline as well as the quad pipeline
