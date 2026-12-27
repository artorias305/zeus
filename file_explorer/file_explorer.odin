package file_explorer

import "../ui"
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

draw_and_update :: proc(exp: ^FileExplorer, u: ^ui.Ui) -> (open_path: string, should_open: bool) {
	target := ui.popup_rect(0.5, 0.5, 0.1)

	if !ui.popup_begin(u, target) {
		exp.should_draw = false
		return "", false
	}

	exp.should_draw = true

	entries, err := os.read_all_directory_by_path(exp.source_directory, context.temp_allocator)
	assert(err == nil)

	entry_count := len(entries)
	exp.idx = clamp(exp.idx, 0, max(entry_count - 1, 0))

	if rl.IsKeyPressed(.DOWN) && entry_count > 0 {
		exp.idx = min(exp.idx + 1, entry_count - 1)
	}
	if rl.IsKeyPressed(.UP) && entry_count > 0 {
		exp.idx = max(exp.idx - 1, 0)
	}

	ui.panel(target)

	line_height :: 24

	visible_rows := max(int((target.height - ui.PADDING * 2) / line_height), 1)
	first, last := ui.visible_range(entry_count, exp.idx, visible_rows)

	for entry, i in entries {
		if i < first || i >= last {
			continue
		}

		suffix := "/" if entry.type == .Directory else ""

		name, err := strings.concatenate({entry.name, suffix})
		assert(err == nil)
		defer delete(name)

		row_rect := rl.Rectangle {
			x      = target.x + 2,
			y      = target.y + ui.PADDING + f32((i - first) * line_height),
			width  = target.width - 4,
			height = line_height,
		}
		if ui.row(u, row_rect, name, i == exp.idx) {
			exp.idx = i
		}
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
			ui.popup_close(u)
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
