package renderer

import "../buffer"
import "../editor"
import "core:strings"
import rl "vendor:raylib"

Renderer :: struct {
	font:        rl.Font,
	font_size:   f32,
	line_height: f32,
	char_width:  f32,
}

init :: proc(font_path: cstring, font_size: f32) -> Renderer {
	font := rl.LoadFontEx(font_path, i32(font_size), nil, 0)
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
	rl.BeginDrawing()
	defer rl.EndDrawing()

	rl.ClearBackground(rl.BLACK)

	visible_lines := int(f32(rl.GetScreenHeight()) / rend.line_height)

	for i in 0 ..< visible_lines {
		line_index := ed.first_view_line + i
		if line_index >= buffer.line_count(ed.buffer) {
			break
		}

		line := strings.clone_to_cstring(
			buffer.line_at(ed.buffer, line_index),
			context.temp_allocator,
		)
		rl.DrawTextEx(
			rend.font,
			line,
			{0, f32(i) * rend.line_height},
			rend.font_size,
			0,
			rl.WHITE,
		)
	}

	draw_cursor(rend, ed)
}

draw_cursor :: proc(rend: ^Renderer, ed: ^editor.Editor) {
	cursor_x := f32(ed.cursor.x) * rend.char_width
	cursor_y := f32(ed.cursor.y - ed.first_view_line) * rend.line_height

	line := buffer.line_at(ed.buffer, ed.cursor.y)

	if ed.cursor.x < len(line) {
		character := strings.clone_to_cstring(
			line[ed.cursor.x:][:1],
			context.temp_allocator,
		)

		rl.DrawRectangle(
			i32(cursor_x),
			i32(cursor_y),
			i32(rend.char_width),
			i32(rend.line_height),
			rl.WHITE,
		)
		rl.DrawTextEx(rend.font, character, {cursor_x, cursor_y}, rend.font_size, 0, rl.BLACK)
	} else {
		rl.DrawRectangle(
			i32(cursor_x),
			i32(cursor_y),
			i32(rend.char_width),
			i32(rend.line_height),
			rl.WHITE,
		)
	}
}
