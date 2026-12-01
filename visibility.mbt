///|
fn barycentric(t : Triangle, p : Vec3) -> Array[Double] {
  let ab = sub(t.b, t.a)
  let ac = sub(t.c, t.a)
  let ap = sub(p, t.a)
  // Squared cross-product magnitude avoids subtracting nearly equal large
  // dot products for long, narrow triangles.
  let normal = cross(ab, ac)
  let denominator = dot(normal, normal)
  let v = dot(cross(ap, ac), normal) / denominator
  let w = dot(cross(ab, ap), normal) / denominator
  [1.0 - v - w, v, w]
}

///|
// Clip a 3D segment against a triangle's plane and barycentric half-spaces.
fn triangle_interval(
  t : Triangle,
  start : Vec3,
  goal : Vec3,
  tolerance : Double,
) -> (Double, Double)? {
  let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
  let norm = dot(normal, normal).sqrt()
  if dot(normal, sub(start, t.a)).abs() / norm > tolerance ||
    dot(normal, sub(goal, t.a)).abs() / norm > tolerance {
    return None
  }
  let first = barycentric(t, start)
  let last = barycentric(t, goal)
  let epsilon = [
    tolerance * distance(t.b, t.c) / norm,
    tolerance * distance(t.a, t.c) / norm,
    tolerance * distance(t.a, t.b) / norm,
  ]
  let mut lo = 0.0
  let mut hi = 1.0
  for i = 0; i < 3; i = i + 1 {
    let delta = last[i] - first[i]
    if delta == 0.0 {
      if first[i] < -epsilon[i] {
        return None
      }
    } else {
      let limit = (-epsilon[i] - first[i]) / delta
      if delta > 0.0 {
        if limit > lo {
          lo = limit
        }
      } else if limit < hi {
        hi = limit
      }
      if lo > hi {
        return None
      }
    }
  }
  Some((lo, hi))
}

///|
fn NavMesh::segment_on_cells(
  self : NavMesh,
  start : Vec3,
  goal : Vec3,
  cells : Array[Int32],
  tolerance : Double,
) -> Bool {
  let ranges : Array[(Double, Double)] = []
  for index in cells {
    if triangle_interval(self.cells[index], start, goal, tolerance)
      is Some(range) {
      ranges.push(range)
      let mut i = ranges.length() - 1
      while i > 0 && ranges[i - 1].0 > range.0 {
        ranges[i] = ranges[i - 1]
        i = i - 1
      }
      ranges[i] = range
    }
  }
  let mut covered = 0.0
  for (lo, hi) in ranges {
    if lo > covered + 0.000000000001 {
      return false
    }
    if hi > covered {
      covered = hi
    }
    if covered >= 1.0 {
      return true
    }
  }
  false
}

///|
/// Test whether a straight 3D segment is continuously supported by connected
/// navigation triangles. This tests a point agent, not body clearance.
pub fn NavMesh::has_surface_line(
  self : NavMesh,
  start : Vec3,
  goal : Vec3,
  tolerance : Double,
) -> Bool raise NavError {
  guard valid_point(start) &&
    valid_point(goal) &&
    finite(tolerance) &&
    tolerance >= 0.0 &&
    tolerance <= 1.0 else {
    raise InvalidQuery("Surface-line tolerance must be finite and in [0, 1]")
  }
  let first = match self.nearest_point(start, tolerance) {
    Some(p) => p
    None => return false
  }
  let last = match self.nearest_point(goal, tolerance) {
    Some(p) => p
    None => return false
  }
  if !self.is_reachable(first.triangle_index, last.triangle_index) {
    return false
  }
  let cells : Array[Int32] = []
  for i = 0; i < self.cells.length(); i = i + 1 {
    cells.push(i)
  }
  self.segment_on_cells(start, goal, cells, tolerance)
}
