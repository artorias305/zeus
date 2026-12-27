package palette

import "../ui"
import "core:strings"
import "core:unicode/utf8"
import rl "vendor:raylib"

QUERY_MAX :: 256
INPUT_HEIGHT :: 28
LINE_HEIGHT :: 24

Item :: struct {
	label: string,
	value: int,
}

Palette :: struct {
	should_draw: bool,
	items:       []Item,
	idx:         int,
	query:       [QUERY_MAX]byte,
	query_len:   int,
	placeholder: string,
}

open :: proc(p: ^Palette, items: []Item, placeholder: string) {
	p.should_draw = true
	p.items = items
	p.idx = 0
	p.query_len = 0
	p.placeholder = placeholder
}

draw_and_update :: proc(p: ^Palette, u: ^ui.Ui) -> (value: int, chosen: bool) {
	target := ui.popup_rect(0.5, 0.5, 0.1)

	if !ui.popup_begin(u, target) {
		p.should_draw = false
		p.query_len = 0
		return 0, false
	}

	p.should_draw = true

	query_changed := false
	for r := rl.GetCharPressed(); r != 0; r = rl.GetCharPressed() {
		if r < 32 || r == 127 {
			continue
		}
		if append_query_rune(p, r) {
			query_changed = true
		}
	}

	if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressedRepeat(.BACKSPACE) {
		if p.query_len > 0 {
			remove_last_query_rune(p)
			query_changed = true
		}
	}

	query := query_string(p)
	filtered := make([dynamic]Item, context.temp_allocator)
	for item in p.items {
		if contains_ignore_case(item.label, query) {
			append(&filtered, item)
		}
	}

	if query_changed {
		p.idx = 0
	}
	p.idx = clamp(p.idx, 0, max(len(filtered) - 1, 0))

	if (rl.IsKeyPressed(.DOWN) || rl.IsKeyPressedRepeat(.DOWN)) && len(filtered) > 0 {
		p.idx = min(p.idx + 1, len(filtered) - 1)
	}
	if (rl.IsKeyPressed(.UP) || rl.IsKeyPressedRepeat(.UP)) && len(filtered) > 0 {
		p.idx = max(p.idx - 1, 0)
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
	if p.query_len == 0 {
		ui.text(u, {input_rect.x + ui.PADDING, input_y}, p.placeholder, rl.GRAY)
	} else {
		ui.text(u, {input_rect.x + ui.PADDING, input_y}, query, rl.WHITE)
		caret_x := input_rect.x + ui.PADDING + ui.text_size(u, query).x
		ui.rect({caret_x, input_y, 1, u.font_size}, rl.WHITE)
	}

	list_top := input_rect.y + input_rect.height + ui.PADDING
	list_height := max(target.y + target.height - ui.PADDING - list_top, 0)
	visible_rows := max(int(list_height / LINE_HEIGHT), 1)
	first, last := ui.visible_range(len(filtered), p.idx, visible_rows)

	for item, i in filtered {
		if i < first || i >= last {
			continue
		}

		row_rect := rl.Rectangle {
			x      = target.x + 2,
			y      = list_top + f32((i - first) * LINE_HEIGHT),
			width  = target.width - 4,
			height = LINE_HEIGHT,
		}
		if ui.row(u, row_rect, item.label, i == p.idx) {
			p.idx = i
			p.should_draw = false
			p.query_len = 0
			ui.popup_close(u)
			return item.value, true
		}
	}

	if rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) {
		if len(filtered) > 0 {
			value = filtered[p.idx].value
			p.should_draw = false
			p.query_len = 0
			ui.popup_close(u)
			return value, true
		}
	}

	return 0, false
}

@(private)
query_string :: proc(p: ^Palette) -> string {
	return string(p.query[:p.query_len])
}

@(private)
append_query_rune :: proc(p: ^Palette, r: rune) -> bool {
	encoded, n := utf8.encode_rune(r)
	if p.query_len + n > len(p.query) {
		return false
	}
	copy(p.query[p.query_len:], encoded[:n])
	p.query_len += n
	return true
}

@(private)
remove_last_query_rune :: proc(p: ^Palette) {
	i := p.query_len - 1
	for i > 0 && (p.query[i] & 0xc0) == 0x80 {
		i -= 1
	}
	p.query_len = i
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
