package buffer

import "core:os"
import "core:strings"
import "core:testing"
import "core:time"

@(test)
test_from_filename_reads_content_and_save_roundtrips :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_roundtrip"
	path :: "/tmp/zeus_test_buffer_roundtrip/file.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(
		t,
		os.write_entire_file(path, "hello\nworld\n") == nil,
		"could not write test file",
	)

	buf := from_filename(path)
	defer destroy(&buf)

	testing.expect_value(t, buf.filename, path)
	testing.expect_value(t, strings.to_string(buf.builder), "hello\nworld\n")

	strings.write_string(&buf.builder, "!")
	testing.expect(t, save(&buf), "save should succeed")

	data, read_err := os.read_entire_file(path, context.allocator)
	defer delete(data)
	testing.expect(t, read_err == nil, "could not read saved file")
	testing.expect_value(t, string(data), "hello\nworld\n!")
}

@(test)
test_from_filename_empty_file :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_empty"
	path :: "/tmp/zeus_test_buffer_empty/empty.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(path, "") == nil, "could not write test file")

	buf := from_filename(path)
	defer destroy(&buf)

	testing.expect_value(t, buf.filename, path)
	testing.expect_value(t, strings.to_string(buf.builder), "")
	testing.expect(t, save(&buf), "saving an empty buffer should succeed")

	data, read_err := os.read_entire_file(path, context.allocator)
	defer delete(data)
	testing.expect(t, read_err == nil, "could not read saved file")
	testing.expect_value(t, len(data), 0)
}

@(test)
test_from_filename_preserves_utf8_bytes :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_utf8"
	path :: "/tmp/zeus_test_buffer_utf8/utf8.txt"
	content :: "héllo\n🌍\n日本語\n"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(path, content) == nil, "could not write test file")

	buf := from_filename(path)
	defer destroy(&buf)

	testing.expect_value(t, strings.to_string(buf.builder), content)
	testing.expect(t, save(&buf), "save should succeed")

	data, read_err := os.read_entire_file(path, context.allocator)
	defer delete(data)
	testing.expect(t, read_err == nil, "could not read saved file")
	testing.expect_value(t, string(data), content)
}

@(test)
test_save_returns_false_on_io_error :: proc(t: ^testing.T) {
	buf := Buffer {
		filename = strings.clone("/tmp/zeus_test_buffer_missing_dir/sub/file.txt"),
		builder  = strings.builder_make(),
	}
	defer destroy(&buf)

	strings.write_string(&buf.builder, "data")
	testing.expect(t, !save(&buf), "saving into a missing directory must fail")
}

@(test)
test_destroy_resets_buffer :: proc(t: ^testing.T) {
	buf := Buffer {
		filename = strings.clone("test.txt"),
		builder  = strings.builder_make(),
	}
	strings.write_string(&buf.builder, "content")

	destroy(&buf)

	testing.expect_value(t, buf.filename, "")
	testing.expect_value(t, len(buf.builder.buf), 0)
}

@(test)
test_file_changed_externally_handles_missing_file :: proc(t: ^testing.T) {
	buf := Buffer {
		filename = strings.clone("/tmp/zeus_test_buffer_missing_dir/sub/file.txt"),
		builder  = strings.builder_make(),
	}
	defer destroy(&buf)

	testing.expect_value(t, file_changed_externally(buf), false)
	testing.expect(t, !reload(&buf), "reloading a missing file must fail")
}

@(test)
test_save_updates_last_saved :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_save_tracks_time"
	path :: "/tmp/zeus_test_buffer_save_tracks_time/file.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(path, "hello") == nil, "could not write test file")

	buf := from_filename(path)
	defer destroy(&buf)

	strings.builder_reset(&buf.builder)
	strings.write_string(&buf.builder, "hello again")
	testing.expect(t, save(&buf), "save should succeed")
	testing.expect_value(t, file_changed_externally(buf), false)
}

@(test)
test_reload_updates_buffer_from_external_change :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_reload"
	path :: "/tmp/zeus_test_buffer_reload/file.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(path, "original\n") == nil, "could not write test file")

	buf := from_filename(path)
	defer destroy(&buf)
	testing.expect_value(t, file_changed_externally(buf), false)

	time.sleep(10 * time.Millisecond)
	testing.expect(
		t,
		os.write_entire_file(path, "external\n") == nil,
		"could not overwrite test file",
	)

	testing.expect_value(t, file_changed_externally(buf), true)
	testing.expect(t, reload(&buf), "reload should succeed")
	testing.expect_value(t, strings.to_string(buf.builder), "external\n")
	testing.expect_value(t, file_changed_externally(buf), false)
}

@(test)
test_is_modified_tracks_edits_save_and_reload :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_modified"
	path :: "/tmp/zeus_test_buffer_modified/file.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(path, "hello\n") == nil, "could not write test file")

	buf := from_filename(path)
	defer destroy(&buf)

	testing.expect_value(t, is_modified(&buf), false)

	strings.write_string(&buf.builder, "!")
	mark_modified(&buf)
	testing.expect_value(t, is_modified(&buf), true)

	strings.builder_reset(&buf.builder)
	strings.write_string(&buf.builder, "hello\n")
	testing.expect_value(t, is_modified(&buf), true)

	sync_modified_after_history(&buf)
	testing.expect_value(t, is_modified(&buf), false)

	strings.write_string(&buf.builder, "?")
	mark_modified(&buf)
	testing.expect(t, save(&buf), "save should succeed")
	testing.expect_value(t, is_modified(&buf), false)

	strings.write_string(&buf.builder, "!")
	mark_modified(&buf)
	testing.expect_value(t, is_modified(&buf), true)

	testing.expect(t, reload(&buf), "reload should succeed")
	testing.expect_value(t, is_modified(&buf), false)
}

@(test)
test_save_as_writes_content_and_updates_filename :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_buffer_save_as"
	origin :: "/tmp/zeus_test_buffer_save_as/origin.txt"
	target :: "/tmp/zeus_test_buffer_save_as/target.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)
	testing.expect(t, os.make_directory_all(dir) == nil, "could not create test directory")
	testing.expect(t, os.write_entire_file(origin, "hello\n") == nil, "could not write test file")

	buf := from_filename(origin)
	defer destroy(&buf)

	strings.write_string(&buf.builder, "!")
	mark_modified(&buf)

	testing.expect(t, save_as(&buf, target), "save_as should succeed")
	testing.expect_value(t, buf.filename, target)
	testing.expect_value(t, is_modified(&buf), false)

	data, read_err := os.read_entire_file(target, context.allocator)
	defer delete(data)
	testing.expect(t, read_err == nil, "could not read saved file")
	testing.expect_value(t, string(data), "hello\n!")
}
