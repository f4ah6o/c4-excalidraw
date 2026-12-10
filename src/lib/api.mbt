///|
#derive(Eq, Debug)
pub(all) enum InputFormat {
  Auto
  LikeC4
  Structurizr
}

///|
#derive(Debug)
pub(all) struct ViewOutput {
  view_id : String
  excalidraw_json : String
}

///|
fn render_model(
  model : @ir.C4Model,
  view_filter : String?,
) -> Result[Array[ViewOutput], String] {
  let views = model.resolve_views(view_filter~)
  if views.is_empty() {
    match view_filter {
      Some(vf) => return Err("View not found: \{vf}")
      None => return Err("No views to render")
    }
  }
  let outputs : Array[ViewOutput] = []
  for v in views {
    let laid_out = @layout.compute_layout(v)
    let json_str = @excalidraw.emit_excalidraw(laid_out)
    outputs.push({ view_id: v.id, excalidraw_json: json_str, })
  }
  Ok(outputs)
}

///|
pub fn convert_likec4(
  source : String,
  view_filter~ : String? = None,
) -> Result[Array[ViewOutput], String] {
  match @likec4.parse(source) {
    Ok(model) => render_model(model, view_filter)
    Err(e) => Err(e)
  }
}

///|
pub fn convert_structurizr(
  source : String,
  view_filter~ : String? = None,
) -> Result[Array[ViewOutput], String] {
  match @structurizr.parse(source) {
    Ok(model) => render_model(model, view_filter)
    Err(e) => Err(e)
  }
}

///|
pub fn detect_format(source : String, filename~ : String = "") -> InputFormat {
  if filename.has_suffix(".c4") || filename.has_suffix(".likec4") {
    return LikeC4
  }
  if filename.has_suffix(".dsl") {
    return Structurizr
  }
  if source.contains("workspace") || source.contains("softwareSystem") {
    Structurizr
  } else {
    LikeC4
  }
}

///|
pub fn convert(
  source : String,
  format~ : InputFormat = Auto,
  filename~ : String = "",
  view_filter~ : String? = None,
) -> Result[Array[ViewOutput], String] {
  let effective = match format {
    Auto => detect_format(source, filename~)
    other => other
  }
  match effective {
    LikeC4 => convert_likec4(source, view_filter~)
    Structurizr => convert_structurizr(source, view_filter~)
    Auto => convert_likec4(source, view_filter~)
  }
}
