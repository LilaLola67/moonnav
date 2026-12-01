///|
/// Greedy visibility simplification inside the supplied corridor. This is not
/// Detour's funnel algorithm. Height changes and holes cannot be shortcut.
pub fn NavMesh::simplify_path(
  self : NavMesh,
  path : SurfacePath,
  tolerance : Double,
) -> SurfacePath raise NavError {
  guard path.off_mesh_segments.is_empty() else {
    raise InvalidQuery(
      "Off-mesh paths require connection-aware movement and cannot be simplified",
    )
  }
  guard finite(tolerance) && tolerance >= 0.0 && tolerance <= 1.0 else {
    raise InvalidQuery("Simplification tolerance must be in [0, 1]")
  }
  guard !path.triangle_indices.is_empty() && !path.points.is_empty() else {
    raise InvalidQuery("A non-empty surface path is required")
  }
  for index in path.triangle_indices {
    ignore(self.component_id(index))
  }
  for point in path.points {
    guard valid_point(point) else {
      raise InvalidQuery("Path contains an invalid point")
    }
  }
  for i = 1; i < path.triangle_indices.length(); i = i + 1 {
    let from = path.triangle_indices[i - 1]
    let to = path.triangle_indices[i]
    guard from == to || self.links[from].iter().any(edge => edge.to == to) else {
      raise InvalidQuery("Path corridor contains disconnected triangles")
    }
  }
  for i = 0; i < path.points.length(); i = i + 1 {
    let next = if i + 1 < path.points.length() { i + 1 } else { i }
    guard self.segment_on_cells(
      path.points[i],
      path.points[next],
      path.triangle_indices,
      tolerance,
    ) else {
      raise InvalidQuery("Path leaves its surface corridor")
    }
  }
  let points = [path.points[0]]
  let mut i = 0
  while i + 1 < path.points.length() {
    let mut next = path.points.length() - 1
    while next > i + 1 &&
          !self.segment_on_cells(
            path.points[i],
            path.points[next],
            path.triangle_indices,
            tolerance,
          ) {
      next = next - 1
    }
    append_distinct(points, path.points[next])
    i = next
  }
  let mut length = 0.0
  for j = 1; j < points.length(); j = j + 1 {
    length = length + distance(points[j - 1], points[j])
  }
  {
    triangle_indices: path.triangle_indices.copy(),
    points,
    length,
    off_mesh_segments: [],
  }
}
