package editor

import "../buffer"
import "core:strings"
import "core:text/edit"
import "core:unicode/utf8"
import rl "vendor:raylib"

DOUBLE_CLICK_TIME :: 0.35
DOUBLE_CLICK_DISTANCE_SQ :: 16.0
TAB_COLUMNS :: 4

Line :: struct {
	start, end: int,
}

Editor :: struct {
	buffer:          ^buffer.Buffer,
	state:           edit.State,
	first_view_line: int,
	desired_x:       f32,
	lines:           [dynamic]Line,
	dragging:        bool,
	last_click_time: f64,
	last_click_pos:  rl.Vector2,
	click_count:     int,
}

Mod_Kind :: enum {
	None,
	Primary,
	Word,
}

Key_Binding :: struct {
	key:   rl.KeyboardKey,
	mod:   Mod_Kind,
	shift: bool,
	cmd:   edit.Command,
}

KEY_BINDINGS :: []Key_Binding {
	{.LEFT, .None, false, .Left},
	{.LEFT, .None, true, .Select_Left},
	{.LEFT, .Word, false, .Word_Left},
	{.LEFT, .Word, true, .Select_Word_Left},
	{.RIGHT, .None, false, .Right},
	{.RIGHT, .None, true, .Select_Right},
	{.RIGHT, .Word, false, .Word_Right},
	{.RIGHT, .Word, true, .Select_Word_Right},
	{.UP, .None, false, .Up},
	{.UP, .None, true, .Select_Up},
	{.DOWN, .None, false, .Down},
	{.DOWN, .None, true, .Select_Down},
	{.PAGE_UP, .None, false, .Page_Up},
	{.PAGE_UP, .None, true, .Select_Page_Up},
	{.PAGE_DOWN, .None, false, .Page_Down},
	{.PAGE_DOWN, .None, true, .Select_Page_Down},
	{.HOME, .None, false, .Hard_Line_Start},
	{.HOME, .None, true, .Select_Hard_Line_Start},
	{.END, .None, false, .Hard_Line_End},
	{.END, .None, true, .Select_Hard_Line_End},
	{.BACKSPACE, .None, false, .Backspace},
	{.BACKSPACE, .Word, false, .Delete_Word_Left},
	{.DELETE, .None, false, .Delete},
	{.DELETE, .Word, false, .Delete_Word_Right},
	{.A, .Primary, false, .Select_All},
	{.C, .Primary, false, .Copy},
	{.X, .Primary, false, .Cut},
	{.V, .Primary, false, .Paste},
	{.Z, .Primary, false, .Undo},
	{.Z, .Primary, true, .Redo},
	{.Y, .Primary, false, .Redo},
	{.ENTER, .None, false, .New_Line},
	{.KP_ENTER, .None, false, .New_Line},
}

MACOS_KEY_BINDINGS :: []Key_Binding {
	{.LEFT, .Primary, false, .Hard_Line_Start},
	{.LEFT, .Primary, true, .Select_Hard_Line_Start},
	{.RIGHT, .Primary, false, .Hard_Line_End},
	{.RIGHT, .Primary, true, .Select_Hard_Line_End},
	{.UP, .Primary, false, .Start},
	{.UP, .Primary, true, .Select_Start},
	{.DOWN, .Primary, false, .End},
	{.DOWN, .Primary, true, .Select_End},
}

init :: proc(ed: ^Editor, buf: ^buffer.Buffer) {
	ed.buffer = buf
	ed.lines = make([dynamic]Line)

	edit.init(&ed.state, context.allocator, context.allocator)
	edit.setup_once(&ed.state, &buf.builder)
	ed.state.selection = {0, 0}
	ed.state.translate_by_grapheme = true
	ed.state.word_class = edit.word_class_ascii
	ed.state.options = {.Keep_Indent}

	ed.state.set_clipboard = proc(_: rawptr, text: string) -> bool {
		rl.SetClipboardText(strings.clone_to_cstring(text, context.temp_allocator))
		return true
	}
	ed.state.get_clipboard = proc(_: rawptr) -> (text: string, ok: bool) {
		cstr := rl.GetClipboardText()
		if cstr == nil {
			return "", false
		}
		return strings.clone(string(cstr), context.temp_allocator), true
	}

	rebuild_layout(ed)
}

reload :: proc(ed: ^Editor) {
	text_len := len(strings.to_string(ed.buffer.builder))
	anchor := clamp(ed.state.selection[0], 0, text_len)
	caret := clamp(ed.state.selection[1], 0, text_len)

	edit.setup_once(&ed.state, &ed.buffer.builder)
	ed.state.selection = {anchor, caret}
	rebuild_layout(ed)
}

destroy :: proc(ed: ^Editor) {
	delete(ed.lines)
	edit.destroy(&ed.state)
	ed^ = {}
}

update :: proc(ed: ^Editor, screen_height, line_height: f32, font: rl.Font, font_size: f32) {
	edit.update_time(&ed.state)

	visible_lines := max(int(screen_height / line_height), 1)

	rebuild_layout(ed)

	if wheel := rl.GetMouseWheelMove(); wheel != 0 {
		ed.first_view_line -= int(wheel)
		clamp_scroll(ed, visible_lines)
	}

	before := ed.state.selection

	shift_held := rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
	inserted := false
	got_tab_char := false
	for r := rl.GetCharPressed(); r != 0; r = rl.GetCharPressed() {
		if r == '\t' {
			if shift_held {
				continue
			}
			got_tab_char = true
		}
		if (r < 32 && r != '\t') || r == 127 {
			continue
		}
		edit.input_rune(&ed.state, r)
		inserted = true
	}
	if !got_tab_char && (rl.IsKeyPressed(.TAB) || rl.IsKeyPressedRepeat(.TAB)) {
		if shift_held {
			if outdent(ed) {
				buffer.mark_modified(ed.buffer)
			}
		} else {
			edit.input_rune(&ed.state, '\t')
			inserted = true
		}
	}
	if inserted {
		buffer.mark_modified(ed.buffer)
	}
	rebuild_layout(ed)

	primary_down, word_down, shift_down := modifier_keys_down()

	for binding in KEY_BINDINGS {
		apply_key_binding(
			ed,
			binding,
			primary_down,
			word_down,
			shift_down,
			font,
			font_size,
			visible_lines,
		)
	}
	when ODIN_OS == .Darwin {
		for binding in MACOS_KEY_BINDINGS {
			apply_key_binding(
				ed,
				binding,
				primary_down,
				word_down,
				shift_down,
				font,
				font_size,
				visible_lines,
			)
		}
	}

	handle_mouse(ed, font, font_size, line_height, visible_lines)

	if ed.state.selection != before {
		ensure_caret_visible(ed, visible_lines)
	}
	clamp_scroll(ed, visible_lines)
}

handle_mouse :: proc(
	ed: ^Editor,
	font: rl.Font,
	font_size: f32,
	line_height: f32,
	visible_lines: int,
) {
	mouse := rl.GetMousePosition()

	if rl.IsMouseButtonPressed(.LEFT) {
		now := rl.GetTime()
		dx := mouse.x - ed.last_click_pos.x
		dy := mouse.y - ed.last_click_pos.y
		if now - ed.last_click_time <= DOUBLE_CLICK_TIME &&
		   dx * dx + dy * dy <= DOUBLE_CLICK_DISTANCE_SQ {
			ed.click_count += 1
		} else {
			ed.click_count = 1
		}
		ed.last_click_time = now
		ed.last_click_pos = mouse

		offset := offset_at_mouse(ed, font, font_size, line_height)
		ed.state.moved_vertically = false
		ed.state.selection = {offset, offset}

		switch {
		case ed.click_count == 2:
			prepare_command(ed, .Select_Word, font, font_size, visible_lines)
			edit.perform_command(&ed.state, .Select_Word)
			ed.dragging = false
		case ed.click_count >= 3:
			prepare_command(ed, .Select_Hard_Line, font, font_size, visible_lines)
			edit.perform_command(&ed.state, .Select_Hard_Line)
			ed.dragging = false
		case:
			ed.dragging = true
		}
	}

	if ed.dragging && rl.IsMouseButtonDown(.LEFT) {
		ed.state.selection[0] = offset_at_mouse(ed, font, font_size, line_height)
		ed.state.moved_vertically = false
	}

	if rl.IsMouseButtonReleased(.LEFT) {
		ed.dragging = false
	}
}

apply_key_binding :: proc(
	ed: ^Editor,
	binding: Key_Binding,
	primary_down, word_down, shift_down: bool,
	font: rl.Font,
	font_size: f32,
	visible_lines: int,
) {
	pressed := rl.IsKeyPressed(binding.key) || rl.IsKeyPressedRepeat(binding.key)
	if pressed && mods_match(binding.mod, primary_down, word_down, shift_down, binding.shift) {
		prepare_command(ed, binding.cmd, font, font_size, visible_lines)
		edit.perform_command(&ed.state, binding.cmd)
		track_command_history(ed, binding.cmd)
		rebuild_layout(ed)
	}
}

track_command_history :: proc(ed: ^Editor, cmd: edit.Command) {
	#partial switch cmd {
	case .Undo, .Redo:
		buffer.sync_modified_after_history(ed.buffer)
	case .New_Line,
	     .Cut,
	     .Paste,
	     .Backspace,
	     .Delete,
	     .Delete_Word_Left,
	     .Delete_Word_Right:
		buffer.mark_modified(ed.buffer)
	}
}

modifier_keys_down :: proc() -> (primary, word, shift: bool) {
	when ODIN_OS == .Darwin {
		primary = rl.IsKeyDown(.LEFT_SUPER) || rl.IsKeyDown(.RIGHT_SUPER)
		word = rl.IsKeyDown(.LEFT_ALT) || rl.IsKeyDown(.RIGHT_ALT)
	} else {
		ctrl := rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
		primary = ctrl
		word = ctrl
	}
	shift = rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
	return
}

mods_match :: proc(mod: Mod_Kind, primary, word, shift_down, shift: bool) -> bool {
	if shift != shift_down {
		return false
	}
	switch mod {
	case .None:
		return !primary && !word
	case .Primary:
		when ODIN_OS == .Darwin {
			return primary && !word
		} else {
			return primary
		}
	case .Word:
		when ODIN_OS == .Darwin {
			return word && !primary
		} else {
			return word
		}
	}
	return false
}

is_vertical_command :: proc(cmd: edit.Command) -> bool {
	#partial switch cmd {
	case .Up,
	     .Down,
	     .Page_Up,
	     .Page_Down,
	     .Select_Up,
	     .Select_Down,
	     .Select_Page_Up,
	     .Select_Page_Down:
		return true
	}
	return false
}

prepare_command :: proc(
	ed: ^Editor,
	cmd: edit.Command,
	font: rl.Font,
	font_size: f32,
	visible_lines: int,
) {
	text := strings.to_string(ed.buffer.builder)
	caret := clamp(ed.state.selection[0], 0, len(text))
	line_index := line_index_at_offset(ed, caret)
	line := ed.lines[line_index]

	ed.state.line_start = line.start
	ed.state.line_end = line.end

	if !is_vertical_command(cmd) {
		return
	}

	if !ed.state.moved_vertically {
		ed.desired_x = caret_x(ed, font, font_size, caret)
	}

	page_step := max(visible_lines - 1, 1)
	delta := 0
	#partial switch cmd {
	case .Up, .Select_Up:
		delta = -1
	case .Down, .Select_Down:
		delta = 1
	case .Page_Up, .Select_Page_Up:
		delta = -page_step
	case .Page_Down, .Select_Page_Down:
		delta = page_step
	}

	target_index := clamp(line_index + delta, 0, len(ed.lines) - 1)
	target := ed.lines[target_index]
	target_offset := offset_for_x_on_line(font, font_size, text, target, ed.desired_x)

	#partial switch cmd {
	case .Up, .Select_Up:
		ed.state.up_index = target_offset
	case .Down, .Select_Down:
		ed.state.down_index = target_offset
	case .Page_Up, .Select_Page_Up:
		ed.state.page_up_index = target_offset
	case .Page_Down, .Select_Page_Down:
		ed.state.page_down_index = target_offset
	}
}

rebuild_layout :: proc(ed: ^Editor) {
	clear(&ed.lines)

	text := strings.to_string(ed.buffer.builder)
	start := 0
	for i in 0 ..< len(text) {
		if text[i] == '\n' {
			append(&ed.lines, Line{start, i})
			start = i + 1
		}
	}
	append(&ed.lines, Line{start, len(text)})
}

line_index_at_offset :: proc(ed: ^Editor, offset: int) -> int {
	if len(ed.lines) == 0 {
		return 0
	}
	for line, i in ed.lines {
		if offset <= line.end {
			return i
		}
	}
	return len(ed.lines) - 1
}

clamp_scroll :: proc(ed: ^Editor, visible_lines: int) {
	ed.first_view_line = clamp(ed.first_view_line, 0, max(0, len(ed.lines) - visible_lines))
}

ensure_caret_visible :: proc(ed: ^Editor, visible_lines: int) {
	caret := clamp(ed.state.selection[0], 0, len(strings.to_string(ed.buffer.builder)))
	line_index := line_index_at_offset(ed, caret)

	if line_index < ed.first_view_line {
		ed.first_view_line = line_index
	} else if line_index >= ed.first_view_line + visible_lines {
		ed.first_view_line = line_index - visible_lines + 1
	}
	clamp_scroll(ed, visible_lines)
}

text_width :: proc(font: rl.Font, font_size: f32, text: string) -> f32 {
	if len(text) == 0 {
		return 0
	}

	if !contains_tab(text) {
		cstr := strings.clone_to_cstring(text, context.temp_allocator)
		return rl.MeasureTextEx(font, cstr, font_size, 0).x
	}

	space_width := rl.MeasureTextEx(font, " ", font_size, 0).x
	tab_width := space_width * TAB_COLUMNS
	x := f32(0)
	chunk_start := 0

	for i in 0 ..< len(text) {
		if text[i] != '\t' {
			continue
		}
		if i > chunk_start {
			cstr := strings.clone_to_cstring(text[chunk_start:i], context.temp_allocator)
			x += rl.MeasureTextEx(font, cstr, font_size, 0).x
		}
		remainder := x - f32(int(x / tab_width)) * tab_width
		if remainder == 0 {
			x += tab_width
		} else {
			x += tab_width - remainder
		}
		chunk_start = i + 1
	}

	if chunk_start < len(text) {
		cstr := strings.clone_to_cstring(text[chunk_start:], context.temp_allocator)
		x += rl.MeasureTextEx(font, cstr, font_size, 0).x
	}
	return x
}

@(private)
outdent :: proc(ed: ^Editor) -> bool {
	text := strings.to_string(ed.buffer.builder)
	lo, hi := edit.sorted_selection(&ed.state)
	first_line := line_index_at_offset(ed, lo)
	last_line := line_index_at_offset(ed, hi)

	if last_line > first_line && hi == ed.lines[last_line].start {
		last_line -= 1
	}

	removals := make([dynamic]Line, context.temp_allocator)
	for line_index in first_line ..= last_line {
		line := ed.lines[line_index]
		start := line.start
		end := start
		if start < line.end && text[start] == '\t' {
			end = start + 1
		} else {
			for end < line.end && end - start < TAB_COLUMNS && text[end] == ' ' {
				end += 1
			}
		}
		if end > start {
			append(&removals, Line{start, end})
		}
	}
	if len(removals) == 0 {
		return false
	}

	edit.undo_group_begin(&ed.state)
	defer edit.undo_group_end(&ed.state)

	for i := len(removals) - 1; i >= 0; i -= 1 {
		removal := removals[i]
		edit.remove(&ed.state, removal.start, removal.end)
		removed := removal.end - removal.start
		for sel_i in 0 ..< 2 {
			sel := ed.state.selection[sel_i]
			if sel >= removal.end {
				ed.state.selection[sel_i] = sel - removed
			} else if sel > removal.start {
				ed.state.selection[sel_i] = removal.start
			}
		}
	}
	rebuild_layout(ed)
	return true
}

@(private)
contains_tab :: proc(text: string) -> bool {
	for i in 0 ..< len(text) {
		if text[i] == '\t' {
			return true
		}
	}
	return false
}

caret_x :: proc(ed: ^Editor, font: rl.Font, font_size: f32, offset: int) -> f32 {
	text := strings.to_string(ed.buffer.builder)
	pos := clamp(offset, 0, len(text))
	line := ed.lines[line_index_at_offset(ed, pos)]
	clamped := clamp(pos, line.start, line.end)
	return text_width(font, font_size, text[line.start:clamped])
}

offset_for_x_on_line :: proc(
	font: rl.Font,
	font_size: f32,
	text: string,
	line: Line,
	target_x: f32,
) -> int {
	line_text := text[line.start:line.end]
	best := abs(target_x)
	best_offset := line.start

	it := utf8.decode_grapheme_iterator_make(line_text)
	for _, grapheme in utf8.decode_grapheme_iterate(&it) {
		end := grapheme.byte_index + len(grapheme.text)
		if distance := abs(text_width(font, font_size, line_text[:end]) - target_x);
		   distance < best {
			best = distance
			best_offset = line.start + end
		}
	}
	return best_offset
}

offset_at_mouse :: proc(ed: ^Editor, font: rl.Font, font_size: f32, line_height: f32) -> int {
	mouse := rl.GetMousePosition()
	row := max(int(mouse.y / line_height), 0)
	line := ed.lines[clamp(ed.first_view_line + row, 0, len(ed.lines) - 1)]
	text := strings.to_string(ed.buffer.builder)
	return offset_for_x_on_line(font, font_size, text, line, mouse.x)
}
