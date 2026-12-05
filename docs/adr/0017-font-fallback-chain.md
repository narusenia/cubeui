# ADR-0017: Fallback fonts form a chain, ending with the fonts the OS picks

- Status: Accepted
- Date: 2026-12-05

## Context

The bundled font (Noto Sans JP) covers Latin and Japanese, so Korean, Thai, Hebrew and many symbols showed the missing glyph. An app could ship more fonts, but no app can ship one for every script. Each OS knows which installed font draws a character (CoreText's `CTFontCreateForString`, fontconfig, DirectWrite's font fallback), and gpui asks it. Apps also want to name an installed font ("Hiragino Sans") instead of shipping a file.

## Decision

- A `text::Font` heads a chain of fallbacks it owns. Shaping runs with the first font; each run of missing glyphs is shaped again with the next font, and so on, so each glyph carries the font it came from. The atlas key includes the font's place in the chain
- Fallbacks the app adds (`add_fallback_font`, `add_system_fallback_font`) come first. When the chain still lacks a character, the OS is asked for a font that has it, which is added to the end of the chain; this is on by default and `set_system_fallback(false)` turns it off
- Installed fonts are found through the OS (`text::system`, CoreText on macOS) and loaded by family, full or PostScript name
- Font files are mapped by HarfBuzz instead of read into memory, so a large installed collection costs no memory until its glyphs are used

## Consequences

- Text in any script the system can draw shows without app code; the first frame that meets a new script loads a font
- What a fallback looks like depends on the fonts installed, so reference images keep to the bundled font
- `text` links CoreText and CoreFoundation on macOS; every OS needs its own lookup
- The considered alternative, an explicit list only, was kept as the first part of the chain rather than the whole of it
