package file_explorer

import "../ui"
import "core:os"
import "core:strings"
import "core:unicode/utf8"
import rl "vendor:raylib"

FILE_EXPLORER_SIZE :: 300
PATH_BUFFER_SIZE :: 4096
INPUT_HEIGHT :: 28
LINE_HEIGHT :: 24

Mode :: enum {
	Open,
	Save_As,
}

FileExplorer :: struct {
	source_directory: string,
	should_draw:      bool,
	mode:             Mode,
	idx:              int,
	path_buffer:      [PATH_BUFFER_SIZE]byte,
	query:            [PATH_BUFFER_SIZE]byte,
	query_len:        int,
}

draw_and_update :: proc(exp: ^FileExplorer, u: ^ui.Ui) -> (open_path: string, should_open: bool) {
	target := ui.popup_rect(0.5, 0.5, 0.1)

	if !ui.popup_begin(u, target) {
		exp.should_draw = false
		reset_query(exp)
		return "", false
	}

	exp.should_draw = true

	query_changed := false
	for r := rl.GetCharPressed(); r != 0; r = rl.GetCharPressed() {
		if r < 32 || r == 127 {
			continue
		}
		if append_query_rune(exp, r) {
			query_changed = true
		}
	}

	if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressedRepeat(.BACKSPACE) {
		if exp.query_len > 0 {
			remove_last_query_rune(exp)
			query_changed = true
		} else {
			parent := os.dir(exp.source_directory)
			if parent != "" && parent != exp.source_directory {
				set_source_directory(exp, parent)
			}
		}
	}

	entries, err := os.read_all_directory_by_path(exp.source_directory, context.temp_allocator)
	assert(err == nil)

	query := query_string(exp)
	needle := filter_needle(query)

	filtered := make([dynamic]os.File_Info, context.temp_allocator)
	for entry in entries {
		if len(needle) == 0 || contains_ignore_case(entry.name, needle) {
			append(&filtered, entry)
		}
	}

	if query_changed {
		exp.idx = 0
		if len(needle) > 0 {
			for entry, i in filtered {
				if entry.name == needle {
					exp.idx = i
					break
				}
			}
		}
	}
	exp.idx = clamp(exp.idx, 0, max(len(filtered) - 1, 0))

	if (rl.IsKeyPressed(.DOWN) || rl.IsKeyPressedRepeat(.DOWN)) && len(filtered) > 0 {
		exp.idx = min(exp.idx + 1, len(filtered) - 1)
	}
	if (rl.IsKeyPressed(.UP) || rl.IsKeyPressedRepeat(.UP)) && len(filtered) > 0 {
		exp.idx = max(exp.idx - 1, 0)
	}

	ui.panel(target)

	input_rect := rl.Rectangle {
		x      = target.x + ui.PADDING,
		y      = target.y + ui.PADDING,
		width  = target.width - ui.PADDING * 2,
		height = INPUT_HEIGHT,
	}
	ui.rect(input_rect, rl.BLACK)
	ui.rect_outline(input_rect, rl.GRAY)

	input_y := input_rect.y + (INPUT_HEIGHT - u.font_size) / 2
	if exp.query_len == 0 {
		placeholder := "Save as..." if exp.mode == .Save_As else "Search or create file..."
		ui.text(u, {input_rect.x + ui.PADDING, input_y}, placeholder, rl.GRAY)
	} else {
		ui.text(u, {input_rect.x + ui.PADDING, input_y}, query, rl.WHITE)
		caret_x := input_rect.x + ui.PADDING + ui.text_size(u, query).x
		ui.rect({caret_x, input_y, 1, u.font_size}, rl.WHITE)
	}

	list_top := input_rect.y + input_rect.height + ui.PADDING
	list_height := max(target.y + target.height - ui.PADDING - list_top, 0)
	visible_rows := max(int(list_height / LINE_HEIGHT), 1)
	first, last := ui.visible_range(len(filtered), exp.idx, visible_rows)

	for entry, i in filtered {
		if i < first || i >= last {
			continue
		}

		suffix := "/" if entry.type == .Directory else ""
		name, err := strings.concatenate({entry.name, suffix})
		assert(err == nil)
		defer delete(name)

		row_rect := rl.Rectangle {
			x      = target.x + 2,
			y      = list_top + f32((i - first) * LINE_HEIGHT),
			width  = target.width - 4,
			height = LINE_HEIGHT,
		}
		if ui.row(u, row_rect, name, i == exp.idx) {
			exp.idx = i
		}
	}

	if rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) {
		if len(query) > 0 && (has_slash(query) || len(filtered) == 0) {
			path := resolve_path(exp.source_directory, query)
			info, exists := entry_info(path)
			if exists {
				if info.type == .Directory {
					set_source_directory(exp, path)
				} else {
					exp.should_draw = false
					reset_query(exp)
					ui.popup_close(u)
					return path, true
				}
			} else if strings.has_suffix(query, "/") {
				if os.make_directory_all(path) == nil {
					set_source_directory(exp, path)
				}
			} else if create_file(path) {
				exp.should_draw = false
				reset_query(exp)
				ui.popup_close(u)
				return path, true
			}
		} else if len(filtered) > 0 {
			selected := filtered[exp.idx]
			if selected.type == .Directory {
				set_source_directory(exp, selected.fullpath)
			} else {
				exp.should_draw = false
				reset_query(exp)
				ui.popup_close(u)
				return selected.fullpath, true
			}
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
	reset_query(exp)
	return true
}

@(private)
reset_query :: proc(exp: ^FileExplorer) {
	exp.query_len = 0
}

@(private)
query_string :: proc(exp: ^FileExplorer) -> string {
	return string(exp.query[:exp.query_len])
}

@(private)
append_query_rune :: proc(exp: ^FileExplorer, r: rune) -> bool {
	encoded, n := utf8.encode_rune(r)
	if exp.query_len + n > len(exp.query) {
		return false
	}
	copy(exp.query[exp.query_len:], encoded[:n])
	exp.query_len += n
	return true
}

@(private)
remove_last_query_rune :: proc(exp: ^FileExplorer) {
	i := exp.query_len - 1
	for i > 0 && (exp.query[i] & 0xc0) == 0x80 {
		i -= 1
	}
	exp.query_len = i
}

@(private)
has_slash :: proc(s: string) -> bool {
	for i in 0 ..< len(s) {
		if s[i] == '/' {
			return true
		}
	}
	return false
}

@(private)
filter_needle :: proc(query: string) -> string {
	for i := len(query) - 1; i >= 0; i -= 1 {
		if query[i] == '/' {
			return query[i + 1:]
		}
	}
	return query
}

@(private)
contains_ignore_case :: proc(haystack, needle: string) -> bool {
	if len(needle) == 0 {
		return true
	}
	if len(needle) > len(haystack) {
		return false
	}

	for i in 0 ..= len(haystack) - len(needle) {
		match := true
		for j in 0 ..< len(needle) {
			a := haystack[i + j]
			b := needle[j]
			if a >= 'A' && a <= 'Z' {
				a += 'a' - 'A'
			}
			if b >= 'A' && b <= 'Z' {
				b += 'a' - 'A'
			}
			if a != b {
				match = false
				break
			}
		}
		if match {
			return true
		}
	}
	return false
}

@(private)
resolve_path :: proc(base, query: string) -> string {
	if len(query) > 0 && query[0] == '/' {
		return strings.clone(query, context.temp_allocator)
	}
	path, err := strings.concatenate({base, "/", query}, context.temp_allocator)
	assert(err == nil)
	return path
}

@(private)
entry_info :: proc(path: string) -> (info: os.File_Info, exists: bool) {
	st, err := os.stat(path, context.temp_allocator)
	if err != nil {
		return {}, false
	}
	return st, true
}

@(private)
create_file :: proc(path: string) -> bool {
	parent := os.dir(path)
	if len(parent) > 0 && parent != path {
		if os.make_directory_all(parent) != nil {
			return false
		}
	}
	return os.write_entire_file(path, "") == nil
}
