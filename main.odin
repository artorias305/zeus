package main

import rl "vendor:raylib"
import "core:os"
import "core:strings"
import "core:fmt"

main :: proc() {
    if len(os.args) != 2 {
        fmt.eprintfln("Usage: %s <file>", os.args[0])
        return
    }

    rl.SetConfigFlags({.WINDOW_RESIZABLE})

    rl.InitWindow(1280, 720, "Zeus")
    defer rl.CloseWindow()

    rl.SetExitKey(.KEY_NULL)
    rl.SetTargetFPS(120)

    file_data, err := os.read_entire_file(os.args[1], context.allocator)
    assert(err == nil)
    defer delete(file_data)

    normalized := string(file_data)
    was_allocation: bool

    when ODIN_OS == .Windows {
        normalized, was_allocation = strings.replace_all(normalized, "\r\n", "\n")
    }

    defer if was_allocation {
        delete(normalized)
    }

    lines := strings.split(normalized, "\n")

    buffer := Buffer{
        lines = lines,
        first_view_line = 0,
        cursor_position = {0, 0}
    }

    font_size :: 16
    line_height :: font_size * 1.25

    font := rl.LoadFontEx("assets/fonts/jetbrains-mono.ttf", font_size, nil, 0)
    defer rl.UnloadFont(font)

    char_size := rl.MeasureTextEx(font, "M", font_size, 0)

    for !rl.WindowShouldClose() {
        defer free_all(context.temp_allocator)

        wheel := rl.GetMouseWheelMove()

        visible_lines := rl.GetScreenHeight() / line_height

        buffer.first_view_line -= cast(int)(wheel * 3)

        max_scroll := max(0, len(buffer.lines) - cast(int)visible_lines)

        buffer.first_view_line = clamp(buffer.first_view_line, 0, max_scroll)

        if rl.IsKeyPressed(.LEFT) {
            buffer.cursor_position.x = max(buffer.cursor_position.x - 1, 0)
        }
        if rl.IsKeyPressed(.RIGHT) {
            buffer.cursor_position.x = min(buffer.cursor_position.x + 1, cast(f32)len(buffer.lines[cast(int)buffer.cursor_position.y]))
        }
        if rl.IsKeyPressed(.DOWN) {
            buffer.cursor_position.y = min(buffer.cursor_position.y + 1, cast(f32)len(buffer.lines) - 1)
        }
        if rl.IsKeyPressed(.UP) {
            buffer.cursor_position.y = max(buffer.cursor_position.y - 1, 0)
        }

        if rl.IsMouseButtonPressed(.LEFT) {
            mouse_position := rl.GetMousePosition()

            cursor_cell: [2]int = {cast(int)(mouse_position.x / char_size.x), cast(int)(mouse_position.y / line_height)}

            cursor_cell.x = min(cursor_cell.x, len(buffer.lines[cursor_cell.y]))

            buffer.cursor_position = {cast(f32)cursor_cell.x, cast(f32)cursor_cell.y}
        }

        rl.BeginDrawing()
        defer rl.EndDrawing()

        rl.ClearBackground(rl.BLACK)

        for i in 0 ..< visible_lines {
            line_index := buffer.first_view_line + cast(int)i

            if line_index >= len(buffer.lines) {
                break
            }

            line := strings.clone_to_cstring(buffer.lines[line_index], context.temp_allocator)

            rl.DrawTextEx(font, line, {0, cast(f32)(i * line_height)}, font_size, 0, rl.WHITE)
        }

        // draw cursor
        cursor_x := buffer.cursor_position.x * char_size.x
        cursor_y := (buffer.cursor_position.y - cast(f32)buffer.first_view_line) * line_height

        line := buffer.lines[cast(int)buffer.cursor_position.y]

        if cast(int)buffer.cursor_position.x < len(line) {
            character := strings.clone_to_cstring(
                line[cast(int)buffer.cursor_position.x:][:1],
                context.temp_allocator,
            )

            rl.DrawRectangle(
                cast(i32)cursor_x,
                cast(i32)cursor_y,
                cast(i32)char_size.x,
                cast(i32)line_height,
                rl.WHITE,
            )

            rl.DrawTextEx(
                font,
                character,
                {cursor_x, cursor_y},
                font_size,
                0,
                rl.BLACK,
            )
        } else {
            rl.DrawRectangle(
                cast(i32)cursor_x,
                cast(i32)cursor_y,
                cast(i32)char_size.x,
                cast(i32)line_height,
                rl.WHITE,
            )
        }
    }
}

Buffer :: struct {
    lines:           []string,
    first_view_line: int,
    cursor_position: rl.Vector2
}
