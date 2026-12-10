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
fn is_descendant(
  by_id : Map[String, Element],
  el_id : String,
  ancestor_id : String,
) -> Bool {
  let mut cur : String? = match by_id.get(el_id) {
    Some(e) => e.parent_id
    None => None
  }
  let mut steps = 0
  while steps < 32 {
    match cur {
      Some(pid) => {
        if pid == ancestor_id {
          return true
        }
        cur = match by_id.get(pid) {
          Some(pe) => pe.parent_id
          None => None
        }
      }
      None => return false
    }
    steps += 1
  }
  false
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
    match (view.view_kind, view.scope_id) {
      (SystemContext, Some(scope)) => {
        // System Context: show scope system (NOT its children) + connected Persons / Systems
        if by_id.contains(scope) && !excluded_ids.contains(scope) {
          included_ids[scope] = true
        }
        for rel in self.relationships {
          if rel.source_id == scope && !excluded_ids.contains(rel.target_id) {
            included_ids[rel.target_id] = true
          }
          if rel.target_id == scope && !excluded_ids.contains(rel.source_id) {
            included_ids[rel.source_id] = true
          }
        }
      }
      (DeploymentView, Some(env_id)) =>
        // Deployment view: include all descendants of the deployment environment
        for el in self.elements {
          if is_descendant(by_id, el.id, env_id) &&
            !excluded_ids.contains(el.id) {
            included_ids[el.id] = true
          }
        }
      (_, Some(scope)) => {
        // Container / Component / Generic scoped view:
        // Include scope element, its direct children, and external elements connected to direct children
        let scoped_set : Map[String, Bool] = Map([])
        if by_id.contains(scope) {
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
      (_, None) =>
        for el in self.elements {
          if el.kind != DeploymentNode && !excluded_ids.contains(el.id) {
            included_ids[el.id] = true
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
fn default_tags_for_kind(kind : ElementKind) -> Array[String] {
  match kind {
    Person => ["Element", "Person"]
    System => ["Element", "Software System"]
    External => ["Element", "Software System", "External"]
    Container => ["Element", "Container"]
    Component => ["Element", "Component"]
    Group => ["Element", "Group"]
    DeploymentNode => ["Element", "Deployment Node"]
  }
}

///|
fn merge_element_style(
  el : Element,
  tag_styles : Map[String, ElementStyle],
) -> ElementStyle {
  let mut bg : String? = None
  let mut stroke : String? = None
  let mut text_color : String? = None
  let mut shape : String? = None
  // Apply built-in kind tags first, then explicit element tags (later tags override earlier ones)
  for tag in default_tags_for_kind(el.kind) {
    match tag_styles.get(tag) {
      Some(ts) => {
        if ts.background is Some(_) {
          bg = ts.background
        }
        if ts.stroke is Some(_) {
          stroke = ts.stroke
        }
        if ts.text_color is Some(_) {
          text_color = ts.text_color
        }
        if ts.shape is Some(_) {
          shape = ts.shape
        }
      }
      None => ()
    }
  }
  for tag in el.tags {
    match tag_styles.get(tag) {
      Some(ts) => {
        if ts.background is Some(_) {
          bg = ts.background
        }
        if ts.stroke is Some(_) {
          stroke = ts.stroke
        }
        if ts.text_color is Some(_) {
          text_color = ts.text_color
        }
        if ts.shape is Some(_) {
          shape = ts.shape
        }
      }
      None => ()
    }
  }
  // Explicit element inline style takes highest priority
  if el.style.background is Some(_) {
    bg = el.style.background
  }
  if el.style.stroke is Some(_) {
    stroke = el.style.stroke
  }
  if el.style.text_color is Some(_) {
    text_color = el.style.text_color
  }
  if el.style.shape is Some(_) {
    shape = el.style.shape
  }
  { background: bg, stroke, text_color, shape, }
}
