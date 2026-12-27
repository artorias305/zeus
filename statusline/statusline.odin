package statusline

import "../buffer"
import "../editor"
import "../syntax"
import "../ui"
import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

HEIGHT :: 28

draw :: proc(u: ^ui.Ui, buf: ^buffer.Buffer, ed: ^editor.Editor) {
	screen_width := f32(rl.GetScreenWidth())
	screen_height := f32(rl.GetScreenHeight())
	bar := rl.Rectangle{0, screen_height - HEIGHT, screen_width, HEIGHT}

	ui.panel(bar)

	y := bar.y + (HEIGHT - u.font_size) / 2

	name := os.base(buf.filename)
	left := fmt.tprintf("%s *", name) if buffer.is_modified(buf) else name
	ui.text(u, {bar.x + ui.PADDING, y}, left, rl.WHITE)

	text := strings.to_string(buf.builder)
	caret := clamp(ed.state.selection[0], 0, len(text))
	line_index := editor.line_index_at_offset(ed, caret)
	line := ed.lines[line_index]
	column := caret - line.start + 1

	lang := syntax.language_for_filename(buf.filename)

	right := fmt.tprintf("%s   Ln %d, Col %d", language_name(lang), line_index + 1, column)
	right_size := ui.text_size(u, right)
	ui.text(u, {bar.x + bar.width - right_size.x - ui.PADDING, y}, right, rl.LIGHTGRAY)
}

language_name :: proc(lang: syntax.Language) -> string {
	switch lang {
	case .Plain:
		return "Plain"
	case .Odin:
		return "Odin"
	}
	return "Plain"
}
