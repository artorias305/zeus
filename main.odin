package main

import "./buffer"
import "./editor"
import "./file_explorer"
import "./renderer"
import "./statusline"
import "./syntax"
import "./ui"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import rl "vendor:raylib"

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	if len(os.args) != 2 {
		fmt.eprintfln("Usage: %s <file>", os.args[0])
		return
	}

	rl.SetConfigFlags({.WINDOW_RESIZABLE, .WINDOW_HIGHDPI})

	rl.InitWindow(1280, 720, "Zeus")
	defer rl.CloseWindow()

	rl.SetExitKey(.KEY_NULL)
	rl.SetTargetFPS(120)

	dpi_scale := rl.GetWindowScaleDPI().x

	buf := buffer.from_filename(os.args[1])
	defer buffer.destroy(&buf)

	ed: editor.Editor
	editor.init(&ed, &buf)
	defer editor.destroy(&ed)

	mono_font_size :: 16
	gui_font_size :: 18

	mono_atlas_size := cast(i32)math.round(mono_font_size * dpi_scale)

	mono_font := rl.LoadFontEx("assets/fonts/jetbrains-mono.ttf", mono_atlas_size, nil, 0)
	rl.SetTextureFilter(mono_font.texture, .POINT)

	gui_font := rl.LoadFontEx("assets/fonts/inter.ttf", mono_atlas_size, nil, 0)
	rl.SetTextureFilter(gui_font.texture, .POINT)

	rend := renderer.init(mono_font, 16, dpi_scale)
	defer renderer.destroy(&rend)

	renderer.set_language(&rend, syntax.language_for_filename(buf.filename))

	ui_ctx := ui.init(ui.Config{font = gui_font, font_size = gui_font_size})
	defer ui.destroy(&ui_ctx)

	sources_directory, err := os.get_working_directory(context.allocator)
	assert(err == nil)
	defer delete(sources_directory)

	exp := file_explorer.FileExplorer {
		source_directory = sources_directory,
		should_draw      = false,
	}

	for !rl.WindowShouldClose() {
		defer free_all(context.temp_allocator)

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(rl.BLACK)

		ui.begin_frame(&ui_ctx)

		if buffer.file_changed_externally(buf) && buffer.reload(&buf) {
			editor.reload(&ed)
		}

		if !exp.should_draw && !ui.captures_keyboard(&ui_ctx) {
			editor.update(
				&ed,
				f32(rl.GetScreenHeight()),
				rend.line_height,
				rend.font,
				rend.font_size,
			)
		}
		renderer.draw(&rend, &ed)
		statusline.draw(&ui_ctx, &buf, &ed)

		if !exp.should_draw &&
		   !ui.captures_keyboard(&ui_ctx) &&
		   primary_mod_down() &&
		   rl.IsKeyPressed(.O) {
			exp.should_draw = true
		}

		if !exp.should_draw && primary_mod_down() && rl.IsKeyPressed(.S) {
			if !buffer.save(&buf) {
				fmt.eprintfln("Failed to save %s", buf.filename)
			}
		}

		if exp.should_draw {
			if open_path, should_open := file_explorer.draw_and_update(&exp, &ui_ctx);
			   should_open {
				editor.destroy(&ed)
				buffer.destroy(&buf)
				buf = buffer.from_filename(open_path)
				editor.init(&ed, &buf)

				renderer.set_language(&rend, syntax.language_for_filename(buf.filename))
			}
		}
	}
}

primary_mod_down :: proc() -> bool {
	when ODIN_OS == .Darwin {
		return rl.IsKeyDown(.LEFT_SUPER) || rl.IsKeyDown(.RIGHT_SUPER)
	}
	return rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
}
