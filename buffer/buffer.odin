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

	buf := Buffer {
		filename = strings.clone(filename),
		builder  = strings.builder_make(),
	}

	when ODIN_OS == .Windows {
		replaced, was_allocation := strings.replace_all(string(file_data), "\r\n", "\n")
		defer if was_allocation {delete(replaced)}
		strings.write_string(&buf.builder, replaced)
	} else {
		strings.write_string(&buf.builder, string(file_data))
	}

	return buf
}

save :: proc(buf: ^Buffer) -> bool {
	return os.write_entire_file(buf.filename, strings.to_string(buf.builder)) == nil
}

destroy :: proc(buf: ^Buffer) {
	strings.builder_destroy(&buf.builder)
	delete(buf.filename)
	buf^ = {}
}
