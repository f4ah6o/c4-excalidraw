///|
priv struct Parser {
  tokens : Array[Token]
  mut pos : Int32
  mut title : String
  mut anon_counter : Int32
  elements : Array[@ir.Element]
  relationships : Array[@ir.Relationship]
  views : Array[@ir.ViewSpec]
  tag_styles : Map[String, @ir.ElementStyle]
}

///|
fn Parser::new(tokens : Array[Token]) -> Parser {
  {
    tokens,
    pos: 0,
    title: "",
    anon_counter: 0,
    elements: [],
    relationships: [],
    views: [],
    tag_styles: Map([]),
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
fn Parser::skip_newlines(self : Parser) -> Unit {
  while self.peek().kind == Newline {
    ignore(self.next())
  }
}

///|
fn Parser::skip_to_eol(self : Parser) -> Unit {
  while self.peek().kind != Newline &&
        self.peek().kind != RBrace &&
        self.peek().kind != Eof {
    if self.peek().kind == LBrace {
      self.skip_block()
      break
    }
    ignore(self.next())
  }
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
fn Parser::collect_line_strings(self : Parser) -> Array[String] {
  let args : Array[String] = []
  while true {
    match self.peek().kind {
      Str(s) => {
        args.push(s)
        ignore(self.next())
      }
      _ => break
    }
  }
  args
}

///|
fn split_tags(raw : String) -> Array[String] {
  let tags : Array[String] = []
  for part in raw.split(",") {
    let trimmed = part.trim().to_owned()
    if !trimmed.is_empty() {
      tags.push(trimmed)
    }
  }
  tags
}

///|
fn Parser::fresh_id(self : Parser, prefix : String) -> String {
  self.anon_counter += 1
  "\{prefix}_\{self.anon_counter}"
}

///|
fn Parser::parse_model_body(self : Parser, parent_id : String?) -> Unit {
  while true {
    self.skip_newlines()
    match self.peek().kind {
      RBrace | Eof => break
      Ident(first) =>
        match self.peek_at(1).kind {
          // id = kind "Name" ...
          Eq => {
            ignore(self.next()) // id
            ignore(self.next()) // =
            match self.next().kind {
              Ident(kind_kw) =>
                self.parse_element_stmt(Some(first), kind_kw, parent_id)
              _ => self.skip_to_eol()
            }
          }
          // src -> dst "desc" "tech" "tags"
          Arrow => {
            ignore(self.next()) // src
            ignore(self.next()) // ->
            let dst = match self.next().kind {
              Ident(d) => d
              _ => ""
            }
            let args = self.collect_line_strings()
            let label = if args.length() > 0 { args[0] } else { "" }
            let tech = if args.length() > 1 { args[1] } else { "" }
            let tags = if args.length() > 2 { split_tags(args[2]) } else { [] }
            if self.peek().kind == LBrace {
              self.skip_block()
            }
            if !dst.is_empty() {
              self.relationships.push(
                @ir.Relationship::new(
                  first,
                  dst,
                  label~,
                  technology=tech,
                  tags~,
                ),
              )
            }
          }
          _ => {
            ignore(self.next())
            self.parse_element_stmt(None, first, parent_id)
          }
        }
      _ => ignore(self.next())
    }
  }
}

///|
fn Parser::parse_element_stmt(
  self : Parser,
  explicit_id : String?,
  kind_kw : String,
  parent_id : String?,
) -> Unit {
  match kind_kw {
    "containerInstance" | "softwareSystemInstance" => {
      let target_ref = match self.peek().kind {
        Ident(t) => {
          ignore(self.next())
          t
        }
        _ => ""
      }
      let mut name = target_ref
      let mut tech = ""
      let mut desc = ""
      let mut kind : @ir.ElementKind = if kind_kw == "containerInstance" {
        Container
      } else {
        External
      }
      let tags : Array[String] = []
      // Copy metadata from referenced element if already parsed
      for el in self.elements {
        if el.id == target_ref {
          name = el.name
          tech = el.technology
          desc = el.description
          kind = el.kind
          for t in el.tags {
            tags.push(t)
          }
          break
        }
      }
      let id = match explicit_id {
        Some(eid) => eid
        None => self.fresh_id("\{target_ref}_inst")
      }
      self.elements.push(
        @ir.Element::new(
          id,
          name,
          kind,
          technology=tech,
          description=desc,
          parent_id~,
          tags~,
        ),
      )
      if self.peek().kind == LBrace {
        self.skip_block()
      }
    }
    "person"
    | "softwareSystem"
    | "container"
    | "component"
    | "group"
    | "deploymentEnvironment"
    | "deploymentNode" => {
      let args = self.collect_line_strings()
      let id = match explicit_id {
        Some(eid) => eid
        None => self.fresh_id(kind_kw)
      }
      let name = if args.length() > 0 { args[0] } else { id }
      let mut desc = ""
      let mut tech = ""
      let tags : Array[String] = []
      if kind_kw == "container" ||
        kind_kw == "component" ||
        kind_kw == "deploymentNode" {
        if args.length() > 1 {
          desc = args[1]
        }
        if args.length() > 2 {
          tech = args[2]
        }
        if args.length() > 3 {
          for t in split_tags(args[3]) {
            tags.push(t)
          }
        }
      } else {
        if args.length() > 1 {
          desc = args[1]
        }
        if args.length() > 2 {
          for t in split_tags(args[2]) {
            tags.push(t)
          }
        }
      }
      let kind : @ir.ElementKind = match kind_kw {
        "person" => Person
        "softwareSystem" =>
          if tags.contains("External") || tags.contains("Existing System") {
            External
          } else {
            System
          }
        "container" => Container
        "component" => Component
        "group" => Group
        "deploymentEnvironment" | "deploymentNode" => DeploymentNode
        _ => Container
      }
      let idx = self.elements.length()
      self.elements.push(
        @ir.Element::new(
          id,
          name,
          kind,
          technology=tech,
          description=desc,
          parent_id~,
          tags~,
        ),
      )
      if self.peek().kind == LBrace {
        ignore(self.next())
        // Parse nested elements or properties like `tags "..."`
        while true {
          self.skip_newlines()
          match self.peek().kind {
            RBrace | Eof => break
            Ident("tags") => {
              ignore(self.next())
              for s in self.collect_line_strings() {
                for t in split_tags(s) {
                  tags.push(t)
                }
              }
            }
            Ident("description") => {
              ignore(self.next())
              let d_args = self.collect_line_strings()
              if d_args.length() > 0 {
                desc = d_args[0]
              }
            }
            Ident("technology") => {
              ignore(self.next())
              let t_args = self.collect_line_strings()
              if t_args.length() > 0 {
                tech = t_args[0]
              }
            }
            _ => self.parse_model_body(Some(id))
          }
        }
        if self.peek().kind == RBrace {
          ignore(self.next())
        }
        let final_kind : @ir.ElementKind = if kind_kw == "softwareSystem" &&
          (tags.contains("External") || tags.contains("Existing System")) {
          External
        } else {
          kind
        }
        self.elements[idx] = @ir.Element::new(
          id,
          name,
          final_kind,
          technology=tech,
          description=desc,
          parent_id~,
          tags~,
        )
      }
    }
    _ => self.skip_to_eol()
  }
}

///|
fn Parser::parse_styles_block(self : Parser) -> Unit {
  if self.peek().kind != LBrace {
    return
  }
  ignore(self.next())
  while true {
    self.skip_newlines()
    match self.peek().kind {
      RBrace | Eof => break
      Ident("element") => {
        ignore(self.next())
        let tag_name = match self.next().kind {
          Str(s) | Ident(s) => s
          _ => ""
        }
        let mut bg : String? = None
        let mut stroke : String? = None
        let mut text_color : String? = None
        let mut shape : String? = None
        if self.peek().kind == LBrace {
          ignore(self.next())
          while true {
            self.skip_newlines()
            match self.peek().kind {
              RBrace | Eof => break
              Ident("background") => {
                ignore(self.next())
                match self.next().kind {
                  Str(c) | Ident(c) => bg = Some(c)
                  _ => ()
                }
              }
              Ident("stroke") => {
                ignore(self.next())
                match self.next().kind {
                  Str(c) | Ident(c) => stroke = Some(c)
                  _ => ()
                }
              }
              Ident("color") | Ident("colour") => {
                ignore(self.next())
                match self.next().kind {
                  Str(c) | Ident(c) => text_color = Some(c)
                  _ => ()
                }
              }
              Ident("shape") => {
                ignore(self.next())
                match self.next().kind {
                  Str(s) | Ident(s) => shape = Some(s)
                  _ => ()
                }
              }
              _ => self.skip_to_eol()
            }
          }
          if self.peek().kind == RBrace {
            ignore(self.next())
          }
        }
        if !tag_name.is_empty() {
          self.tag_styles[tag_name] = {
            background: bg,
            stroke,
            text_color,
            shape,
          }
        }
      }
      _ => self.skip_to_eol()
    }
  }
  if self.peek().kind == RBrace {
    ignore(self.next())
  }
}

///|
fn Parser::parse_views_block(self : Parser) -> Unit {
  if self.peek().kind != LBrace {
    return
  }
  ignore(self.next())
  while true {
    self.skip_newlines()
    match self.peek().kind {
      RBrace | Eof => break
      Ident("styles") => {
        ignore(self.next())
        self.parse_styles_block()
      }
      Ident(view_kw) => {
        ignore(self.next())
        if view_kw == "systemLandscape" ||
          view_kw == "systemContext" ||
          view_kw == "container" ||
          view_kw == "component" ||
          view_kw == "deployment" {
          let view_kind : @ir.ViewKind = match view_kw {
            "systemLandscape" => SystemLandscape
            "systemContext" => SystemContext
            "container" => ContainerView
            "component" => ComponentView
            "deployment" => DeploymentView
            _ => Generic
          }
          let mut scope_id : String? = None
          if view_kw == "deployment" {
            // deployment <* | system> <env> [key] [description]
            match self.peek().kind {
              Star | Ident(_) => ignore(self.next())
              _ => ()
            }
            match self.peek().kind {
              Ident(env_id) | Str(env_id) => {
                scope_id = Some(env_id)
                ignore(self.next())
              }
              _ => ()
            }
          } else if view_kw != "systemLandscape" {
            match self.peek().kind {
              Ident(sc) => {
                scope_id = Some(sc)
                ignore(self.next())
              }
              _ => ()
            }
          }
          // View key can be an unquoted identifier or a quoted string
          let mut view_id = "\{view_kw}_\{self.views.length() + 1}"
          match self.peek().kind {
            Ident(k) => {
              view_id = k
              ignore(self.next())
            }
            Str(k) => {
              view_id = k
              ignore(self.next())
            }
            _ => ()
          }
          let args = self.collect_line_strings()
          let mut title = if args.length() > 0 { args[0] } else { view_id }
          let mut include_all = false
          let includes : Array[String] = []
          let excludes : Array[String] = []
          let mut direction : @ir.LayoutDirection = TB
          if self.peek().kind == LBrace {
            ignore(self.next())
            while true {
              self.skip_newlines()
              match self.peek().kind {
                RBrace | Eof => break
                Ident("include") => {
                  ignore(self.next())
                  while self.peek().kind != Newline &&
                        self.peek().kind != RBrace &&
                        self.peek().kind != Eof {
                    match self.next().kind {
                      Star => include_all = true
                      Ident(t) => includes.push(t)
                      _ => ()
                    }
                  }
                }
                Ident("exclude") => {
                  ignore(self.next())
                  while self.peek().kind != Newline &&
                        self.peek().kind != RBrace &&
                        self.peek().kind != Eof {
                    match self.next().kind {
                      Ident(t) => excludes.push(t)
                      _ => ()
                    }
                  }
                }
                Ident("title") => {
                  ignore(self.next())
                  let t_args = self.collect_line_strings()
                  if t_args.length() > 0 {
                    title = t_args[0]
                  }
                }
                Ident("autoLayout") => {
                  ignore(self.next())
                  while self.peek().kind != Newline &&
                        self.peek().kind != RBrace &&
                        self.peek().kind != Eof {
                    match self.next().kind {
                      Ident("lr") | Ident("LR") => direction = LR
                      Ident("tb") | Ident("TB") => direction = TB
                      _ => ()
                    }
                  }
                }
                _ => self.skip_to_eol()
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
              view_kind~,
              scope_id~,
              include_all~,
              includes~,
              excludes~,
              direction~,
            ),
          )
        } else {
          self.skip_to_eol()
        }
      }
      _ => ignore(self.next())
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
  while true {
    parser.skip_newlines()
    match parser.peek().kind {
      Eof => break
      Ident("workspace") => {
        ignore(parser.next())
        let args = parser.collect_line_strings()
        if args.length() > 0 {
          parser.title = args[0]
        }
        if parser.peek().kind == LBrace {
          ignore(parser.next())
          while true {
            parser.skip_newlines()
            match parser.peek().kind {
              RBrace | Eof => break
              Ident("model") => {
                ignore(parser.next())
                if parser.peek().kind == LBrace {
                  ignore(parser.next())
                  parser.parse_model_body(None)
                  if parser.peek().kind == RBrace {
                    ignore(parser.next())
                  }
                }
              }
              Ident("views") => {
                ignore(parser.next())
                parser.parse_views_block()
              }
              _ => parser.skip_to_eol()
            }
          }
          if parser.peek().kind == RBrace {
            ignore(parser.next())
          }
        }
      }
      Ident("model") => {
        ignore(parser.next())
        if parser.peek().kind == LBrace {
          ignore(parser.next())
          parser.parse_model_body(None)
          if parser.peek().kind == RBrace {
            ignore(parser.next())
          }
        }
      }
      Ident("views") => {
        ignore(parser.next())
        parser.parse_views_block()
      }
      _ => ignore(parser.next())
    }
  }
  if parser.elements.is_empty() {
    Err("Structurizr parse error: no elements found in model")
  } else {
    Ok(
      @ir.C4Model::new(
        title=parser.title,
        elements=parser.elements,
        relationships=parser.relationships,
        views=parser.views,
        tag_styles=parser.tag_styles,
      ),
    )
  }
}
