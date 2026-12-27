package syntax

import "core:testing"

@(test)
test_language_for_filename :: proc(t: ^testing.T) {
	testing.expect_value(t, language_for_filename("main.odin"), Language.Odin)
	testing.expect_value(t, language_for_filename("notes.txt"), Language.Plain)
}

@(test)
test_plain_language_emits_single_token :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "hello world", .Plain, 1)
	tokens := line_tokens(&h, 0)
	testing.expect_value(t, len(tokens), 1)
	testing.expect_value(t, tokens[0].kind, Kind.Plain)
}

@(test)
test_keywords_numbers_and_comments :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "proc main() { // hi\n\treturn 42\n}", .Odin, 1)

	tokens := line_tokens(&h, 0)
	testing.expect_value(t, tokens[0].kind, Kind.Keyword) // "proc"
	testing.expect(t, last_token_kind(tokens) == .Comment)

	tokens = line_tokens(&h, 1)
	testing.expect(t, last_token_kind(tokens) == .Number) // "42"
}

@(test)
test_strings_with_escapes :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, `s := "a \" b"`, .Odin, 1)
	tokens := line_tokens(&h, 0)
	testing.expect(t, contains_kind(tokens, .String))
	testing.expect(t, tokens_end_at_line_end(tokens, 13))
}

@(test)
test_multiline_block_comment_state :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "/* a\nb */ x", .Odin, 1)

	tokens := line_tokens(&h, 0)
	testing.expect_value(t, tokens[len(tokens) - 1].kind, Kind.Comment)

	tokens = line_tokens(&h, 1)
	testing.expect_value(t, tokens[0].kind, Kind.Comment)
}

@(test)
test_backtick_string_spans_lines :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "x := `a\nb`", .Odin, 1)

	tokens := line_tokens(&h, 0)
	testing.expect_value(t, tokens[len(tokens) - 1].kind, Kind.String)
	tokens = line_tokens(&h, 1)
	testing.expect_value(t, tokens[0].kind, Kind.String)
}

@(test)
test_update_is_noop_on_same_revision :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "aa", .Odin, 1)
	update(&h, "if", .Odin, 1)
	testing.expect_value(t, len(h.tokens), 1)
	testing.expect_value(t, h.tokens[0].kind, Kind.Plain)
}

@(test)
test_line_ranges_cover_each_line :: proc(t: ^testing.T) {
	h := init()
	defer destroy(&h)
	update(&h, "a\nb\n", .Odin, 1)
	testing.expect_value(t, len(h.line_ranges), 3) // trailing empty line
}

@(private)
last_token_kind :: proc(tokens: []Token) -> Kind {
	if len(tokens) == 0 {
		return .Plain
	}
	return tokens[len(tokens) - 1].kind
}

@(private)
contains_kind :: proc(tokens: []Token, kind: Kind) -> bool {
	for tok in tokens {
		if tok.kind == kind {
			return true
		}
	}
	return false
}

@(private)
tokens_end_at_line_end :: proc(tokens: []Token, line_end: int) -> bool {
	if len(tokens) == 0 {
		return false
	}
	return tokens[len(tokens) - 1].end == line_end
}
