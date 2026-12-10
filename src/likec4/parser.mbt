///|
priv struct Parser {
  tokens : Array[Token]
  mut pos : Int32
  kind_map : Map[String, @ir.ElementKind]
  kind_styles : Map[String, @ir.ElementStyle]
  elements : Array[@ir.Element]
  relationships : Array[@ir.Relationship]
  views : Array[@ir.ViewSpec]
  tag_styles : Map[String, @ir.ElementStyle]
  short_to_fqn : Map[String, String]
}

///|
fn Parser::new(tokens : Array[Token]) -> Parser {
  let kind_map : Map[String, @ir.ElementKind] = Map([])
  kind_map["actor"] = Person
  kind_map["person"] = Person
  kind_map["user"] = Person
  kind_map["system"] = System
  kind_map["softwareSystem"] = System
  kind_map["container"] = Container
  kind_map["service"] = Container
  kind_map["app"] = Container
  kind_map["webapp"] = Container
  kind_map["database"] = Container
  kind_map["db"] = Container
  kind_map["queue"] = Container
  kind_map["component"] = Component
  kind_map["module"] = Component
  kind_map["group"] = Group
  kind_map["external"] = External
  {
    tokens,
    pos: 0,
    kind_map,
    kind_styles: Map([]),
    elements: [],
    relationships: [],
    views: [],
    tag_styles: Map([]),
    short_to_fqn: Map([]),
  }
}

///|
fn Parser::peek(self : Parser) -> Token {
  if self.pos < self.tokens.length() {
    self.tokens[self.pos]
  } else {
    { kind: Eof, line: 0, }
  }
}

///|
fn Parser::peek_at(self : Parser, offset : Int32) -> Token {
  let idx = self.pos + offset
  if idx < self.tokens.length() {
    self.tokens[idx]
  } else {
    { kind: Eof, line: 0, }
  }
}

///|
fn Parser::next(self : Parser) -> Token {
  let tok = self.peek()
  if self.pos < self.tokens.length() {
    self.pos += 1
  }
  tok
}

///|
fn Parser::skip_block(self : Parser) -> Unit {
  if self.peek().kind != LBrace {
    return
  }
  ignore(self.next())
  let mut depth = 1
  while depth > 0 {
    match self.next().kind {
      LBrace => depth += 1
      RBrace => depth -= 1
      Eof => break
      _ => ()
    }
  }
}

///|
fn Parser::resolve_kind(self : Parser, name : String) -> @ir.ElementKind {
  match self.kind_map.get(name) {
    Some(k) => k
    None => Container
  }
}

///|
fn likec4_color_to_hex(color : String) -> String {
  match color {
    "primary" | "blue" => "#1168bd"
    "secondary" | "sky" => "#438dd5"
    "muted" | "slate" | "gray" => "#999999"
    "green" => "#2f9e44"
    "red" => "#e03131"
    "amber" | "orange" => "#f08c00"
    "indigo" => "#3b5bdb"
    "purple" => "#7048e8"
    other => other
  }
}

///|
fn Parser::parse_style_block(self : Parser) -> @ir.ElementStyle {
  let mut bg : String? = None
  let mut stroke : String? = None
  let mut shape : String? = None
  if self.peek().kind != LBrace {
    return @ir.ElementStyle::empty()
  }
  ignore(self.next())
  while self.peek().kind != RBrace && self.peek().kind != Eof {
    match self.next().kind {
      Ident("color") =>
        match self.next().kind {
          Ident(c) | Str(c) => bg = Some(likec4_color_to_hex(c))
          _ => ()
        }
      Ident("stroke") | Ident("border") =>
        match self.next().kind {
          Ident(c) | Str(c) => stroke = Some(likec4_color_to_hex(c))
          _ => ()
        }
      Ident("shape") =>
        match self.next().kind {
          Ident(s) | Str(s) => shape = Some(s)
          _ => ()
        }
      LBrace => {
        self.pos -= 1
        self.skip_block()
      }
      _ => ()
    }
  }
  if self.peek().kind == RBrace {
    ignore(self.next())
  }
  { background: bg, stroke, text_color: None, shape, }
}

///|
fn Parser::parse_specification(self : Parser) -> Unit {
  if self.peek().kind != LBrace {
    return
  }
  ignore(self.next())
  while self.peek().kind != RBrace && self.peek().kind != Eof {
    match self.next().kind {
      Ident("element") =>
        match self.next().kind {
          Ident(kind_name) => {
            let mut mapped_kind = self.resolve_kind(kind_name)
            let mut style = @ir.ElementStyle::empty()
            if self.peek().kind == LBrace {
              ignore(self.next())
              while self.peek().kind != RBrace && self.peek().kind != Eof {
                match self.next().kind {
                  Ident("style") => {
                    style = self.parse_style_block()
                    match style.shape {
                      Some("person") => mapped_kind = Person
                      _ => ()
                    }
                  }
                  LBrace => {
                    self.pos -= 1
                    self.skip_block()
                  }
                  _ => ()
                }
              }
              if self.peek().kind == RBrace {
                ignore(self.next())
              }
            }
            self.kind_map[kind_name] = mapped_kind
            self.kind_styles[kind_name] = style
          }
          _ => ()
        }
      Ident("tag") =>
        match self.next().kind {
          Ident(_) | Tag(_) =>
            if self.peek().kind == LBrace {
              self.skip_block()
            }
          _ => ()
        }
      Ident("relationship") => {
        ignore(self.next())
        if self.peek().kind == LBrace {
          self.skip_block()
        }
      }
      LBrace => {
        self.pos -= 1
        self.skip_block()
      }
      _ => ()
    }
  }
  if self.peek().kind == RBrace {
    ignore(self.next())
  }
}

///|
fn Parser::resolve_ref(
  self : Parser,
  raw : String,
  parent_id : String?,
) -> String {
  if raw == "this" {
    match parent_id {
      Some(pid) => pid
      None => raw
    }
  } else {
    match parent_id {
      Some(pid) => {
        let candidate = "\{pid}.\{raw}"
        if self.short_to_fqn.contains(candidate) {
          candidate
        } else {
          match self.short_to_fqn.get(raw) {
            Some(fqn) => fqn
            None => raw
          }
        }
      }
      None =>
        match self.short_to_fqn.get(raw) {
          Some(fqn) => fqn
          None => raw
        }
    }
  }
}

///|
fn Parser::parse_model_body(self : Parser, parent_id : String?) -> Unit {
  while self.peek().kind != RBrace && self.peek().kind != Eof {
    match self.peek().kind {
      Semi | Comma => {
        ignore(self.next())
        continue
      }
      Ident(first) =>
        match self.peek_at(1).kind {
          // Element declaration: id = kind 'Name' ... { ... }
          Eq => {
            ignore(self.next()) // id
            ignore(self.next()) // =
            let kind_name = match self.next().kind {
              Ident(k) => k
              _ => "container"
            }
            self.parse_element_decl(first, kind_name, parent_id)
          }
          // Relationship: src -> dst 'label' 'tech'
          Arrow => {
            ignore(self.next()) // src
            ignore(self.next()) // ->
            let dst = match self.next().kind {
              Ident(d) => d
              _ => ""
            }
            let mut label = ""
            let mut tech = ""
            let tags : Array[String] = []
            match self.peek().kind {
              Str(s) => {
                label = s
                ignore(self.next())
              }
              _ => ()
            }
            match self.peek().kind {
              Str(s) => {
                tech = s
                ignore(self.next())
              }
              _ => ()
            }
            while true {
              match self.peek().kind {
                Tag(t) => {
                  tags.push(t)
                  ignore(self.next())
                }
                _ => break
              }
            }
            if self.peek().kind == LBrace {
              // Optional relationship body
              ignore(self.next())
              while self.peek().kind != RBrace && self.peek().kind != Eof {
                match self.next().kind {
                  Ident("title") =>
                    match self.next().kind {
                      Str(s) => label = s
                      _ => ()
                    }
                  Ident("technology") =>
                    match self.next().kind {
                      Str(s) => tech = s
                      _ => ()
                    }
                  Tag(t) => tags.push(t)
                  LBrace => {
                    self.pos -= 1
                    self.skip_block()
                  }
                  _ => ()
                }
              }
              if self.peek().kind == RBrace {
                ignore(self.next())
              }
            }
            if !dst.is_empty() {
              let src_id = self.resolve_ref(first, parent_id)
              let dst_id = self.resolve_ref(dst, parent_id)
              self.relationships.push(
                @ir.Relationship::new(
                  src_id,
                  dst_id,
                  label~,
                  technology=tech,
                  tags~,
                ),
              )
            }
          }
          _ => {
            // Skip unknown statement or block
            ignore(self.next())
            if self.peek().kind == LBrace {
              self.skip_block()
            }
          }
        }
      _ => ignore(self.next())
    }
  }
}

///|
fn Parser::parse_element_decl(
  self : Parser,
  short_id : String,
  kind_name : String,
  parent_id : String?,
) -> Unit {
  let fqn = match parent_id {
    Some(pid) => "\{pid}.\{short_id}"
    None => short_id
  }
  self.short_to_fqn[short_id] = fqn
  self.short_to_fqn[fqn] = fqn
  let mut name = short_id
  let mut desc = ""
  let mut tech = ""
  let tags : Array[String] = []
  let mut style = match self.kind_styles.get(kind_name) {
    Some(s) => s
    None => @ir.ElementStyle::empty()
  }
  // Positional string arguments: 'Title' ['Description'] ['Technology']
  match self.peek().kind {
    Str(s) => {
      name = s
      ignore(self.next())
    }
    _ => ()
  }
  match self.peek().kind {
    Str(s) => {
      desc = s
      ignore(self.next())
    }
    _ => ()
  }
  match self.peek().kind {
    Str(s) => {
      tech = s
      ignore(self.next())
    }
    _ => ()
  }
  while true {
    match self.peek().kind {
      Tag(t) => {
        tags.push(t)
        ignore(self.next())
      }
      _ => break
    }
  }
  let idx = self.elements.length()
  let kind = self.resolve_kind(kind_name)
  self.elements.push(
    @ir.Element::new(
      fqn,
      name,
      kind,
      technology=tech,
      description=desc,
      parent_id~,
      tags~,
      style~,
    ),
  )
  if self.peek().kind == LBrace {
    ignore(self.next())
    while self.peek().kind != RBrace && self.peek().kind != Eof {
      match self.peek().kind {
        Ident("title") => {
          ignore(self.next())
          match self.next().kind {
            Str(s) => name = s
            _ => ()
          }
        }
        Ident("description") => {
          ignore(self.next())
          match self.next().kind {
            Str(s) => desc = s
            _ => ()
          }
        }
        Ident("technology") => {
          ignore(self.next())
          match self.next().kind {
            Str(s) => tech = s
            _ => ()
          }
        }
        Ident("style") => {
          ignore(self.next())
          style = self.parse_style_block()
        }
        Tag(t) => {
          tags.push(t)
          ignore(self.next())
        }
        Ident(_) =>
          // Could be nested element or relationship
          match self.peek_at(1).kind {
            Eq | Arrow => self.parse_model_body(Some(fqn))
            _ => {
              ignore(self.next())
              if self.peek().kind == LBrace {
                self.skip_block()
              }
            }
          }
        _ => ignore(self.next())
      }
    }
    if self.peek().kind == RBrace {
      ignore(self.next())
    }
    // Update element with properties parsed inside block
    self.elements[idx] = @ir.Element::new(
      fqn,
      name,
      kind,
      technology=tech,
      description=desc,
      parent_id~,
      tags~,
      style~,
    )
  }
}

///|
fn Parser::parse_views(self : Parser) -> Unit {
  if self.peek().kind != LBrace {
    return
  }
  ignore(self.next())
  while self.peek().kind != RBrace && self.peek().kind != Eof {
    match self.next().kind {
      Ident("view") => {
        let mut view_id = "view_\{self.views.length() + 1}"
        let mut scope_id : String? = None
        match self.peek().kind {
          Ident(id) if id != "of" => {
            view_id = id
            ignore(self.next())
          }
          _ => ()
        }
        if self.peek().kind == Ident("of") {
          ignore(self.next())
          match self.next().kind {
            Ident(sc) => scope_id = Some(self.resolve_ref(sc, None))
            _ => ()
          }
        }
        let mut title = ""
        let mut include_all = false
        let includes : Array[String] = []
        let excludes : Array[String] = []
        let mut direction : @ir.LayoutDirection = TB
        if self.peek().kind == LBrace {
          ignore(self.next())
          while self.peek().kind != RBrace && self.peek().kind != Eof {
            match self.next().kind {
              Ident("title") =>
                match self.next().kind {
                  Str(s) => title = s
                  _ => ()
                }
              Ident("include") =>
                match self.next().kind {
                  Star => include_all = true
                  Ident(target) =>
                    if target == "*" {
                      include_all = true
                    } else {
                      includes.push(self.resolve_ref(target, None))
                    }
                  _ => ()
                }
              Ident("exclude") =>
                match self.next().kind {
                  Ident(target) => excludes.push(self.resolve_ref(target, None))
                  _ => ()
                }
              Ident("autoLayout") =>
                match self.next().kind {
                  Ident("LeftRight") | Ident("lr") | Ident("LR") =>
                    direction = LR
                  _ => direction = TB
                }
              LBrace => {
                self.pos -= 1
                self.skip_block()
              }
              _ => ()
            }
          }
          if self.peek().kind == RBrace {
            ignore(self.next())
          }
        }
        if !include_all && includes.is_empty() {
          include_all = true
        }
        self.views.push(
          @ir.ViewSpec::new(
            view_id,
            title~,
            scope_id~,
            include_all~,
            includes~,
            excludes~,
            direction~,
          ),
        )
      }
      LBrace => {
        self.pos -= 1
        self.skip_block()
      }
      _ => ()
    }
  }
  if self.peek().kind == RBrace {
    ignore(self.next())
  }
}

///|
pub fn parse(source : String) -> Result[@ir.C4Model, String] {
  let tokens = tokenize(source)
  let parser = Parser::new(tokens)
  while parser.peek().kind != Eof {
    match parser.next().kind {
      Ident("specification") => parser.parse_specification()
      Ident("model") =>
        if parser.peek().kind == LBrace {
          ignore(parser.next())
          parser.parse_model_body(None)
          if parser.peek().kind == RBrace {
            ignore(parser.next())
          }
        }
      Ident("views") => parser.parse_views()
      LBrace => {
        parser.pos -= 1
        parser.skip_block()
      }
      _ => ()
    }
  }
  if parser.elements.is_empty() {
    Err("LikeC4 parse error: no elements found in model")
  } else {
    Ok(
      @ir.C4Model::new(
        elements=parser.elements,
        relationships=parser.relationships,
        views=parser.views,
        tag_styles=parser.tag_styles,
      ),
    )
  }
}
