package editor

import "../buffer"
import "core:strings"
import "core:testing"
import "core:text/edit"

make_test_editor :: proc(ed: ^Editor, buf: ^buffer.Buffer, text: string) {
	buf.filename = strings.clone("zeus_test.txt")
	buf.builder = strings.builder_make()
	strings.write_string(&buf.builder, text)
	init(ed, buf)
}

destroy_test_editor :: proc(ed: ^Editor, buf: ^buffer.Buffer) {
	destroy(ed)
	buffer.destroy(buf)
}

@(test)
test_rebuild_layout_splits_lines :: proc(t: ^testing.T) {
	Case :: struct {
		text:     string,
		expected: []Line,
	}
	cases := [?]Case {
		{"", {{0, 0}}},
		{"abc", {{0, 3}}},
		{"abc\n", {{0, 3}, {4, 4}}},
		{"a\n\nb", {{0, 1}, {2, 2}, {3, 4}}},
		{"\n", {{0, 0}, {1, 1}}},
		{"\n\n", {{0, 0}, {1, 1}, {2, 2}}},
	}

	for c in cases {
		ed: Editor
		buf: buffer.Buffer
		make_test_editor(&ed, &buf, c.text)
		defer destroy_test_editor(&ed, &buf)

		testing.expect_value(t, len(ed.lines), len(c.expected))
		for line, i in ed.lines {
			testing.expect_value(t, line, c.expected[i])
		}
	}
}

@(test)
test_rebuild_layout_reflects_buffer_edits :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "one line")
	defer destroy_test_editor(&ed, &buf)

	strings.builder_reset(&buf.builder)
	strings.write_string(&buf.builder, "a\nbc\nd")
	rebuild_layout(&ed)

	expected := [?]Line{{0, 1}, {2, 4}, {5, 6}}
	testing.expect_value(t, len(ed.lines), len(expected))
	for line, i in ed.lines {
		testing.expect_value(t, line, expected[i])
	}
}

@(test)
test_line_index_at_offset :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "ab\ncd\n")
	defer destroy_test_editor(&ed, &buf)

	cases := [?]struct {
		offset:   int,
		expected: int,
	}{{-1, 0}, {0, 0}, {1, 0}, {2, 0}, {3, 1}, {5, 1}, {6, 2}, {100, 2}}

	for c in cases {
		testing.expect_value(t, line_index_at_offset(&ed, c.offset), c.expected)
	}
}

@(test)
test_line_index_at_offset_without_lines :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "abc")
	defer destroy_test_editor(&ed, &buf)

	clear(&ed.lines)
	testing.expect_value(t, line_index_at_offset(&ed, 0), 0)
	testing.expect_value(t, line_index_at_offset(&ed, 99), 0)
}

@(test)
test_clamp_scroll :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "0\n1\n2\n3\n4")
	defer destroy_test_editor(&ed, &buf)

	ed.first_view_line = -5
	clamp_scroll(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 0)

	ed.first_view_line = 10
	clamp_scroll(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 3)

	ed.first_view_line = 2
	clamp_scroll(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 2)

	ed.first_view_line = 2
	clamp_scroll(&ed, 10)
	testing.expect_value(t, ed.first_view_line, 0)

	ed.first_view_line = 10
	clamp_scroll(&ed, 1)
	testing.expect_value(t, ed.first_view_line, 4)
}

@(test)
test_ensure_caret_visible :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "0\n1\n2\n3\n4")
	defer destroy_test_editor(&ed, &buf)

	// caret on line 3, view starting at line 0, 2 visible lines
	ed.first_view_line = 0
	ed.state.selection = {6, 6}
	ensure_caret_visible(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 2)

	// caret on line 0, view below
	ed.first_view_line = 3
	ed.state.selection = {0, 0}
	ensure_caret_visible(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 0)

	// caret already visible, view unchanged
	ed.first_view_line = 2
	ed.state.selection = {4, 4}
	ensure_caret_visible(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 2)

	// caret on line 3, 3 visible lines
	ed.first_view_line = 0
	ed.state.selection = {6, 6}
	ensure_caret_visible(&ed, 3)
	testing.expect_value(t, ed.first_view_line, 1)

	// caret at end of text belongs to last line
	ed.first_view_line = 0
	ed.state.selection = {9, 9}
	ensure_caret_visible(&ed, 2)
	testing.expect_value(t, ed.first_view_line, 3)
}

@(test)
test_is_vertical_command :: proc(t: ^testing.T) {
	vertical := [?]edit.Command {
		.Up,
		.Down,
		.Page_Up,
		.Page_Down,
		.Select_Up,
		.Select_Down,
		.Select_Page_Up,
		.Select_Page_Down,
	}
	for cmd in vertical {
		testing.expect_value(t, is_vertical_command(cmd), true)
	}

	horizontal := [?]edit.Command {
		.None,
		.Left,
		.Right,
		.Word_Left,
		.Word_Right,
		.Select_Left,
		.Select_Right,
		.Select_Word_Left,
		.Select_Word_Right,
		.Hard_Line_Start,
		.Hard_Line_End,
		.Backspace,
		.Delete,
		.New_Line,
		.Copy,
		.Cut,
		.Paste,
		.Undo,
		.Redo,
		.Select_All,
		.Select_Word,
		.Select_Hard_Line,
	}
	for cmd in horizontal {
		testing.expect_value(t, is_vertical_command(cmd), false)
	}
}

@(test)
test_mods_match :: proc(t: ^testing.T) {
	// shift must match exactly
	testing.expect_value(t, mods_match(.None, false, false, false, true), false)
	testing.expect_value(t, mods_match(.None, false, false, true, false), false)
	testing.expect_value(t, mods_match(.None, false, false, true, true), true)

	// no modifier requires neither primary nor word
	testing.expect_value(t, mods_match(.None, true, false, false, false), false)
	testing.expect_value(t, mods_match(.None, false, true, false, false), false)

	when ODIN_OS == .Darwin {
		testing.expect_value(t, mods_match(.Primary, true, false, false, false), true)
		testing.expect_value(t, mods_match(.Primary, true, false, true, true), true)
		testing.expect_value(t, mods_match(.Primary, true, true, false, false), false)
		testing.expect_value(t, mods_match(.Primary, false, false, false, false), false)

		testing.expect_value(t, mods_match(.Word, false, true, false, false), true)
		testing.expect_value(t, mods_match(.Word, false, true, true, true), true)
		testing.expect_value(t, mods_match(.Word, true, true, false, false), false)
		testing.expect_value(t, mods_match(.Word, false, false, false, false), false)
	} else {
		testing.expect_value(t, mods_match(.Primary, true, false, false, false), true)
		testing.expect_value(t, mods_match(.Primary, true, true, false, false), true)
		testing.expect_value(t, mods_match(.Primary, false, false, false, false), false)

		testing.expect_value(t, mods_match(.Word, false, true, false, false), true)
		testing.expect_value(t, mods_match(.Word, true, true, false, false), true)
		testing.expect_value(t, mods_match(.Word, false, false, false, false), false)
	}
}

@(test)
test_outdent_removes_tab_and_spaces :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "\tfoo\n    bar\nbaz")
	defer destroy_test_editor(&ed, &buf)

	ed.state.selection = {1, 1}
	testing.expect(t, outdent(&ed))
	testing.expect_value(t, strings.to_string(buf.builder), "foo\n    bar\nbaz")

	ed.state.selection = {9, 9}
	testing.expect(t, outdent(&ed))
	testing.expect_value(t, strings.to_string(buf.builder), "foo\nbar\nbaz")

	ed.state.selection = {8, 8}
	testing.expect(t, !outdent(&ed))
}

@(test)
test_auto_indent_keeps_leading_whitespace :: proc(t: ^testing.T) {
	ed: Editor
	buf: buffer.Buffer
	make_test_editor(&ed, &buf, "\t\tfoo")
	defer destroy_test_editor(&ed, &buf)

	ed.state.selection = {5, 5}
	edit.perform_command(&ed.state, .New_Line)
	testing.expect_value(t, strings.to_string(buf.builder), "\t\tfoo\n\t\t")
}
