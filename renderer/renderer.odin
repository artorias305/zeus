package renderer

import "../editor"
import "core:strings"
import "core:text/edit"
import "core:unicode/utf8"
import rl "vendor:raylib"

COLOR_SELECTION :: rl.Color{60, 90, 150, 255}

Renderer :: struct {
	font:        rl.Font,
	font_size:   f32,
	line_height: f32,
	char_width:  f32,
}

init :: proc(font: rl.Font, font_size: f32, dpi_scale: f32) -> Renderer {
	char_size := rl.MeasureTextEx(font, "M", font_size, 0)

	return Renderer {
		font = font,
		font_size = font_size,
		line_height = font_size * 1.25,
		char_width = char_size.x,
	}
}

destroy :: proc(rend: ^Renderer) {
	rl.UnloadFont(rend.font)
	rend^ = {}
}

draw :: proc(rend: ^Renderer, ed: ^editor.Editor) {
	text := strings.to_string(ed.buffer.builder)
	visible_lines := int(f32(rl.GetScreenHeight()) / rend.line_height)
	lo, hi := edit.sorted_selection(&ed.state)

	for i in 0 ..< visible_lines {
		line_index := ed.first_view_line + i
		if line_index >= len(ed.lines) {
			break
		}

		line := ed.lines[line_index]
		line_text := text[line.start:line.end]
		y := f32(i) * rend.line_height

		if lo != hi {
			draw_selection(rend, text, line, line_text, y, lo, hi)
		}

		if len(line_text) > 0 {
			cstr := strings.clone_to_cstring(line_text, context.temp_allocator)
			rl.DrawTextEx(rend.font, cstr, {0, y}, rend.font_size, 0, rl.WHITE)
		}
	}

	draw_cursor(rend, ed, text, visible_lines)
}

draw_selection :: proc(
	rend: ^Renderer,
	text: string,
	line: editor.Line,
	line_text: string,
	y: f32,
	lo, hi: int,
) {
	line_has_newline := line.end < len(text) && text[line.end] == '\n'
	text_overlap := lo < line.end && hi > line.start
	newline_overlap := line_has_newline && lo <= line.end && hi > line.end

	if !text_overlap && !newline_overlap {
		return
	}

	sel_start := clamp(lo, line.start, line.end)
	sel_end := clamp(hi, line.start, line.end)

	x1 := editor.text_width(rend.font, rend.font_size, line_text[:sel_start - line.start])
	x2 := editor.text_width(rend.font, rend.font_size, line_text[:sel_end - line.start])

	if newline_overlap {
		x2 += rend.char_width
	}

	rl.DrawRectangleRec({x1, y, x2 - x1, rend.line_height}, COLOR_SELECTION)
}

draw_cursor :: proc(rend: ^Renderer, ed: ^editor.Editor, text: string, visible_lines: int) {
	caret := clamp(ed.state.selection[0], 0, len(text))
	line_index := editor.line_index_at_offset(ed, caret)

	if line_index < ed.first_view_line || line_index >= ed.first_view_line + visible_lines {
		return
	}

	line := ed.lines[line_index]
	line_text := text[line.start:line.end]
	caret_in_line := clamp(caret, line.start, line.end) - line.start
	x := editor.text_width(rend.font, rend.font_size, line_text[:caret_in_line])
	y := f32(line_index - ed.first_view_line) * rend.line_height
	block_width := rend.char_width

	if caret_in_line < len(line_text) {
		it := utf8.decode_grapheme_iterator_make(line_text[caret_in_line:])
		_, grapheme, ok := utf8.decode_grapheme_iterate(&it)
		if ok {
			width := editor.text_width(rend.font, rend.font_size, grapheme.text)
			if width > 0 {
				block_width = width
			}
			rl.DrawRectangleRec({x, y, block_width, rend.line_height}, rl.WHITE)
			char_text := strings.clone_to_cstring(grapheme.text, context.temp_allocator)
			rl.DrawTextEx(rend.font, char_text, {x, y}, rend.font_size, 0, rl.BLACK)
			return
		}
	}

	rl.DrawRectangleRec({x, y, block_width, rend.line_height}, rl.WHITE)
}
