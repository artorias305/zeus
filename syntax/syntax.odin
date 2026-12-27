package syntax
import "core:strings"

Language :: enum {
	Plain,
	Odin,
}

Kind :: enum {
	Plain,
	Keyword,
	String,
	Comment,
	Number,
	Type,
	Punctuation,
}

Token :: struct {
	start, end: int, // absolute byte offsets in document text
	kind:       Kind,
}

Token_Range :: struct {
	start, count: int, // slice into Highlighter.tokens
}

Line_State :: struct {
	in_block_comment:   bool,
	in_backtick_string: bool,
}

Highlighter :: struct {
	revision:    u64,
	language:    Language,
	text_len:    int,
	tokens:      [dynamic]Token,
	line_ranges: [dynamic]Token_Range,
	initialized: bool,
}


language_for_filename :: proc(filename: string) -> Language {
	switch {
	case strings.has_suffix(filename, ".odin"):
		return .Odin
	}
	return .Plain
}

init :: proc() -> Highlighter {
	return Highlighter {
		tokens = make([dynamic]Token),
		language = .Plain,
		line_ranges = make([dynamic]Token_Range),
	}
}

destroy :: proc(h: ^Highlighter) {
	delete(h.tokens)
	delete(h.line_ranges)
	h^ = {}
}

update :: proc(h: ^Highlighter, text: string, lang: Language, revision: u64) {
	if h.initialized && h.revision == revision && h.language == lang && h.text_len == len(text) {
		return
	}

	h.initialized = true
	h.revision = revision
	h.language = lang
	h.text_len = len(text)

	tokenize(h, text, lang)
}

line_tokens :: proc(h: ^Highlighter, line_index: int) -> []Token {
	if line_index < 0 || line_index >= len(h.line_ranges) {
		return nil
	}
	r := h.line_ranges[line_index]
	return h.tokens[r.start:r.start + r.count]
}

@(private)
tokenize :: proc(h: ^Highlighter, text: string, lang: Language) {
	clear(&h.tokens)
	clear(&h.line_ranges)

	state: Line_State
	line_start := 0

	for i in 0 ..< len(text) {
		if text[i] != '\n' {
			continue
		}

		range_start := len(h.tokens)
		tokenize_line(h, text, line_start, i, lang, &state)
		append(&h.line_ranges, Token_Range{range_start, len(h.tokens) - range_start})
		line_start = i + 1
	}

	range_start := len(h.tokens)
	tokenize_line(h, text, line_start, len(text), lang, &state)
	append(&h.line_ranges, Token_Range{range_start, len(h.tokens) - range_start})
}

@(private)
emit :: proc(h: ^Highlighter, start, end: int, kind: Kind) {
	if start >= end {
		return
	}
	if len(h.tokens) > 0 {
		last := &h.tokens[len(h.tokens) - 1]
		if last.kind == kind && last.end == start {
			last.end = end
			return
		}
	}
	append(&h.tokens, Token{start, end, kind})
}

tokenize_line :: proc(
	h: ^Highlighter,
	text: string,
	line_start, line_end: int,
	lang: Language,
	state: ^Line_State,
) {
	if lang == .Plain {
		emit(h, line_start, line_end, .Plain)
		return
	}

	i := line_start
	for i < line_end {
		// continue a construct started on an earlier line
		if state.in_block_comment {
			start := i
			for i < line_end && !(text[i] == '*' && i + 1 < line_end && text[i + 1] == '/') {
				i += 1
			}
			if i < line_end {
				i += 2
				state.in_block_comment = false
			}
			emit(h, start, i, .Comment)
			continue
		}

		if state.in_backtick_string {
			start := i
			for i < line_end && text[i] != '`' {
				i += 1
			}
			if i < line_end && text[i] == '`' {
				i += 1
				state.in_backtick_string = false
			}
			emit(h, start, i, .String)
			continue
		}

		c := text[i]

		switch {
		case c == '/' && i + 1 < line_end && text[i + 1] == '/':
			emit(h, i, line_end, .Comment)
			i = line_end

		case c == '/' && i + 1 < line_end && text[i + 1] == '*':
			start := i
			i += 2
			for i < line_end && !(text[i] == '*' && i + 1 < line_end && text[i + 1] == '/') {
				i += 1
			}
			if i < line_end {
				i += 2
			} else {
				state.in_block_comment = true
			}
			emit(h, start, i, .Comment)

		case c == '"':
			start := i
			i += 1
			for i < line_end {
				if text[i] == '\\' && i + 1 < line_end {
					i += 2
					continue
				}
				if text[i] == '"' {
					i += 1
					break
				}
				i += 1
			}
			emit(h, start, i, .String)

		case c == '\'':
			start := i
			i += 1
			for i < line_end {
				if text[i] == '\\' && i + 1 < line_end {
					i += 2
					continue
				}
				if text[i] == '\'' {
					i += 1
					break
				}
				i += 1
			}
			emit(h, start, i, .String)

		case c == '`':
			start := i
			i += 1
			for i < line_end && text[i] != '`' {
				i += 1
			}
			if i < line_end {
				i += 1
			} else {
				state.in_backtick_string = true
			}
			emit(h, start, i, .String)

		case is_ident_start(c):
			start := i
			i += 1
			for i < line_end && is_ident_continue(text[i]) {
				i += 1
			}
			word := text[start:i]
			kind := Kind.Keyword if is_keyword(word) else Kind.Plain
			emit(h, start, i, kind)

		case is_digit(c):
			start := i
			i += 1
			for i < line_end && is_number_char(text[i]) {
				i += 1
			}
			emit(h, start, i, .Number)

		case:
			start := i
			i += 1
			for i < line_end && !starts_token(text, i, line_end) {
				i += 1
			}
			emit(h, start, i, .Punctuation)
		}
	}
}

@(private)
starts_token :: proc(text: string, i, line_end: int) -> bool {
	c := text[i]
	if is_ident_start(c) || is_digit(c) {
		return true
	}
	if c == '"' || c == '\'' || c == '`' {
		return true
	}
	if c == '/' && i + 1 < line_end && (text[i + 1] == '/' || text[i + 1] == '*') {
		return true
	}
	return false
}

@(private)
is_ident_start :: proc(c: byte) -> bool {
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

@(private)
is_ident_continue :: proc(c: byte) -> bool {
	return is_ident_start(c) || is_digit(c)
}

@(private)
is_digit :: proc(c: byte) -> bool {
	return c >= '0' && c <= '9'
}

@(private)
is_number_char :: proc(c: byte) -> bool {
	return is_digit(c) ||
		is_ident_start(c) || // hex digits, 0x1f, 1e10
		c == '.' || c == '_'
}

@(private)
is_keyword :: proc(word: string) -> bool {
	switch word {
	case "asm",
	     "auto_cast",
	     "bit_field",
	     "bit_set",
	     "break",
	     "case",
	     "cast",
	     "context",
	     "continue",
	     "defer",
	     "distinct",
	     "do",
	     "dynamic",
	     "else",
	     "enum",
	     "fallthrough",
	     "for",
	     "foreign",
	     "if",
	     "import",
	     "in",
	     "map",
	     "matrix",
	     "not_in",
	     "or_break",
	     "or_continue",
	     "or_else",
	     "or_return",
	     "package",
	     "proc",
	     "return",
	     "struct",
	     "switch",
	     "transmute",
	     "typeid",
	     "union",
	     "using",
	     "when",
	     "where":
		return true
	}
	return false
}
