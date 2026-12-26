package file_explorer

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
