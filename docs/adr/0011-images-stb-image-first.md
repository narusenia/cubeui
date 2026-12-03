# ADR-0011: Images with stb_image first

- Status: Accepted
- Date: 2026-12-04

## Context

v0.1 needs PNG images (REQ-GFX-005). PNG decoding needs inflate.

## Decision

- Start with a vendored stb_image and replace it with cubeui's own decoder later (ADR-0005); when is TBD
- Rejected: OS image APIs (ImageIO, WIC); little gain from OS differences for images

## Consequences

- stb_image is vendored until it is replaced (limitations)
