package buffer

import "core:os"
import "core:strings"
import "core:time"

Buffer :: struct {
	filename:   string,
	builder:    strings.Builder,
	saved_text: string,
	last_saved: time.Time,
	dirty:      bool,
	revision:   u64,
}

from_filename :: proc(filename: string) -> Buffer {
	file_data, err := os.read_entire_file(filename, context.allocator)
	assert(err == nil)
	defer delete(file_data)

	buf := Buffer {
		filename = strings.clone(filename),
		builder  = strings.builder_make(),
	}

	set_builder_content(&buf.builder, file_data)
	buf.revision = 1
	buf.saved_text = strings.clone(strings.to_string(buf.builder))

	info, stat_err := os.stat(filename, context.temp_allocator)
	if stat_err == nil {
		buf.last_saved = info.modification_time
		os.file_info_delete(info, context.temp_allocator)
	}

	return buf
}

save :: proc(buf: ^Buffer) -> bool {
	if os.write_entire_file(buf.filename, strings.to_string(buf.builder)) != nil {
		return false
	}

	update_saved_text(buf)
	buf.dirty = false

	info, err := os.stat(buf.filename, context.temp_allocator)
	if err == nil {
		buf.last_saved = info.modification_time
		os.file_info_delete(info, context.temp_allocator)
	}

	return true
}

save_as :: proc(buf: ^Buffer, filename: string) -> bool {
	if os.write_entire_file(filename, strings.to_string(buf.builder)) != nil {
		return false
	}

	delete(buf.filename)
	buf.filename = strings.clone(filename)
	update_saved_text(buf)
	buf.dirty = false

	info, err := os.stat(filename, context.temp_allocator)
	if err == nil {
		buf.last_saved = info.modification_time
		os.file_info_delete(info, context.temp_allocator)
	}

	return true
}

destroy :: proc(buf: ^Buffer) {
	strings.builder_destroy(&buf.builder)
	delete(buf.filename)
	delete(buf.saved_text)
	buf^ = {}
}

mark_modified :: proc(buf: ^Buffer) {
	buf.dirty = true
	buf.revision += 1
}

sync_modified_after_history :: proc(buf: ^Buffer) {
	buf.dirty = strings.to_string(buf.builder) != buf.saved_text
	buf.revision += 1
}

is_modified :: proc(buf: ^Buffer) -> bool {
	return buf.dirty
}

file_changed_externally :: proc(buf: Buffer) -> bool {
	info, err := os.stat(buf.filename, context.temp_allocator)
	if err != nil {
		return false
	}
	defer os.file_info_delete(info, context.temp_allocator)

	return time.diff(info.modification_time, buf.last_saved) != 0
}

reload :: proc(buf: ^Buffer) -> bool {
	file_data, err := os.read_entire_file(buf.filename, context.allocator)
	if err != nil {
		return false
	}
	defer delete(file_data)

	set_builder_content(&buf.builder, file_data)
	buf.revision += 1
	update_saved_text(buf)
	buf.dirty = false

	info, stat_err := os.stat(buf.filename, context.temp_allocator)
	if stat_err == nil {
		buf.last_saved = info.modification_time
		os.file_info_delete(info, context.temp_allocator)
	}

	return true
}

@(private)
update_saved_text :: proc(buf: ^Buffer) {
	delete(buf.saved_text)
	buf.saved_text = strings.clone(strings.to_string(buf.builder))
}

@(private)
set_builder_content :: proc(builder: ^strings.Builder, data: []byte) {
	strings.builder_reset(builder)

	when ODIN_OS == .Windows {
		replaced, was_allocation := strings.replace_all(string(data), "\r\n", "\n")
		defer if was_allocation {delete(replaced)}
		strings.write_string(builder, replaced)
	} else {
		strings.write_string(builder, string(data))
	}
}
