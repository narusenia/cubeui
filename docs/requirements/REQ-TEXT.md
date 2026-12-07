# TEXT requirements (Fonts, shaping, glyph drawing, text input and IME)

## REQ-TEXT-001: Font loading

| Item | Value |
|------|-------|
| ID | REQ-TEXT-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Load TTF and OTF fonts; one font in v0.1
- The first implementation uses HarfBuzz for loading, shaping and glyph outlines (ADR-0008)

### Acceptance criteria

- [x] A bundled font loads and its glyph metrics match expected values (unit test)

### Dependencies

- None

## REQ-TEXT-002: Glyph atlas

| Item | Value |
|------|-------|
| ID | REQ-TEXT-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Glyph outlines are rasterized by qbui's own rasterizer into an atlas and drawn on the GPU; no hinting (see limitations)

### Acceptance criteria

- [x] A glyph is rasterized once and reused from the atlas afterwards (unit test counting rasterizations)

### Dependencies

- REQ-GFX-002

## REQ-TEXT-003: Latin and Japanese text, line wrapping

| Item | Value |
|------|-------|
| ID | REQ-TEXT-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Show Latin and Japanese text and wrap lines, including Japanese line-breaking rules (kinsoku), with qbui's own line breaker
- `.nowrap` keeps text on one line; `.ellipsis` also keeps it no wider than its parent allows and ends it with "…" where it does not fit

### Acceptance criteria

- [x] `examples/text_demo` shows English and Japanese text, and changing the width moves the wrap points (snapshot)

### Dependencies

- REQ-TEXT-001
- REQ-STYLE-003

## REQ-TEXT-004: Fallback fonts

| Item | Value |
|------|-------|
| ID | REQ-TEXT-004 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- Characters missing from the chosen font are drawn with a fallback font (Japanese, emoji)
- The font and its fallbacks form one chain (`text::Font`): characters a font lacks are shaped with the next font that has them, and each glyph names the font it came from
- Fallbacks an app adds come first (`app.add_fallback_font(path)`, `app.add_system_fallback_font(name)`); when none has a character, an installed font the OS picks for it is added to the chain (`app.set_system_fallback(false)` turns this off)
- Installed fonts load by name: `app.load_system_font("Hiragino Sans")` takes a family, full or PostScript name; without a loaded font, `run` uses the system's interface font

### Acceptance criteria

- [x] A character missing from the chosen font is shown through a fallback font (`libs/text/test/fallback_test.c3`; Korean, Thai and Hebrew in `examples/text_demo`)
- [x] An installed font loads by its family name on macOS, Linux and Windows

### Dependencies

- REQ-TEXT-001

## REQ-TEXT-005: Text input field

| Item | Value |
|------|-------|
| ID | REQ-TEXT-005 |
| Priority | Must |
| Stage | v0.2 |
| Status | Draft |

### Description

- Caret, selection, copy and paste
- A press places the caret, a drag or a shift-press selects, two presses select a word and three the whole text; Option+arrows (Ctrl+arrows off macOS) move by word and Option+Backspace deletes one; Cmd+Z undoes and Cmd+Shift+Z redoes, typed text undoing as one step
- `TextField` is an entity made with `kit::text_field` (in `qbui::kit` since v0.7) and placed with `cx.view`; it takes the focus when pressed or reached with Tab, and its text is read with `text()`
- Typed text arrives as TEXT events, apart from key events, so Shift, keyboard layouts and input methods decide the characters; editing keys come from the field's keymap (REQ-INPUT-005), which an app can bind over
- The caret blinks with a timer (REQ-CORE-009) while the field has the focus; the clipboard is the system's through the backend

### Acceptance criteria

- [x] In `examples/input`, typing, selecting, copying and pasting work

### Dependencies

- REQ-TEXT-003
- REQ-INPUT-003

## REQ-TEXT-006: IME

| Item | Value |
|------|-------|
| ID | REQ-TEXT-006 |
| Priority | Must |
| Stage | v0.2 |
| Status | Draft |

### Description

- Show the composition string inside the field and place the candidate window near the caret
- The backend's text input is on while the focused entity shows an element with `.text_caret`, and the input method places its candidates by that element; COMPOSE events carry the composition, which the field shows at the caret and which holds the keys until it is committed

### Acceptance criteria

- [x] With the macOS Japanese input method, the composition string appears inside the field and the candidate window appears near the caret

### Dependencies

- REQ-TEXT-005

## REQ-TEXT-007: macOS native text (CoreText)

| Item | Value |
|------|-------|
| ID | REQ-TEXT-007 |
| Priority | Should |
| Stage | v0.5 |
| Status | Draft |

### Description

- A CoreText implementation behind the same text interface as the HarfBuzz one (ADR-0008)
- The interface is `text::Face`; `text::Engine` picks the implementation, CoreText by default on macOS, and the HarfBuzz one stays for every OS
- Threshold: for a font without optical sizes (Noto Sans JP), vertical metrics are equal and line widths differ by at most 0.5%; checked by `libs/text/test/engine_test.c3`

### Acceptance criteria

- [x] `examples/text_demo` is shown with the CoreText implementation, and metrics differ from the HarfBuzz implementation by no more than the threshold above

### Dependencies

- REQ-TEXT-003
- REQ-GFX-007

## REQ-TEXT-008: Windows native text (DirectWrite)

| Item | Value |
|------|-------|
| ID | REQ-TEXT-008 |
| Priority | Should |
| Stage | v0.6 |
| Status | Draft |

### Description

- A DirectWrite implementation behind the same text interface
- Installed fonts are found through DirectWrite (family names, the interface font, the system fallback); HarfBuzz shapes and measures, DirectWrite rasterizes glyphs in grayscale, variable fonts at the weight set

### Acceptance criteria

- [x] `examples/text_demo` is shown with the DirectWrite implementation, within the same threshold as REQ-TEXT-007 (Windows CI; metrics and widths are HarfBuzz's, `libs/text/test/engine_test.c3`)

### Dependencies

- REQ-TEXT-003
- REQ-GFX-009

## REQ-TEXT-009: Linux native text (HarfBuzz, FreeType, fontconfig)

| Item | Value |
|------|-------|
| ID | REQ-TEXT-009 |
| Priority | Should |
| Stage | v0.6 |
| Status | Draft |

### Description

- On Linux the native stack is HarfBuzz for shaping, FreeType for rasterizing with hinting, and fontconfig for finding system fonts
- The HarfBuzz-only implementation stays as the default where no native implementation exists and for headless tests
- `text::Engine.FREETYPE`, the default on Linux, keeps HarfBuzz for opening, shaping and metrics, so they equal the HarfBuzz implementation's; FreeType (libfreetype opened at run time) draws glyph bitmaps with the hint style and auto-hinter fontconfig sets for the font file; checked by `libs/text/test/engine_test.c3`

### Acceptance criteria

- [x] `examples/text_demo` is shown with this implementation on Linux, within the same threshold as REQ-TEXT-007

### Dependencies

- REQ-TEXT-003
- REQ-GFX-008
