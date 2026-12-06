// The part of the HarfBuzz C API that text uses.
module text::hb;

const uint NAME_ID_POSTSCRIPT = 6;

struct GlyphInfo {
	uint codepoint, mask, cluster, var1, var2;
}
struct GlyphPosition {
	int x_advance, y_advance, x_offset, y_offset, private_var;
}
struct FontExtents {
	int ascender, descender, line_gap;
	int[9] reserved;
}

extern fn void* blob_create_from_file_or_fail(ZString path) @cname("hb_blob_create_from_file_or_fail");
extern fn uint face_count(void* blob) @cname("hb_face_count");
extern fn void blob_destroy(void* blob) @cname("hb_blob_destroy");
extern fn void* face_create(void* blob, uint index) @cname("hb_face_create");
extern fn void face_destroy(void* face) @cname("hb_face_destroy");
extern fn uint face_get_upem(void* face) @cname("hb_face_get_upem");
extern fn uint face_get_glyph_count(void* face) @cname("hb_face_get_glyph_count");
extern fn uint ot_name_get_utf8(
	void* face,
	uint name_id,
	void* language,
	uint* size,
	char* text
) @cname("hb_ot_name_get_utf8");
extern fn void* font_create(void* face) @cname("hb_font_create");
extern fn void font_destroy(void* font) @cname("hb_font_destroy");
extern fn bool font_get_h_extents(void* font, FontExtents* extents) @cname("hb_font_get_h_extents");
extern fn void* buffer_create() @cname("hb_buffer_create");
extern fn void buffer_destroy(void* buffer) @cname("hb_buffer_destroy");
extern fn void buffer_add_utf8(
	void* buffer,
	char* text,
	CInt length,
	uint offset,
	CInt item_length
) @cname("hb_buffer_add_utf8");
const uint DIRECTION_LTR = 4;
const uint DIRECTION_RTL = 5;
extern fn void buffer_set_direction(void* buffer, uint direction) @cname("hb_buffer_set_direction");
extern fn void buffer_guess_segment_properties(void* buffer) @cname("hb_buffer_guess_segment_properties");
extern fn GlyphInfo* buffer_get_glyph_infos(void* buffer, uint* length) @cname("hb_buffer_get_glyph_infos");
extern fn GlyphPosition* buffer_get_glyph_positions(void* buffer, uint* length) @cname("hb_buffer_get_glyph_positions");
extern fn void shape(void* font, void* buffer, void* features, uint count) @cname("hb_shape");

<* hb_ot_color_layer_t *>
struct ColorLayer {
	uint glyph;
	uint color_index; // 0xFFFF: the text color
}

const uint METRICS_UNDERLINE_SIZE = 0x756E6473; // 'unds'
const uint METRICS_UNDERLINE_OFFSET = 0x756E646F; // 'undo'
extern fn void ot_metrics_get_position_with_fallback(
	void* font,
	uint tag,
	int* position
) @cname("hb_ot_metrics_get_position_with_fallback");
extern fn bool ot_color_has_layers(void* face) @cname("hb_ot_color_has_layers");
extern fn bool ot_color_has_png(void* face) @cname("hb_ot_color_has_png");
extern fn uint ot_color_glyph_get_layers(
	void* face,
	uint glyph,
	uint start,
	uint* count,
	ColorLayer* layers
) @cname("hb_ot_color_glyph_get_layers");
extern fn uint ot_color_palette_get_colors(
	void* face,
	uint palette,
	uint start,
	uint* count,
	uint* colors
) @cname("hb_ot_color_palette_get_colors");
extern fn void* ot_color_glyph_reference_png(void* font, uint glyph) @cname("hb_ot_color_glyph_reference_png");
extern fn char* blob_get_data(void* blob, uint* length) @cname("hb_blob_get_data");

<* hb_feature_t *>
struct Feature {
	uint tag;
	uint value;
	uint start;
	uint end;
}

struct GlyphExtents {
	int x_bearing, y_bearing, width, height;
}
struct DrawState {
	CInt path_open;
	float path_start_x, path_start_y, current_x, current_y;
} // only the public head of hb_draw_state_t

alias MoveToFn = fn void(void* dfuncs, void* data, DrawState* st, float x, float y, void* user);
alias QuadraticToFn = fn void(
	void* dfuncs,
	void* data,
	DrawState* st,
	float cx,
	float cy,
	float x,
	float y,
	void* user
);
alias CubicToFn = fn void(
	void* dfuncs,
	void* data,
	DrawState* st,
	float c1x,
	float c1y,
	float c2x,
	float c2y,
	float x,
	float y,
	void* user
);
alias ClosePathFn = fn void(void* dfuncs, void* data, DrawState* st, void* user);

extern fn bool font_get_glyph_extents(
	void* font,
	uint glyph,
	GlyphExtents* extents
) @cname("hb_font_get_glyph_extents");
extern fn void font_draw_glyph(void* font, uint glyph, void* dfuncs, void* data) @cname("hb_font_draw_glyph");
extern fn void* draw_funcs_create() @cname("hb_draw_funcs_create");
extern fn void draw_funcs_destroy(void* dfuncs) @cname("hb_draw_funcs_destroy");
extern fn void draw_funcs_make_immutable(void* dfuncs) @cname("hb_draw_funcs_make_immutable");
extern fn void draw_funcs_set_move_to_func(
	void* dfuncs,
	MoveToFn f,
	void* user,
	void* destroy
) @cname("hb_draw_funcs_set_move_to_func");
extern fn void draw_funcs_set_line_to_func(
	void* dfuncs,
	MoveToFn f,
	void* user,
	void* destroy
) @cname("hb_draw_funcs_set_line_to_func");
extern fn void draw_funcs_set_quadratic_to_func(
	void* dfuncs,
	QuadraticToFn f,
	void* user,
	void* destroy
) @cname("hb_draw_funcs_set_quadratic_to_func");
extern fn void draw_funcs_set_cubic_to_func(
	void* dfuncs,
	CubicToFn f,
	void* user,
	void* destroy
) @cname("hb_draw_funcs_set_cubic_to_func");
extern fn void draw_funcs_set_close_path_func(
	void* dfuncs,
	ClosePathFn f,
	void* user,
	void* destroy
) @cname("hb_draw_funcs_set_close_path_func");

struct Variation {
	uint tag;
	float value;
}
const uint TAG_WGHT = 0x77676874; // 'wght'
extern fn void font_set_variations(void* font, Variation* variations, uint count) @cname("hb_font_set_variations");
<* The variation coordinates of `font` in fvar axis order, normalized to 2.14 fixed point; none for a static font. *>
extern fn int* font_get_var_coords_normalized(void* font, uint* length) @cname("hb_font_get_var_coords_normalized");
