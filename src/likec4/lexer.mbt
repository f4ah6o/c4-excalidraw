///|
#derive(Eq, Debug)
priv enum TokenKind {
  Ident(String)
  Str(String)
  Tag(String)
  LBrace
  RBrace
  Eq
  Arrow
  Star
  Comma
  Colon
  Semi
  Eof
}

///|
priv struct Token {
  kind : TokenKind
  line : Int32
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_char(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9') || c == '-' || c == '.'
}

///|
fn tokenize(input : String) -> Array[Token] {
  let chars = input.to_array()
  let n = chars.length()
  let tokens : Array[Token] = []
  let mut i = 0
  let mut line = 1
  while i < n {
    let c = chars[i]
    if c == ' ' || c == '\t' || c == '\r' {
      i += 1
      continue
    }
    if c == '\n' {
      line += 1
      i += 1
      continue
    }
    // Line comment //
    if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      i += 2
      while i < n && chars[i] != '\n' {
        i += 1
      }
      continue
    }
    // Block comment /* ... */
    if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      i += 2
      while i + 1 < n && !(chars[i] == '*' && chars[i + 1] == '/') {
        if chars[i] == '\n' {
          line += 1
        }
        i += 1
      }
      i += 2
      continue
    }
    // Arrow ->
    if c == '-' && i + 1 < n && chars[i + 1] == '>' {
      tokens.push({ kind: Arrow, line, })
      i += 2
      continue
    }
    if c == '{' {
      tokens.push({ kind: LBrace, line, })
      i += 1
      continue
    }
    if c == '}' {
      tokens.push({ kind: RBrace, line, })
      i += 1
      continue
    }
    if c == '=' {
      tokens.push({ kind: Eq, line, })
      i += 1
      continue
    }
    if c == '*' {
      tokens.push({ kind: Star, line, })
      i += 1
      continue
    }
    if c == ',' {
      tokens.push({ kind: Comma, line, })
      i += 1
      continue
    }
    if c == ':' {
      tokens.push({ kind: Colon, line, })
      i += 1
      continue
    }
    if c == ';' {
      tokens.push({ kind: Semi, line, })
      i += 1
      continue
    }
    // String literal '...' or "..."
    if c == '\'' || c == '"' {
      let quote = c
      let start_line = line
      i += 1
      let buf = StringBuilder()
      while i < n && chars[i] != quote {
        if chars[i] == '\\' && i + 1 < n {
          i += 1
          match chars[i] {
            'n' => buf.write_char('\n')
            't' => buf.write_char('\t')
            '\\' => buf.write_char('\\')
            '\'' => buf.write_char('\'')
            '"' => buf.write_char('"')
            other => buf.write_char(other)
          }
          i += 1
        } else {
          if chars[i] == '\n' {
            line += 1
          }
          buf.write_char(chars[i])
          i += 1
        }
      }
      if i < n && chars[i] == quote {
        i += 1
      }
      tokens.push({ kind: Str(buf.to_string()), line: start_line, })
      continue
    }
    // Tag #name
    if c == '#' {
      i += 1
      let buf = StringBuilder()
      while i < n && is_ident_char(chars[i]) {
        buf.write_char(chars[i])
        i += 1
      }
      tokens.push({ kind: Tag(buf.to_string()), line, })
      continue
    }
    // Identifier
    if is_ident_start(c) {
      let buf = StringBuilder()
      while i < n && is_ident_char(chars[i]) {
        // Stop before `->` if `-` is followed by `>`
        if chars[i] == '-' && i + 1 < n && chars[i + 1] == '>' {
          break
        }
        buf.write_char(chars[i])
        i += 1
      }
      tokens.push({ kind: Ident(buf.to_string()), line, })
      continue
    }
    // Skip unknown punctuation
    i += 1
  }
  tokens.push({ kind: Eof, line, })
  tokens
}
