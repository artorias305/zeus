package renderer

import "../editor"
import "../syntax"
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
	highlighter: syntax.Highlighter,
	language:    syntax.Language,
}

init :: proc(font: rl.Font, font_size: f32, dpi_scale: f32) -> Renderer {
	return Renderer {
		font = font,
		font_size = font_size,
		line_height = font_size * 1.25,
		char_width = rl.MeasureTextEx(font, "M", font_size, 0).x,
		highlighter = syntax.init(),
		language = .Plain,
	}
}

destroy :: proc(rend: ^Renderer) {
	syntax.destroy(&rend.highlighter)
	rl.UnloadFont(rend.font)
	rend^ = {}
}

draw :: proc(rend: ^Renderer, ed: ^editor.Editor) {
	text := strings.to_string(ed.buffer.builder)
	syntax.update(&rend.highlighter, text, rend.language, ed.buffer.revision)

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

		draw_line_tokens(rend, text, line, line_index, y)
	}

	draw_cursor(rend, ed, text, visible_lines)
}

draw_line_tokens :: proc(
	rend: ^Renderer,
	text: string,
	line: editor.Line,
	line_index: int,
	y: f32,
) {
	if line.start == line.end {
		return
	}

	for tok in syntax.line_tokens(&rend.highlighter, line_index) {
		start := clamp(tok.start, line.start, line.end)
		end := clamp(tok.end, line.start, line.end)
		if start >= end {
			continue
		}

		draw_text_range(rend, text, line, start, end, y, color_for_kind(tok.kind))
	}
}

draw_text_range :: proc(
	rend: ^Renderer,
	text: string,
	line: editor.Line,
	start, end: int,
	y: f32,
	color: rl.Color,
) {
	i := start
	for i < end {
		if text[i] == '\t' {
			i += 1
			continue
		}
		piece_start := i
		for i < end && text[i] != '\t' {
			i += 1
		}

		x := editor.text_width(rend.font, rend.font_size, text[line.start:piece_start])
		cstr := strings.clone_to_cstring(text[piece_start:i], context.temp_allocator)
		rl.DrawTextEx(rend.font, cstr, {x, y}, rend.font_size, 0, color)
	}
}

color_for_kind :: proc(kind: syntax.Kind) -> rl.Color {
	switch kind {
	case .Plain:
		return rl.WHITE
	case .Keyword:
		return {197, 134, 192, 255}
	case .String:
		return {206, 145, 120, 255}
	case .Comment:
		return {106, 153, 85, 255}
	case .Number:
		return {181, 206, 168, 255}
	case .Type:
		return {78, 201, 176, 255}
	case .Punctuation:
		return rl.WHITE
	}
	return rl.WHITE
}

set_language :: proc(rend: ^Renderer, language: syntax.Language) {
	rend.language = language
	rend.highlighter.initialized = false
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
			if grapheme.text == "\t" {
				block_width =
					editor.text_width(
						rend.font,
						rend.font_size,
						line_text[:caret_in_line + len(grapheme.text)],
					) -
					x
			}
			rl.DrawRectangleRec({x, y, block_width, rend.line_height}, rl.WHITE)
			if grapheme.text != "\t" {
				char_text := strings.clone_to_cstring(grapheme.text, context.temp_allocator)
				rl.DrawTextEx(rend.font, char_text, {x, y}, rend.font_size, 0, rl.BLACK)
			}
			return
		}
	}

	rl.DrawRectangleRec({x, y, block_width, rend.line_height}, rl.WHITE)
}
