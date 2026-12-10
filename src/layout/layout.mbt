///|
#derive(Debug)
pub(all) struct PositionedNode {
  element : @ir.Element
  x : Double
  y : Double
  width : Double
  height : Double
  is_group : Bool
}

///|
#derive(Debug)
pub(all) struct PositionedEdge {
  relationship : @ir.Relationship
  start_x : Double
  start_y : Double
  end_x : Double
  end_y : Double
}

///|
#derive(Debug)
pub(all) struct LayoutResult {
  view_id : String
  title : String
  nodes : Array[PositionedNode]
  edges : Array[PositionedEdge]
}

///|
fn display_width(s : String) -> Int32 {
  let mut w = 0
  for c in s {
    if c.to_int() > 127 {
      w += 2
    } else {
      w += 1
    }
  }
  w
}

///|
fn measure_leaf_size(el : @ir.Element) -> (Double, Double) {
  let name_w = display_width(el.name)
  let tech_w = if el.technology.is_empty() {
    display_width(el.kind.label()) + 2
  } else {
    display_width(el.kind.label()) + display_width(el.technology) + 4
  }
  let max_cols = if name_w > tech_w { name_w } else { tech_w }
  let base_w = max_cols.to_double() * 8.5 + 48.0
  let width = if base_w < 220.0 {
    220.0
  } else if base_w > 360.0 {
    360.0
  } else {
    base_w
  }
  let desc_lines = if el.description.is_empty() {
    0
  } else {
    let cols_per_line = ((width - 24.0) / 8.5).to_int()
    let cpl = if cols_per_line < 18 { 18 } else { cols_per_line }
    let dw = display_width(el.description)
    (dw + cpl - 1) / cpl
  }
  let base_h = 84.0 + desc_lines.to_double() * 20.0
  let height = if base_h < 108.0 { 108.0 } else { base_h }
  (width, height)
}

///|
fn rect_edge_point(
  cx : Double,
  cy : Double,
  w : Double,
  h : Double,
  tx : Double,
  ty : Double,
) -> (Double, Double) {
  let dx = tx - cx
  let dy = ty - cy
  if dx == 0.0 && dy == 0.0 {
    return (cx, cy)
  }
  let half_w = w / 2.0
  let half_h = h / 2.0
  let abs_dx = if dx < 0.0 { -dx } else { dx }
  let abs_dy = if dy < 0.0 { -dy } else { dy }
  let scale = if abs_dx * half_h > abs_dy * half_w {
    half_w / abs_dx
  } else {
    half_h / abs_dy
  }
  (cx + dx * scale, cy + dy * scale)
}

///|
pub fn compute_layout(view : @ir.ResolvedView) -> LayoutResult {
  // Determine which elements have children in this view
  let children_map : Map[String, Array[String]] = Map([])
  for el in view.elements {
    match el.parent_id {
      Some(pid) =>
        match children_map.get(pid) {
          Some(arr) => arr.push(el.id)
          None => children_map[pid] = [el.id]
        }
      None => ()
    }
  }
  let is_group_map : Map[String, Bool] = Map([])
  let leaf_elements : Array[@ir.Element] = []
  let group_elements : Array[@ir.Element] = []
  for el in view.elements {
    if children_map.contains(el.id) {
      is_group_map[el.id] = true
      group_elements.push(el)
    } else {
      is_group_map[el.id] = false
      leaf_elements.push(el)
    }
  }
  // Build adjacency for leaf elements
  let leaf_index : Map[String, Int32] = Map([])
  for i, el in leaf_elements {
    leaf_index[el.id] = i
  }
  let n_leaves = leaf_elements.length()
  let adj : Array[Array[Int32]] = Array::makei(n_leaves, fn(_) { [] })
  let rev_adj : Array[Array[Int32]] = Array::makei(n_leaves, fn(_) { [] })
  for rel in view.relationships {
    match (leaf_index.get(rel.source_id), leaf_index.get(rel.target_id)) {
      (Some(u), Some(v)) if u != v => {
        if !adj[u].contains(v) {
          adj[u].push(v)
        }
        if !rev_adj[v].contains(u) {
          rev_adj[v].push(u)
        }
      }
      _ => ()
    }
  }
  // Assign layers using longest-path with cycle detection (DFS)
  let layer : Array[Int32] = Array::make(n_leaves, 0)
  let state : Array[Int32] = Array::make(n_leaves, 0) // 0=unvisited, 1=visiting, 2=done
  fn dfs(u : Int32) -> Int32 {
    if state[u] == 2 {
      return layer[u]
    }
    if state[u] == 1 {
      return 0
    }
    state[u] = 1
    let mut best = 0
    for prev in rev_adj[u] {
      let d = dfs(prev) + 1
      if d > best {
        best = d
      }
    }
    state[u] = 2
    layer[u] = best
    best
  }

  let mut max_layer = 0
  for i in 0..<n_leaves {
    let l = dfs(i)
    if l > max_layer {
      max_layer = l
    }
  }
  // Bucket leaf indices by layer
  let layers : Array[Array[Int32]] = Array::makei(max_layer + 1, fn(_) { [] })
  for i in 0..<n_leaves {
    layers[layer[i]].push(i)
  }
  // Group siblings by parent_id within each layer for cleaner bounding boxes
  for l in 0..<=max_layer {
    let bucket = layers[l]
    bucket.sort_by(fn(a, b) {
      let pa = match leaf_elements[a].parent_id {
        Some(p) => p
        None => ""
      }
      let pb = match leaf_elements[b].parent_id {
        Some(p) => p
        None => ""
      }
      pa.compare(pb)
    })
  }
  // Barycenter crossing minimization (2 passes)
  let pos_in_layer : Array[Double] = Array::make(n_leaves, 0.0)
  for _pass in 0..<2 {
    for l in 0..<=max_layer {
      for idx, node_idx in layers[l] {
        pos_in_layer[node_idx] = idx.to_double()
      }
    }
    for l in 1..<=max_layer {
      let bucket = layers[l]
      bucket.sort_by(fn(a, b) {
        let pa = match leaf_elements[a].parent_id {
          Some(p) => p
          None => ""
        }
        let pb = match leaf_elements[b].parent_id {
          Some(p) => p
          None => ""
        }
        let pcmp = pa.compare(pb)
        if pcmp != 0 {
          return pcmp
        }
        let ba = barycenter(rev_adj[a], pos_in_layer)
        let bb = barycenter(rev_adj[b], pos_in_layer)
        ba.compare(bb)
      })
    }
  }
  // Measure leaf sizes and assign coordinates
  let leaf_sizes : Array[(Double, Double)] = leaf_elements.map(
    measure_leaf_size,
  )
  let h_gap = 80.0
  let v_gap = 100.0
  let pos_map : Map[String, PositionedNode] = Map([])
  match view.direction {
    TB => {
      // Compute total width of each layer to center them
      let layer_widths : Array[Double] = []
      let layer_heights : Array[Double] = []
      let mut max_w = 0.0
      for l in 0..<=max_layer {
        let bucket = layers[l]
        let mut total_w = 0.0
        let mut max_h = 0.0
        for idx, node_idx in bucket {
          let (w, h) = leaf_sizes[node_idx]
          if idx > 0 {
            total_w += h_gap
          }
          total_w += w
          if h > max_h {
            max_h = h
          }
        }
        layer_widths.push(total_w)
        layer_heights.push(max_h)
        if total_w > max_w {
          max_w = total_w
        }
      }
      let mut cur_y = 80.0
      for l in 0..<=max_layer {
        let bucket = layers[l]
        let mut cur_x = 80.0 + (max_w - layer_widths[l]) / 2.0
        for node_idx in bucket {
          let el = leaf_elements[node_idx]
          let (w, h) = leaf_sizes[node_idx]
          pos_map[el.id] = {
            element: el,
            x: cur_x,
            y: cur_y,
            width: w,
            height: h,
            is_group: false,
          }
          cur_x += w + h_gap
        }
        cur_y += layer_heights[l] + v_gap
      }
    }
    LR => {
      let layer_widths : Array[Double] = []
      let layer_heights : Array[Double] = []
      let mut max_h = 0.0
      for l in 0..<=max_layer {
        let bucket = layers[l]
        let mut max_w = 0.0
        let mut total_h = 0.0
        for idx, node_idx in bucket {
          let (w, h) = leaf_sizes[node_idx]
          if idx > 0 {
            total_h += v_gap
          }
          total_h += h
          if w > max_w {
            max_w = w
          }
        }
        layer_widths.push(max_w)
        layer_heights.push(total_h)
        if total_h > max_h {
          max_h = total_h
        }
      }
      let mut cur_x = 80.0
      for l in 0..<=max_layer {
        let bucket = layers[l]
        let mut cur_y = 80.0 + (max_h - layer_heights[l]) / 2.0
        for node_idx in bucket {
          let el = leaf_elements[node_idx]
          let (w, h) = leaf_sizes[node_idx]
          pos_map[el.id] = {
            element: el,
            x: cur_x,
            y: cur_y,
            width: w,
            height: h,
            is_group: false,
          }
          cur_y += h + v_gap
        }
        cur_x += layer_widths[l] + h_gap
      }
    }
  }
  // Compute compound bounding boxes bottom-up (multiple passes for nested groups)
  let pad_x = 32.0
  let pad_top = 48.0
  let pad_bottom = 28.0
  for _iter in 0..<(group_elements.length() + 1) {
    for grp in group_elements {
      if pos_map.contains(grp.id) {
        continue
      }
      let child_ids = match children_map.get(grp.id) {
        Some(c) => c
        None => []
      }
      let mut all_ready = true
      let mut min_x = 1.0e9
      let mut min_y = 1.0e9
      let mut max_x = -1.0e9
      let mut max_y = -1.0e9
      for cid in child_ids {
        match pos_map.get(cid) {
          Some(cn) => {
            if cn.x < min_x {
              min_x = cn.x
            }
            if cn.y < min_y {
              min_y = cn.y
            }
            if cn.x + cn.width > max_x {
              max_x = cn.x + cn.width
            }
            if cn.y + cn.height > max_y {
              max_y = cn.y + cn.height
            }
          }
          None => all_ready = false
        }
      }
      if all_ready && !child_ids.is_empty() {
        pos_map[grp.id] = {
          element: grp,
          x: min_x - pad_x,
          y: min_y - pad_top,
          width: max_x - min_x + pad_x * 2.0,
          height: max_y - min_y + pad_top + pad_bottom,
          is_group: true,
        }
      }
    }
  }
  // Emit groups first (background), then leaves (foreground)
  let nodes : Array[PositionedNode] = []
  for grp in group_elements {
    match pos_map.get(grp.id) {
      Some(pn) => nodes.push(pn)
      None => ()
    }
  }
  for leaf in leaf_elements {
    match pos_map.get(leaf.id) {
      Some(pn) => nodes.push(pn)
      None => ()
    }
  }
  // Compute positioned edges
  let edges : Array[PositionedEdge] = []
  for rel in view.relationships {
    match (pos_map.get(rel.source_id), pos_map.get(rel.target_id)) {
      (Some(src), Some(dst)) => {
        let scx = src.x + src.width / 2.0
        let scy = src.y + src.height / 2.0
        let dcx = dst.x + dst.width / 2.0
        let dcy = dst.y + dst.height / 2.0
        let (sx, sy) = rect_edge_point(
          scx,
          scy,
          src.width,
          src.height,
          dcx,
          dcy,
        )
        let (ex, ey) = rect_edge_point(
          dcx,
          dcy,
          dst.width,
          dst.height,
          scx,
          scy,
        )
        edges.push({
          relationship: rel,
          start_x: sx,
          start_y: sy,
          end_x: ex,
          end_y: ey,
        })
      }
      _ => ()
    }
  }
  { view_id: view.id, title: view.title, nodes, edges, }
}

///|
fn barycenter(neighbors : Array[Int32], pos : Array[Double]) -> Double {
  if neighbors.is_empty() {
    return 0.0
  }
  let mut sum = 0.0
  for n in neighbors {
    sum += pos[n]
  }
  sum / neighbors.length().to_double()
}
