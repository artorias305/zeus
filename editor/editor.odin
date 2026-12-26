package editor

import "../buffer"
import rl "vendor:raylib"

Cursor :: struct {
	x, y: int,
}

Editor :: struct {
	buffer:          ^buffer.Buffer,
	cursor:          Cursor,
	first_view_line: int,
}

init :: proc(buf: ^buffer.Buffer) -> Editor {
	return Editor{buffer = buf}
}

update :: proc(ed: ^Editor, screen_height, line_height, char_width: f32) {
	wheel := rl.GetMouseWheelMove()

	visible_lines := int(screen_height / line_height)

	ed.first_view_line -= int(wheel)

	max_scroll := max(0, buffer.line_count(ed.buffer) - visible_lines)
	ed.first_view_line = clamp(ed.first_view_line, 0, max_scroll)

	if rl.IsKeyPressed(.LEFT) {
		ed.cursor.x = max(ed.cursor.x - 1, 0)
	}
	if rl.IsKeyPressed(.RIGHT) {
		ed.cursor.x = min(ed.cursor.x + 1, buffer.line_length(ed.buffer, ed.cursor.y))
	}
	if rl.IsKeyPressed(.DOWN) {
		ed.cursor.y = min(ed.cursor.y + 1, max(buffer.line_count(ed.buffer) - 1, 0))
		clamp_cursor(ed)
	}
	if rl.IsKeyPressed(.UP) {
		ed.cursor.y = max(ed.cursor.y - 1, 0)
		clamp_cursor(ed)
	}

	if rl.IsMouseButtonPressed(.LEFT) {
		mouse_position := rl.GetMousePosition()

		cell := Cursor {
			x = max(int(mouse_position.x / char_width), 0),
			y = ed.first_view_line + max(int(mouse_position.y / line_height), 0),
		}

		cell.y = clamp(cell.y, 0, max(buffer.line_count(ed.buffer) - 1, 0))
		cell.x = min(cell.x, buffer.line_length(ed.buffer, cell.y))

		ed.cursor = cell
	}
}

clamp_cursor :: proc(ed: ^Editor) {
	ed.cursor.x = clamp(ed.cursor.x, 0, buffer.line_length(ed.buffer, ed.cursor.y))
}
