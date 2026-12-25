package buffer

import "core:os"
import "core:strings"

Buffer :: struct {
	content: string,
	lines:   []string,
}

from_filename :: proc(filename: string) -> Buffer {
	file_data, err := os.read_entire_file(filename, context.allocator)
	assert(err == nil)
	defer delete(file_data)

	content := strings.clone(string(file_data))

	when ODIN_OS == .Windows {
		replaced, was_allocation := strings.replace_all(content, "\r\n", "\n")
		if was_allocation {
			delete(content)
			content = replaced
		}
	}

	lines, split_err := strings.split(content, "\n")
	assert(split_err == nil)

	return Buffer {
		content = content,
		lines = lines,
	}
}

destroy :: proc(buf: ^Buffer) {
	delete(buf.lines)
	delete(buf.content)
	buf^ = {}
}

line_count :: proc(buf: ^Buffer) -> int {
	return len(buf.lines)
}

line_at :: proc(buf: ^Buffer, index: int) -> string {
	if index < 0 || index >= len(buf.lines) {
		return ""
	}
	return buf.lines[index]
}

line_length :: proc(buf: ^Buffer, index: int) -> int {
	return len(line_at(buf, index))
}
