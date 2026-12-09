# ADR-0044: Markdown parsed in a member without qbui, drawn by the kit

- Status: Accepted
- Date: 2026-12-09

## Context

An agent's chat shows replies written in Markdown while they stream in (REQ-KIT-007). Parsing Markdown needs no window, font or entity, and tools that are not qbui apps, such as a test or a converter, could use it. Streamed text must not be parsed again from the start for every few characters.

## Decision

- The parser is the workspace member `libs/markdown` (module `markdown`), with no dependencies and no import of qbui, like `libs/flex` and `libs/rope`. The kit depends on it and draws a document with `kit::@markdown`; `qbui_kit` → `markdown` joins the dependency graph.
- A document is a list of blocks, each holding its text with the markup taken out and spans (strong, emphasis, code, link, strike) over it, so a view draws a block as one styled text with runs.
- `Document.append(text)` parses again from the start of the last block only: in the supported subset, text added at the end can change only the block it continues, and an unclosed code fence is code to the end.
- The subset is the part replies use: ATX headings, paragraphs, fenced code, quotes, bulleted, numbered and task lists nested by indentation, tables, thematic breaks and inline strong, emphasis, code, links, strikethrough and escapes. Setext headings, HTML, reference links, images and lazy list continuation across blank lines are left out.
- Rejected: a C library such as md4c or cmark through a c3ro recipe (a build step on three systems for a few hundred lines, and their callbacks or trees would still be turned into spans); parsing inside the kit (tools without qbui could not use it).

## Consequences

- Strong and emphasis look different only when the app gives bold and italic fonts in `kit::MarkdownLook`; without them strong text takes the text color.
- Text is drawn block by block, so a selection cannot span blocks yet.
