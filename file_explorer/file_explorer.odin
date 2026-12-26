package file_explorer

import rl "vendor:raylib"

FILE_EXPLORER_SIZE :: 300

FileExplorer :: struct {
	source_directory: string,
	should_draw:      bool,
}

draw_and_update :: proc(exp: ^FileExplorer) {
	target := explorer_position_and_size()

	rl.DrawRectangleRec(target, rl.DARKGRAY)
	rl.DrawRectangleLinesEx(target, 1, rl.GRAY)

	exp.should_draw = true
	if rl.IsKeyPressed(.ESCAPE) {
		exp.should_draw = false
	}
}

@(private)
explorer_position_and_size :: proc() -> rl.Rectangle {
	screen_width := rl.GetScreenWidth()
	screen_height := rl.GetScreenHeight()

	explorer_width := cast(f32)screen_width / 2
	explorer_height := cast(f32)screen_height / 2

	padding_x := cast(int)(cast(f32)screen_width * 0.1)
	padding_y := cast(int)(cast(f32)screen_height * 0.1)

	x := max(cast(f32)padding_x, cast(f32)screen_width / 2 - explorer_width / 2)
	y := cast(f32)padding_y

	return {width = explorer_width, height = explorer_height, x = x, y = y}
}
