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

    rl.InitWindow(1280, 720, "Zeus")
    defer rl.CloseWindow()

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

    data := strings.clone_to_cstring(normalized)

    for !rl.WindowShouldClose() {
        rl.BeginDrawing()
        defer rl.EndDrawing()

        rl.ClearBackground(rl.BLACK)
        rl.DrawText(data, 0, 0, 16, rl.WHITE)
    }
}
