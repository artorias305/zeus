package buffer

import "core:os"
import "core:strings"

Buffer :: struct {
	filename: string,
	builder:  strings.Builder,
}

from_filename :: proc(filename: string) -> Buffer {
	file_data, err := os.read_entire_file(filename, context.allocator)
	assert(err == nil)
	defer delete(file_data)

	buf := Buffer{
		filename = strings.clone(filename),
		builder  = strings.builder_make(),
	}

	content := string(file_data)
	when ODIN_OS == .Windows {
		replaced, was_allocation := strings.replace_all(content, "\r\n", "\n")
		defer if was_allocation { delete(replaced) }
		strings.write_string(&buf.builder, replaced)
	} else {
		strings.write_string(&buf.builder, content)
	}

	return buf
}

destroy :: proc(buf: ^Buffer) {
	strings.builder_destroy(&buf.builder)
	delete(buf.filename)
	buf^ = {}
}

line_count :: proc(buf: ^Buffer) -> int {
	text := strings.to_string(buf.builder)
	count := 1
	for i in 0 ..< len(text) {
		if text[i] == '\n' {
			count += 1
		}
	}
	return count
}

line_bounds :: proc(buf: ^Buffer, index: int) -> (start, end: int, ok: bool) {
	if index < 0 {
		return 0, 0, false
	}

	text := strings.to_string(buf.builder)
	line := 0
	start = 0
	for i in 0 ..< len(text) {
		if text[i] == '\n' {
			if line == index {
				return start, i, true
			}
			line += 1
			start = i + 1
		}
	}

	if line == index {
		return start, len(text), true
	}
	return 0, 0, false
}

line_at :: proc(buf: ^Buffer, index: int) -> string {
	start, end, ok := line_bounds(buf, index)
	if !ok {
		return ""
	}
	text := strings.to_string(buf.builder)
	return text[start:end]
}

line_length :: proc(buf: ^Buffer, index: int) -> int {
	start, end, ok := line_bounds(buf, index)
	if !ok {
		return 0
	}
	return end - start
}
