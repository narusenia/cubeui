# ADR-0009: Shaders in Slang, generated output committed

- Status: Accepted
- Date: 2026-12-04

## Context

SDL_GPU and the native backends need shaders in different formats: MSL for Metal, SPIR-V for Vulkan, HLSL / DXBC for Direct3D 11. Users should also be able to write their own shaders (REQ-GFX-013).

## Decision

- Shaders are written once in Slang and converted to each format
- The converted output is committed; `mise run shaders` regenerates it, and CI checks that the output matches the sources
- Users who write custom shaders use Slang too
- Rejected: writing each shader per API (three copies to keep in step)
- Rejected: converting at the user's build time (adds a build dependency for every user)

## Consequences

- Users who only use cubeui do not need Slang; users who write shaders do
