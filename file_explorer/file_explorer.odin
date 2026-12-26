package file_explorer

import "core:os"
import "core:strings"
import rl "vendor:raylib"

FILE_EXPLORER_SIZE :: 300
PATH_BUFFER_SIZE :: 4096

FileExplorer :: struct {
	source_directory: string,
	should_draw:      bool,
	idx:              int,
	path_buffer:      [PATH_BUFFER_SIZE]byte,
}

draw_and_update :: proc(exp: ^FileExplorer, font: rl.Font, font_size: f32) -> (open_path: string, should_open: bool) {
	target := explorer_position_and_size()

	exp.should_draw = true
	if rl.IsKeyPressed(.ESCAPE) {
		exp.should_draw = false
	}

	entries, err := os.read_all_directory_by_path(exp.source_directory, context.temp_allocator)
	assert(err == nil)

	entry_count := len(entries)
	if entry_count > 0 {
		exp.idx = clamp(exp.idx, 0, entry_count - 1)
	} else {
		exp.idx = 0
	}

	if rl.IsKeyPressed(.DOWN) && entry_count > 0 {
		exp.idx = min(exp.idx + 1, entry_count - 1)
	}
	if rl.IsKeyPressed(.UP) && entry_count > 0 {
		exp.idx = max(exp.idx - 1, 0)
	}

	rl.DrawRectangleRec(target, rl.DARKGRAY)
	rl.DrawRectangleLinesEx(target, 1, rl.GRAY)

	padding :: 8
	line_height :: 24

	visible_rows := max(int((target.height - padding * 2) / line_height), 1)
	first_visible := 0
	if exp.idx >= visible_rows {
		first_visible = exp.idx - visible_rows + 1
	}

	for entry, i in entries {
		if i < first_visible || i >= first_visible + visible_rows {
			continue
		}

		row := i - first_visible
		y := target.y + padding + f32(row * line_height)
		is_selected := i == exp.idx

		if is_selected {
			rl.DrawRectangleRec(
				{target.x + 2, y, target.width - 4, line_height},
				rl.GRAY,
			)
		}

		suffix := ""

		if entry.type == .Directory {
			suffix = "/"
		}

		name, err := strings.concatenate({entry.name, suffix})
		assert(err == nil)
		defer delete(name)

		text := strings.clone_to_cstring(name, context.temp_allocator)
		color := rl.WHITE if is_selected else rl.LIGHTGRAY

		rl.DrawTextEx(font, text, {target.x + padding, y}, font_size, 0, color)
	}

	if rl.IsKeyPressed(.BACKSPACE) {
		parent := os.dir(exp.source_directory)
		if parent != "" && parent != exp.source_directory {
			set_source_directory(exp, parent)
		}
	}

	if rl.IsKeyPressed(.ENTER) && entry_count > 0 {
		selected := entries[exp.idx]
		if selected.type == .Directory {
			set_source_directory(exp, selected.fullpath)
		} else {
			exp.should_draw = false
			return selected.fullpath, true
		}
	}

	return "", false
}

@(private)
set_source_directory :: proc(exp: ^FileExplorer, directory: string) -> bool {
	if len(directory) == 0 || len(directory) > len(exp.path_buffer) {
		return false
	}

	n := copy(exp.path_buffer[:], directory)
	exp.source_directory = string(exp.path_buffer[:n])
	exp.idx = 0
	return true
}

@(private)
explorer_position_and_size :: proc() -> rl.Rectangle {
	screen_width := rl.GetScreenWidth()
	screen_height := rl.GetScreenHeight()

	explorer_width := cast(f32)screen_width / 2
	explorer_height := cast(f32)screen_height / 2

	padding_x := cast(int)(cast(f32)screen_width * 0.1)
	padding_y := cast(int)(cast(f32)screen_height * 0.1)

	x := max(cast(f32)padding_x, cast(f32)screen_width / 2 - explorer_width / 2)
	y := cast(f32)padding_y

	return {width = explorer_width, height = explorer_height, x = x, y = y}
}
