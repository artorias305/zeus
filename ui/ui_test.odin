package ui

import "core:testing"
import rl "vendor:raylib"

@(test)
test_visible_range_scrolls_selection_into_view :: proc(t: ^testing.T) {
	first, last := visible_range(100, 50, 10)
	testing.expect_value(t, first, 41)
	testing.expect_value(t, last, 51)

	first, last = visible_range(100, 3, 10)
	testing.expect_value(t, first, 0)
	testing.expect_value(t, last, 10)

	first, last = visible_range(5, 4, 10)
	testing.expect_value(t, first, 0)
	testing.expect_value(t, last, 5)
}

@(test)
test_visible_range_empty_or_zero_rows :: proc(t: ^testing.T) {
	first, last := visible_range(0, 0, 10)
	testing.expect_value(t, first, 0)
	testing.expect_value(t, last, 0)

	first, last = visible_range(10, 5, 0)
	testing.expect_value(t, first, 0)
	testing.expect_value(t, last, 0)
}

@(test)
test_should_dismiss_popup :: proc(t: ^testing.T) {
	testing.expect(t, should_dismiss_popup(true, false, true))
	testing.expect(t, should_dismiss_popup(false, true, false))
	testing.expect(t, !should_dismiss_popup(false, true, true))
	testing.expect(t, !should_dismiss_popup(false, false, false))
}

@(test)
test_layout_popup_centered_and_padded :: proc(t: ^testing.T) {
	r := layout_popup(1600, 1000, 0.5, 0.5, 0.1)
	testing.expect_value(t, r.x, f32(400))
	testing.expect_value(t, r.y, f32(100))
	testing.expect_value(t, r.width, f32(800))
	testing.expect_value(t, r.height, f32(500))
}

@(test)
test_layout_popup_respects_minimum_padding :: proc(t: ^testing.T) {
	r := layout_popup(800, 600, 0.5, 0.5, 0.3)
	testing.expect(t, abs(r.x - 240) < 0.001)
	testing.expect(t, abs(r.y - 180) < 0.001)
	testing.expect(t, abs(r.width - 400) < 0.001)
	testing.expect(t, abs(r.height - 300) < 0.001)
}

@(test)
test_point_in_rect :: proc(t: ^testing.T) {
	r := rl.Rectangle{10, 20, 100, 50}
	testing.expect(t, point_in_rect({10, 20}, r))
	testing.expect(t, point_in_rect({110, 70}, r))
	testing.expect(t, point_in_rect({50, 40}, r))
	testing.expect(t, !point_in_rect({9, 20}, r))
	testing.expect(t, !point_in_rect({111, 40}, r))
}
