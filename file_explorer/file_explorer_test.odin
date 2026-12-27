package file_explorer

import "core:os"
import "core:strings"
import "core:testing"

@(test)
test_set_source_directory_updates_state :: proc(t: ^testing.T) {
	exp := FileExplorer {
		idx = 5,
	}

	testing.expect(t, set_source_directory(&exp, "/tmp/zeus_test_explorer"))
	testing.expect_value(t, exp.source_directory, "/tmp/zeus_test_explorer")
	testing.expect_value(t, exp.idx, 0)
}

@(test)
test_set_source_directory_overwrites_without_stale_tail :: proc(t: ^testing.T) {
	exp: FileExplorer

	testing.expect(t, set_source_directory(&exp, "/some/very/long/directory/path"))
	testing.expect(t, set_source_directory(&exp, "/short"))
	testing.expect_value(t, exp.source_directory, "/short")
	testing.expect_value(t, len(exp.source_directory), len("/short"))
}

@(test)
test_set_source_directory_rejects_empty_path :: proc(t: ^testing.T) {
	exp := FileExplorer {
		source_directory = "original",
		idx              = 3,
	}

	testing.expect(t, !set_source_directory(&exp, ""))
	testing.expect_value(t, exp.source_directory, "original")
	testing.expect_value(t, exp.idx, 3)
}

@(test)
test_set_source_directory_accepts_max_length :: proc(t: ^testing.T) {
	path := strings.repeat("b", PATH_BUFFER_SIZE, context.allocator)
	defer delete(path)

	exp := FileExplorer {
		idx = 7,
	}

	testing.expect(t, set_source_directory(&exp, path))
	testing.expect_value(t, len(exp.source_directory), PATH_BUFFER_SIZE)
	testing.expect_value(t, exp.source_directory, path)
	testing.expect_value(t, exp.idx, 0)
}

@(test)
test_set_source_directory_rejects_too_long_path :: proc(t: ^testing.T) {
	path := strings.repeat("c", PATH_BUFFER_SIZE + 1, context.allocator)
	defer delete(path)

	exp := FileExplorer {
		source_directory = "original",
		idx              = 3,
	}

	testing.expect(t, !set_source_directory(&exp, path))
	testing.expect_value(t, exp.source_directory, "original")
	testing.expect_value(t, exp.idx, 3)
}

@(test)
test_contains_ignore_case :: proc(t: ^testing.T) {
	testing.expect(t, contains_ignore_case("Words.txt", "words"))
	testing.expect(t, contains_ignore_case("main.odin", "ODIN"))
	testing.expect(t, !contains_ignore_case("main.odin", "rust"))
	testing.expect(t, contains_ignore_case("anything", ""))
}

@(test)
test_filter_needle_uses_segment_after_last_slash :: proc(t: ^testing.T) {
	testing.expect_value(t, filter_needle("assets/words.txt"), "words.txt")
	testing.expect_value(t, filter_needle("words.txt"), "words.txt")
	testing.expect_value(t, filter_needle("a/b/"), "")
}

@(test)
test_create_file_creates_parent_directories :: proc(t: ^testing.T) {
	dir :: "/tmp/zeus_test_explorer_create"
	path :: "/tmp/zeus_test_explorer_create/assets/words.txt"

	os.remove_all(dir)
	defer os.remove_all(dir)

	testing.expect(t, create_file(path))
	_, exists := entry_info(path)
	testing.expect(t, exists)
}

@(test)
test_resolve_path_joins_relative_and_keeps_absolute :: proc(t: ^testing.T) {
	testing.expect_value(t, resolve_path("/base/dir", "assets/words.txt"), "/base/dir/assets/words.txt")
	testing.expect_value(t, resolve_path("/base/dir", "/tmp/words.txt"), "/tmp/words.txt")
}
