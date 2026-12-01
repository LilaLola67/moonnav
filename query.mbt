///|
fn append_distinct(points : Array[Vec3], point : Vec3) -> Unit {
  if points.is_empty() || points[points.length() - 1] != point {
    points.push(point)
  }
}

///|
/// Find a connected triangle corridor with A*, then follow shared-edge
/// midpoints. Every segment stays inside a convex triangle, including ramps.
/// The centroid graph's shortest route is not a globally shortest surface path.
/// Endpoints are projected independently, each within projection_distance.
pub fn NavMesh::find_path(
  self : NavMesh,
  start : Vec3,
  goal : Vec3,
  projection_distance : Double,
) -> SurfacePath raise NavError {
  self.find_path_with_options(
    start,
    goal,
    projection_distance,
    default_query_options(),
  )
}

///|
/// Block selected triangles and assign costs >= 1 without modifying the mesh.
pub fn NavMesh::find_path_with_options(
  self : NavMesh,
  start : Vec3,
  goal : Vec3,
  projection_distance : Double,
  options : QueryOptions,
) -> SurfacePath raise NavError {
  self.find_path_limited(start, goal, projection_distance, options, 1000000)
}

///|
/// Bound expanded nodes independently from reachability; a budget failure is
/// reported separately from NoPath. Uses a deterministic binary priority queue.
pub fn NavMesh::find_path_limited(
  self : NavMesh,
  start : Vec3,
  goal : Vec3,
  projection_distance : Double,
  options : QueryOptions,
  max_expansions : Int32,
) -> SurfacePath raise NavError {
  guard max_expansions > 0 else {
    raise InvalidQuery("Expansion budget must be positive")
  }
  let blocked = self.validate_options(options)
  let first = match self.nearest_point(start, projection_distance) {
    Some(point) => point
    None => raise NoPath
  }
  let last = match self.nearest_point(goal, projection_distance) {
    Some(point) => point
    None => raise NoPath
  }
  let count = self.cells.length()
  guard !blocked[first.triangle_index] && !blocked[last.triangle_index] else {
    raise NoPath
  }
  guard self.components[first.triangle_index] ==
    self.components[last.triangle_index] else {
    raise NoPath
  }
  let g = Array::make(count, 1.0e300)
  let parents = Array::make(count, -1)
  let parent_portals : Array[Portal?] = Array::make(count, None)
  let closed = Array::make(count, false)
  let centers = self.cells.map(centroid)
  g[first.triangle_index] = 0.0
  let open : Array[OpenNode] = []
  heap_push(open, {
    node: first.triangle_index,
    cost: 0.0,
    score: distance(centers[first.triangle_index], centers[last.triangle_index]),
  })
  let mut expanded = 0
  let mut reached = false
  while true {
    let entry = match heap_pop(open) {
      Some(entry) => entry
      None => break
    }
    let current = entry.node
    if closed[current] || entry.cost != g[current] {
      continue
    }
    guard expanded < max_expansions else { raise BudgetExceeded }
    expanded = expanded + 1
    if current == last.triangle_index {
      reached = true
      break
    }
    closed[current] = true
    for portal in self.links[current] {
      let next = portal.to
      if !closed[next] && !blocked[next] {
        let multiplier = if options.traversal_costs.is_empty() {
          1.0
        } else {
          (options.traversal_costs[current] + options.traversal_costs[next]) /
          2.0
        }
        let edge_length = if portal.off_mesh {
          distance(centers[current], portal.a) +
          distance(portal.a, portal.b) +
          distance(portal.b, centers[next])
        } else {
          distance(centers[current], centers[next])
        }
        let candidate = g[current] + edge_length * multiplier
        if candidate < g[next] {
          g[next] = candidate
          parents[next] = current
          parent_portals[next] = Some(portal)
          heap_push(open, {
            node: next,
            cost: candidate,
            score: candidate +
            distance(centers[next], centers[last.triangle_index]),
          })
        }
      }
    }
  }
  guard reached else { raise NoPath }
  let reverse : Array[Int32] = []
  let mut current = last.triangle_index
  while current >= 0 {
    reverse.push(current)
    current = parents[current]
  }
  let corridor : Array[Int32] = []
  for i = reverse.length() - 1; i >= 0; i = i - 1 {
    corridor.push(reverse[i])
  }
  let points : Array[Vec3] = []
  let off_mesh_segments : Array[Int32] = []
  append_distinct(points, first.point)
  for i = 0; i + 1 < corridor.length(); i = i + 1 {
    match parent_portals[corridor[i + 1]] {
      Some(portal) =>
        if portal.off_mesh {
          append_distinct(points, portal.a)
          let segment = points.length() - 1
          append_distinct(points, portal.b)
          if points.length() - 1 > segment {
            off_mesh_segments.push(segment)
          }
        } else {
          append_distinct(points, lerp(portal.a, portal.b, 0.5))
        }
      None => raise InvalidMesh("The path corridor has no shared-edge portal")
    }
  }
  append_distinct(points, last.point)
  let mut length = 0.0
  for i = 1; i < points.length(); i = i + 1 {
    length = length + distance(points[i - 1], points[i])
  }
  { triangle_indices: corridor, points, length, off_mesh_segments, }
}
