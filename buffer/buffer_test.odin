package buffer

import "core:os"
import "core:strings"
import "core:testing"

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
