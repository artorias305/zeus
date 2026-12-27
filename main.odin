package main

import "./buffer"
import "./editor"
import "./file_explorer"
import "./palette"
import "./renderer"
import "./statusline"
import "./syntax"
import "./ui"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import rl "vendor:raylib"

Command :: enum {
	New_File,
	Save_File,
	Save_File_As,
	Open_File,
	Toggle_Statusline,
	Change_Syntax,
}

COMMAND_ITEMS :: []palette.Item {
	{"New File", int(Command.New_File)},
	{"Save File", int(Command.Save_File)},
	{"Save File As", int(Command.Save_File_As)},
	{"Open File", int(Command.Open_File)},
	{"Toggle Statusline", int(Command.Toggle_Statusline)},
	{"Change Syntax Highlighting", int(Command.Change_Syntax)},
}

LANGUAGE_ITEMS :: []palette.Item {
	{"Plain", int(syntax.Language.Plain)},
	{"Odin", int(syntax.Language.Odin)},
}

Palette_Mode :: enum {
	Commands,
	Languages,
}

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

	language := syntax.language_for_filename(buf.filename)
	renderer.set_language(&rend, language)

	ui_ctx := ui.init(ui.Config{font = gui_font, font_size = gui_font_size})
	defer ui.destroy(&ui_ctx)

	sources_directory, err := os.get_working_directory(context.allocator)
	assert(err == nil)
	defer delete(sources_directory)

	exp := file_explorer.FileExplorer {
		source_directory = sources_directory,
		should_draw      = false,
	}

	pal: palette.Palette
	pal_mode := Palette_Mode.Commands
	show_statusline := true

	for !rl.WindowShouldClose() {
		defer free_all(context.temp_allocator)

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(rl.BLACK)

		ui.begin_frame(&ui_ctx)

		popup_open := exp.should_draw || pal.should_draw

		if buffer.file_changed_externally(buf) && buffer.reload(&buf) {
			editor.reload(&ed)
		}

		if !popup_open && !ui.captures_keyboard(&ui_ctx) {
			editor.update(
				&ed,
				f32(rl.GetScreenHeight()),
				rend.line_height,
				rend.font,
				rend.font_size,
			)
		}
		renderer.draw(&rend, &ed)
		if show_statusline {
			statusline.draw(&ui_ctx, &buf, &ed, language)
		}

		if !popup_open && !ui.captures_keyboard(&ui_ctx) {
			if primary_mod_down() && rl.IsKeyPressed(.O) {
				exp.mode = .Open
				exp.should_draw = true
			}

			if primary_mod_down() && shift_mod_down() && rl.IsKeyPressed(.P) {
				pal_mode = .Commands
				palette.open(&pal, COMMAND_ITEMS, "Type a command...")
			}

			if primary_mod_down() && rl.IsKeyPressed(.S) {
				if !buffer.save(&buf) {
					fmt.eprintfln("Failed to save %s", buf.filename)
				}
			}
		}

		if exp.should_draw {
			if open_path, should_open := file_explorer.draw_and_update(&exp, &ui_ctx);
			   should_open {
				if exp.mode == .Save_As {
					if buffer.save_as(&buf, open_path) {
						language = syntax.language_for_filename(buf.filename)
						renderer.set_language(&rend, language)
					} else {
						fmt.eprintfln("Failed to save %s", open_path)
					}
				} else {
					editor.destroy(&ed)
					buffer.destroy(&buf)
					buf = buffer.from_filename(open_path)
					editor.init(&ed, &buf)

					language = syntax.language_for_filename(buf.filename)
					renderer.set_language(&rend, language)
				}
			}
		}

		if pal.should_draw {
			if value, chosen := palette.draw_and_update(&pal, &ui_ctx); chosen {
				switch pal_mode {
				case .Commands:
					switch Command(value) {
					case .New_File:
						exp.mode = .Open
						exp.should_draw = true
					case .Save_File:
						if !buffer.save(&buf) {
							fmt.eprintfln("Failed to save %s", buf.filename)
						}
					case .Save_File_As:
						exp.mode = .Save_As
						exp.should_draw = true
					case .Open_File:
						exp.mode = .Open
						exp.should_draw = true
					case .Toggle_Statusline:
						show_statusline = !show_statusline
					case .Change_Syntax:
						pal_mode = .Languages
						palette.open(&pal, LANGUAGE_ITEMS, "Select syntax highlighting...")
					}
				case .Languages:
					language = syntax.Language(value)
					renderer.set_language(&rend, language)
				}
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

shift_mod_down :: proc() -> bool {
	return rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
}
