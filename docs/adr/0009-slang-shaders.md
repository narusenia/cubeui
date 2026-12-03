# ADR-0009: Shaders in Slang, generated output committed

- Status: Accepted
- Date: 2026-12-04

## Context

SDL_GPU and the native backends need shaders in different formats: MSL for Metal, SPIR-V for Vulkan, HLSL / DXBC for Direct3D 11. Users should also be able to write their own shaders (REQ-GFX-013).

## Decision

- Shaders are written once in Slang and converted to each format
- The converted output is committed; `mise run shaders` regenerates it, and CI checks that the output matches the sources (`mise run check:shaders`)
- The output is written as C3 string constants (`backend/sdl3/src/shaders/*.c3`), because a c3ro source library only carries `.c3` files, so `$embed` of a separate shader file fails once the backend is used as a dependency
- Only MSL is generated while the SDL3 backend runs on macOS only
- Users who write custom shaders use Slang too
- Rejected: writing each shader per API (three copies to keep in step)
- Rejected: converting at the user's build time (adds a build dependency for every user)

## Consequences

- Users who only use cubeui do not need Slang; users who write shaders do
