///|
pub fn C4Model::resolve_views(
  self : C4Model,
  view_filter~ : String? = None,
) -> Array[ResolvedView] {
  let effective_views : Array[ViewSpec] = if self.views.is_empty() {
    [
      ViewSpec::new(
        "index",
        title=if self.title.is_empty() { "C4 Diagram" } else { self.title },
        include_all=true,
      ),
    ]
  } else {
    self.views
  }
  let result : Array[ResolvedView] = []
  for view in effective_views {
    match view_filter {
      Some(filter) => if view.id != filter { continue }
      None => ()
    }
    result.push(self.resolve_single_view(view))
  }
  result
}

///|
fn C4Model::resolve_single_view(
  self : C4Model,
  view : ViewSpec,
) -> ResolvedView {
  let by_id : Map[String, Element] = Map([])
  for el in self.elements {
    by_id[el.id] = el
  }
  let included_ids : Map[String, Bool] = Map([])
  let excluded_ids : Map[String, Bool] = Map([])
  for ex in view.excludes {
    excluded_ids[ex] = true
  }
  if view.include_all {
    match view.scope_id {
      None =>
        for el in self.elements {
          if !excluded_ids.contains(el.id) {
            included_ids[el.id] = true
          }
        }
      Some(scope) => {
        // Include scope element itself, its direct children, and external elements connected to them
        let scoped_set : Map[String, Bool] = Map([])
        if by_id.contains(scope) {
          scoped_set[scope] = true
          included_ids[scope] = true
        }
        for el in self.elements {
          if el.parent_id == Some(scope) && !excluded_ids.contains(el.id) {
            scoped_set[el.id] = true
            included_ids[el.id] = true
          }
        }
        for rel in self.relationships {
          if scoped_set.contains(rel.source_id) &&
            !excluded_ids.contains(rel.target_id) {
            included_ids[rel.target_id] = true
          }
          if scoped_set.contains(rel.target_id) &&
            !excluded_ids.contains(rel.source_id) {
            included_ids[rel.source_id] = true
          }
        }
      }
    }
  } else {
    for inc in view.includes {
      if by_id.contains(inc) && !excluded_ids.contains(inc) {
        included_ids[inc] = true
      }
    }
  }
  // Ensure ancestors of included elements are also included if they are groups or in scope
  let resolved_elements : Array[Element] = []
  for el in self.elements {
    if included_ids.contains(el.id) {
      let merged_style = merge_element_style(el, self.tag_styles)
      let parent_id = match el.parent_id {
        Some(pid) => if included_ids.contains(pid) { Some(pid) } else { None }
        None => None
      }
      resolved_elements.push({ ..el, parent_id, style: merged_style, })
    }
  }
  let resolved_rels : Array[Relationship] = []
  for rel in self.relationships {
    if included_ids.contains(rel.source_id) &&
      included_ids.contains(rel.target_id) &&
      rel.source_id != rel.target_id {
      resolved_rels.push(rel)
    }
  }
  let title = if view.title.is_empty() {
    if self.title.is_empty() {
      view.id
    } else {
      self.title
    }
  } else {
    view.title
  }
  {
    id: view.id,
    title,
    direction: view.direction,
    elements: resolved_elements,
    relationships: resolved_rels,
  }
}

///|
fn merge_element_style(
  el : Element,
  tag_styles : Map[String, ElementStyle],
) -> ElementStyle {
  let mut bg = el.style.background
  let mut stroke = el.style.stroke
  let mut text_color = el.style.text_color
  let mut shape = el.style.shape
  for tag in el.tags {
    match tag_styles.get(tag) {
      Some(ts) => {
        if bg is None {
          bg = ts.background
        }
        if stroke is None {
          stroke = ts.stroke
        }
        if text_color is None {
          text_color = ts.text_color
        }
        if shape is None {
          shape = ts.shape
        }
      }
      None => ()
    }
  }
  { background: bg, stroke, text_color, shape, }
}
