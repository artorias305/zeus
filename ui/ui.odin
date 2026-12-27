package ui

import "core:strings"
import rl "vendor:raylib"

PADDING :: 8

Config :: struct {
	font:      rl.Font,
	font_size: f32,
}

Ui :: struct {
	font:       rl.Font,
	font_size:  f32,
	mouse:      rl.Vector2,
	popup_open: bool,
}

init :: proc(config: Config) -> Ui {
	return Ui{font = config.font, font_size = config.font_size}
}

destroy :: proc(u: ^Ui) {
	u^ = {}
}

begin_frame :: proc(u: ^Ui) {
	u.mouse = rl.GetMousePosition()
}

captures_keyboard :: proc(u: ^Ui) -> bool {
	return u.popup_open
}

rect :: proc(r: rl.Rectangle, color: rl.Color) {
	rl.DrawRectangleRec(r, color)
}

rect_outline :: proc(r: rl.Rectangle, color: rl.Color) {
	rl.DrawRectangleLinesEx(r, 1, color)
}

panel :: proc(r: rl.Rectangle) {
	rl.DrawRectangleRec(r, rl.DARKGRAY)
	rl.DrawRectangleLinesEx(r, 1, rl.GRAY)
}

text :: proc(u: ^Ui, pos: rl.Vector2, s: string, color: rl.Color) {
	cstr := strings.clone_to_cstring(s, context.temp_allocator)
	rl.DrawTextEx(u.font, cstr, pos, u.font_size, 0, color)
}

text_size :: proc(u: ^Ui, s: string) -> rl.Vector2 {
	cstr := strings.clone_to_cstring(s, context.temp_allocator)
	return rl.MeasureTextEx(u.font, cstr, u.font_size, 0)
}

button :: proc(u: ^Ui, r: rl.Rectangle, label: string) -> bool {
	hovered := point_in_rect(u.mouse, r)
	fill := rl.GRAY if hovered else rl.DARKGRAY
	rl.DrawRectangleRec(r, fill)
	rl.DrawRectangleLinesEx(r, 1, rl.LIGHTGRAY)
	text(u, {r.x + PADDING, r.y + PADDING}, label, rl.WHITE)
	return hovered && rl.IsMouseButtonPressed(.LEFT)
}

row :: proc(u: ^Ui, r: rl.Rectangle, label: string, selected: bool) -> bool {
	hovered := point_in_rect(u.mouse, r)
	if selected || hovered {
		rl.DrawRectangleRec(r, rl.GRAY)
	}
	color := rl.WHITE if selected else rl.LIGHTGRAY
	text(u, {r.x + PADDING, r.y}, label, color)
	return hovered && rl.IsMouseButtonPressed(.LEFT)
}

should_dismiss_popup :: proc(esc_pressed, click_pressed: bool, click_inside: bool) -> bool {
	return esc_pressed || (click_pressed && !click_inside)
}

popup_begin :: proc(u: ^Ui, r: rl.Rectangle) -> bool {
	click_inside := point_in_rect(u.mouse, r)
	if should_dismiss_popup(
		rl.IsKeyPressed(.ESCAPE),
		rl.IsMouseButtonPressed(.LEFT),
		click_inside,
	) {
		u.popup_open = false
		return false
	}
	u.popup_open = true
	return true
}

popup_close :: proc(u: ^Ui) {
	u.popup_open = false
}

point_in_rect :: proc(p: rl.Vector2, r: rl.Rectangle) -> bool {
	return p.x >= r.x && p.x <= r.x + r.width && p.y >= r.y && p.y <= r.y + r.height
}

layout_popup :: proc(
	screen_width, screen_height, width_pct, height_pct, padding_pct: f32,
) -> rl.Rectangle {
	w := screen_width * width_pct
	h := screen_height * height_pct
	px := screen_width * padding_pct
	py := screen_height * padding_pct
	return {max(px, screen_width / 2 - w / 2), py, w, h}
}

popup_rect :: proc(width_pct, height_pct, padding_pct: f32) -> rl.Rectangle {
	return layout_popup(
		f32(rl.GetScreenWidth()),
		f32(rl.GetScreenHeight()),
		width_pct,
		height_pct,
		padding_pct,
	)
}

visible_range :: proc(total, selected, visible_rows: int) -> (first, last: int) {
	if total <= 0 || visible_rows <= 0 {
		return 0, 0
	}
	first = max(selected - visible_rows + 1, 0)
	last = min(first + visible_rows, total)
	return
}
