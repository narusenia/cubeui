// The part of the HarfBuzz C API that text uses.
module text::hb;

const CInt MEMORY_MODE_READONLY = 1;

struct GlyphInfo { uint codepoint, mask, cluster, var1, var2; }
struct GlyphPosition { int x_advance, y_advance, x_offset, y_offset, private_var; }
struct FontExtents { int ascender, descender, line_gap; int[9] reserved; }

extern fn void* blob_create(char* data, uint length, CInt mode, void* user_data, void* destroy) @cname("hb_blob_create");
extern fn void blob_destroy(void* blob) @cname("hb_blob_destroy");
extern fn void* face_create(void* blob, uint index) @cname("hb_face_create");
extern fn void face_destroy(void* face) @cname("hb_face_destroy");
extern fn uint face_get_upem(void* face) @cname("hb_face_get_upem");
extern fn uint face_get_glyph_count(void* face) @cname("hb_face_get_glyph_count");
extern fn void* font_create(void* face) @cname("hb_font_create");
extern fn void font_destroy(void* font) @cname("hb_font_destroy");
extern fn bool font_get_h_extents(void* font, FontExtents* extents) @cname("hb_font_get_h_extents");
extern fn void* buffer_create() @cname("hb_buffer_create");
extern fn void buffer_destroy(void* buffer) @cname("hb_buffer_destroy");
extern fn void buffer_add_utf8(void* buffer, char* text, CInt length, uint offset, CInt item_length) @cname("hb_buffer_add_utf8");
extern fn void buffer_guess_segment_properties(void* buffer) @cname("hb_buffer_guess_segment_properties");
extern fn GlyphInfo* buffer_get_glyph_infos(void* buffer, uint* length) @cname("hb_buffer_get_glyph_infos");
extern fn GlyphPosition* buffer_get_glyph_positions(void* buffer, uint* length) @cname("hb_buffer_get_glyph_positions");
extern fn void shape(void* font, void* buffer, void* features, uint count) @cname("hb_shape");
