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
  let opened = Array::make(count, false)
  let closed = Array::make(count, false)
  let centers = self.cells.map(centroid)
  g[first.triangle_index] = 0.0
  opened[first.triangle_index] = true
  let mut reached = false
  while true {
    let mut current = -1
    let mut lowest = 1.0e300
    for i = 0; i < count; i = i + 1 {
      if opened[i] && !closed[i] {
        let score = g[i] + distance(centers[i], centers[last.triangle_index])
        if score < lowest {
          current = i
          lowest = score
        }
      }
    }
    if current < 0 {
      break
    }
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
        let candidate = g[current] +
          distance(centers[current], centers[next]) * multiplier
        if candidate < g[next] {
          g[next] = candidate
          parents[next] = current
          opened[next] = true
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
  append_distinct(points, first.point)
  for i = 0; i + 1 < corridor.length(); i = i + 1 {
    let mut crossing : Vec3? = None
    for portal in self.links[corridor[i]] {
      if portal.to == corridor[i + 1] {
        crossing = Some(lerp(portal.a, portal.b, 0.5))
        break
      }
    }
    match crossing {
      Some(point) => append_distinct(points, point)
      None => raise InvalidMesh("The path corridor has no shared-edge portal")
    }
  }
  append_distinct(points, last.point)
  let mut length = 0.0
  for i = 1; i < points.length(); i = i + 1 {
    length = length + distance(points[i - 1], points[i])
  }
  { triangle_indices: corridor, points, length, }
}
