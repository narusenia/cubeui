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

- Glyph outlines are rasterized by cubeui's own rasterizer into an atlas and drawn on the GPU; no hinting (see limitations)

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

- Show Latin and Japanese text and wrap lines, including Japanese line-breaking rules (kinsoku), with cubeui's own line breaker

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

### Acceptance criteria

- [ ] A character missing from the chosen font is shown through a fallback font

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

### Acceptance criteria

- [ ] In `examples/input`, typing, selecting, copying and pasting work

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

### Acceptance criteria

- [ ] With the macOS Japanese input method, the composition string appears inside the field and the candidate window appears near the caret

### Dependencies

- REQ-TEXT-005

## REQ-TEXT-007: macOS native text (CoreText)

| Item | Value |
|------|-------|
| ID | REQ-TEXT-007 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- A CoreText implementation behind the same text interface as the HarfBuzz one (ADR-0008)

### Acceptance criteria

- [ ] `examples/text_demo` is shown with the CoreText implementation, and metrics differ from the HarfBuzz implementation by no more than a threshold (TBD when work starts)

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

### Acceptance criteria

- [ ] `examples/text_demo` is shown with the DirectWrite implementation, within the same threshold as REQ-TEXT-007

### Dependencies

- REQ-TEXT-003
- REQ-GFX-009

## REQ-TEXT-009: Linux native text (HarfBuzz, FreeType, fontconfig)

| Item | Value |
|------|-------|
| ID | REQ-TEXT-009 |
| Priority | Should |
| Stage | v0.5 |
| Status | Draft |

### Description

- On Linux the native stack is HarfBuzz for shaping, FreeType for rasterizing with hinting, and fontconfig for finding system fonts
- The HarfBuzz-only implementation stays as the default where no native implementation exists and for headless tests

### Acceptance criteria

- [ ] `examples/text_demo` is shown with this implementation on Linux, within the same threshold as REQ-TEXT-007

### Dependencies

- REQ-TEXT-003
- REQ-GFX-008
