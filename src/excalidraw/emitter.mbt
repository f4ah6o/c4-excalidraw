///|
priv struct Palette {
  background : String
  stroke : String
  text_color : String
}

///|
fn palette_for(el : @ir.Element, is_group : Bool) -> Palette {
  let default_p : Palette = if is_group {
    { background: "transparent", stroke: "#666666", text_color: "#333333", }
  } else {
    match el.kind {
      Person =>
        { background: "#08427b", stroke: "#052e56", text_color: "#ffffff", }
      System =>
        { background: "#1168bd", stroke: "#0b4884", text_color: "#ffffff", }
      Container =>
        { background: "#438dd5", stroke: "#2e6295", text_color: "#ffffff", }
      Component =>
        { background: "#85bbf0", stroke: "#5d82a8", text_color: "#000000", }
      External =>
        { background: "#999999", stroke: "#6b6b6b", text_color: "#ffffff", }
      Group =>
        { background: "transparent", stroke: "#666666", text_color: "#333333", }
      DeploymentNode =>
        { background: "#ffffff", stroke: "#677f90", text_color: "#344f63", }
    }
  }
  {
    background: match el.style.background {
      Some(c) => c
      None => default_p.background
    },
    stroke: match el.style.stroke {
      Some(c) => c
      None => default_p.stroke
    },
    text_color: match el.style.text_color {
      Some(c) => c
      None => default_p.text_color
    },
  }
}

///|
fn format_node_text(el : @ir.Element) -> String {
  let buf = StringBuilder()
  buf.write_string(el.name)
  buf.write_string("\n[")
  buf.write_string(el.kind.label())
  if !el.technology.is_empty() {
    buf.write_string(": ")
    buf.write_string(el.technology)
  }
  buf.write_string("]")
  if !el.description.is_empty() {
    buf.write_string("\n\n")
    buf.write_string(el.description)
  }
  buf.to_string()
}

///|
fn format_edge_label(rel : @ir.Relationship) -> String {
  if rel.label.is_empty() && rel.technology.is_empty() {
    ""
  } else if rel.technology.is_empty() {
    rel.label
  } else if rel.label.is_empty() {
    "[\{rel.technology}]"
  } else {
    "\{rel.label}\n[\{rel.technology}]"
  }
}

///|
fn base_element_fields(
  id : String,
  el_type : String,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  stroke_color : String,
  background_color : String,
  stroke_style : String,
  seed : Int32,
) -> Map[String, Json] {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(id)
  m["type"] = Json::string(el_type)
  m["x"] = Json::number(x)
  m["y"] = Json::number(y)
  m["width"] = Json::number(width)
  m["height"] = Json::number(height)
  m["angle"] = Json::number(0.0)
  m["strokeColor"] = Json::string(stroke_color)
  m["backgroundColor"] = Json::string(background_color)
  m["fillStyle"] = Json::string("solid")
  m["strokeWidth"] = Json::number(2.0)
  m["strokeStyle"] = Json::string(stroke_style)
  m["roughness"] = Json::number(1.0)
  m["opacity"] = Json::number(100.0)
  m["groupIds"] = Json::array([])
  m["frameId"] = Json::null()
  m["roundness"] = Json::object(Map([("type", Json::number(3.0))]))
  m["seed"] = Json::number(seed.to_double())
  m["version"] = Json::number(1.0)
  m["versionNonce"] = Json::number((seed * 31 + 7).to_double())
  m["isDeleted"] = Json::boolean(false)
  m["boundElements"] = Json::array([])
  m["updated"] = Json::number(1700000000000.0)
  m["link"] = Json::null()
  m["locked"] = Json::boolean(false)
  m
}

///|
fn make_text_element(
  id : String,
  text : String,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  font_size : Double,
  color : String,
  text_align : String,
  vertical_align : String,
  container_id : String?,
  seed : Int32,
) -> Json {
  let m = base_element_fields(
    id, "text", x, y, width, height, color, "transparent", "solid", seed,
  )
  m["text"] = Json::string(text)
  m["fontSize"] = Json::number(font_size)
  m["fontFamily"] = Json::number(1.0)
  m["textAlign"] = Json::string(text_align)
  m["verticalAlign"] = Json::string(vertical_align)
  m["containerId"] = match container_id {
    Some(cid) => Json::string(cid)
    None => Json::null()
  }
  m["originalText"] = Json::string(text)
  m["autoResize"] = Json::boolean(true)
  m["lineHeight"] = Json::number(1.25)
  Json::object(m)
}

///|
pub fn emit_excalidraw(layout : @layout.LayoutResult) -> String {
  let json_elements : Array[Json] = []
  let mut seed = 1001
  // Assign deterministic Excalidraw IDs for each node
  let node_shape_ids : Map[String, String] = Map([])
  let node_bound_refs : Map[String, Array[Json]] = Map([])
  for i, node in layout.nodes {
    let shape_id = "node_\{i + 1}"
    node_shape_ids[node.element.id] = shape_id
    node_bound_refs[node.element.id] = []
  }
  // Pre-register arrow bindings on source/target shapes
  let arrow_ids : Array[String] = []
  for i, edge in layout.edges {
    let arrow_id = "arrow_\{i + 1}"
    arrow_ids.push(arrow_id)
    let arrow_ref = Json::object(
      Map([("id", Json::string(arrow_id)), ("type", Json::string("arrow"))]),
    )
    match node_bound_refs.get(edge.relationship.source_id) {
      Some(arr) => arr.push(arrow_ref)
      None => ()
    }
    match node_bound_refs.get(edge.relationship.target_id) {
      Some(arr) => arr.push(arrow_ref)
      None => ()
    }
  }
  // Optional diagram title at top-left
  if !layout.title.is_empty() {
    seed += 1
    json_elements.push(
      make_text_element(
        "diagram_title",
        layout.title,
        40.0,
        20.0,
        layout.title.length().to_double() * 14.0 + 20.0,
        32.0,
        24.0,
        "#1e1e1e",
        "left",
        "top",
        None,
        seed,
      ),
    )
  }
  // Emit shapes and their labels
  for i, node in layout.nodes {
    let shape_id = "node_\{i + 1}"
    let text_id = "text_\{i + 1}"
    let pal = palette_for(node.element, node.is_group)
    let stroke_style = if node.is_group { "dashed" } else { "solid" }
    seed += 1
    let shape = base_element_fields(
      shape_id,
      "rectangle",
      node.x,
      node.y,
      node.width,
      node.height,
      pal.stroke,
      pal.background,
      stroke_style,
      seed,
    )
    let bound = match node_bound_refs.get(node.element.id) {
      Some(arr) => arr
      None => []
    }
    if !node.is_group {
      bound.push(
        Json::object(
          Map([("id", Json::string(text_id)), ("type", Json::string("text"))]),
        ),
      )
    }
    shape["boundElements"] = Json::array(bound)
    json_elements.push(Json::object(shape))
    seed += 1
    if node.is_group {
      // Group header label at top-left inside the dashed box
      let header_text = "\{node.element.name} [\{node.element.kind.label()}]"
      json_elements.push(
        make_text_element(
          text_id,
          header_text,
          node.x + 12.0,
          node.y + 10.0,
          node.width - 24.0,
          24.0,
          16.0,
          pal.text_color,
          "left",
          "top",
          None,
          seed,
        ),
      )
    } else {
      // Bound centered text inside the C4 box
      let body_text = format_node_text(node.element)
      json_elements.push(
        make_text_element(
          text_id,
          body_text,
          node.x + 10.0,
          node.y + 10.0,
          node.width - 20.0,
          node.height - 20.0,
          14.0,
          pal.text_color,
          "center",
          "middle",
          Some(shape_id),
          seed,
        ),
      )
    }
  }
  // Emit arrows and arrow labels
  for i, edge in layout.edges {
    let arrow_id = arrow_ids[i]
    let dx = edge.end_x - edge.start_x
    let dy = edge.end_y - edge.start_y
    let w = if dx < 0.0 { -dx } else { dx }
    let h = if dy < 0.0 { -dy } else { dy }
    let label = format_edge_label(edge.relationship)
    let label_id = "arrow_text_\{i + 1}"
    seed += 1
    let arrow = base_element_fields(
      arrow_id,
      "arrow",
      edge.start_x,
      edge.start_y,
      w,
      h,
      "#495057",
      "transparent",
      "solid",
      seed,
    )
    arrow["points"] = Json::array([
      Json::array([Json::number(0.0), Json::number(0.0)]),
      Json::array([Json::number(dx), Json::number(dy)]),
    ])
    arrow["lastCommittedPoint"] = Json::null()
    arrow["startArrowhead"] = Json::null()
    arrow["endArrowhead"] = Json::string("arrow")
    arrow["startBinding"] = match
      node_shape_ids.get(edge.relationship.source_id) {
      Some(sid) =>
        Json::object(
          Map([
            ("elementId", Json::string(sid)),
            ("focus", Json::number(0.0)),
            ("gap", Json::number(4.0)),
          ]),
        )
      None => Json::null()
    }
    arrow["endBinding"] = match
      node_shape_ids.get(edge.relationship.target_id) {
      Some(tid) =>
        Json::object(
          Map([
            ("elementId", Json::string(tid)),
            ("focus", Json::number(0.0)),
            ("gap", Json::number(4.0)),
          ]),
        )
      None => Json::null()
    }
    if !label.is_empty() {
      arrow["boundElements"] = Json::array([
        Json::object(
          Map([("id", Json::string(label_id)), ("type", Json::string("text"))]),
        ),
      ])
    }
    json_elements.push(Json::object(arrow))
    if !label.is_empty() {
      seed += 1
      let mid_x = (edge.start_x + edge.end_x) / 2.0 - 60.0
      let mid_y = (edge.start_y + edge.end_y) / 2.0 - 14.0
      json_elements.push(
        make_text_element(
          label_id,
          label,
          mid_x,
          mid_y,
          120.0,
          28.0,
          12.0,
          "#343a40",
          "center",
          "middle",
          Some(arrow_id),
          seed,
        ),
      )
    }
  }
  let root : Map[String, Json] = Map([])
  root["type"] = Json::string("excalidraw")
  root["version"] = Json::number(2.0)
  root["source"] = Json::string("https://github.com/f4ah6o/c4-excalidraw")
  root["elements"] = Json::array(json_elements)
  root["appState"] = Json::object(
    Map([
      ("gridSize", Json::null()),
      ("viewBackgroundColor", Json::string("#ffffff")),
    ]),
  )
  root["files"] = Json::object(Map([]))
  Json::object(root).stringify(indent=2)
}
