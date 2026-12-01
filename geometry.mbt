///|
fn finite(value : Double) -> Bool {
  value == value && value - value == 0.0
}

///|
fn valid_point(p : Vec3) -> Bool {
  finite(p.x) &&
  finite(p.y) &&
  finite(p.z) &&
  p.x.abs() <= 1000000000.0 &&
  p.y.abs() <= 1000000000.0 &&
  p.z.abs() <= 1000000000.0
}

///|
fn sub(a : Vec3, b : Vec3) -> Vec3 {
  vec3(a.x - b.x, a.y - b.y, a.z - b.z)
}

///|
fn dot(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn cross(a : Vec3, b : Vec3) -> Vec3 {
  vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

///|
fn lerp(a : Vec3, b : Vec3, t : Double) -> Vec3 {
  vec3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
}

///|
pub fn squared_distance(a : Vec3, b : Vec3) -> Double {
  let delta = sub(a, b)
  dot(delta, delta)
}

///|
pub fn distance(a : Vec3, b : Vec3) -> Double {
  squared_distance(a, b).sqrt()
}

///|
fn centroid(t : Triangle) -> Vec3 {
  vec3(
    (t.a.x + t.b.x + t.c.x) / 3.0,
    (t.a.y + t.b.y + t.c.y) / 3.0,
    (t.a.z + t.b.z + t.c.z) / 3.0,
  )
}

///|
fn closest_on_edge(a : Vec3, b : Vec3, p : Vec3) -> Vec3 {
  let edge = sub(b, a)
  let parameter = dot(sub(p, a), edge) / dot(edge, edge)
  if parameter <= 0 {
    a
  } else if parameter >= 1 {
    b
  } else {
    lerp(a, b, parameter)
  }
}

///|
// Project onto the plane; outside the face, minimize over its three edges.
// Accepted triangles have a nonzero normal and nonzero edge lengths.
fn closest_point(t : Triangle, p : Vec3) -> Vec3 {
  let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
  let offset = dot(sub(p, t.a), normal) / dot(normal, normal)
  let projected = vec3(
    p.x - normal.x * offset,
    p.y - normal.y * offset,
    p.z - normal.z * offset,
  )
  let weights = barycentric(t, projected)
  if weights[0] >= 0 && weights[1] >= 0 && weights[2] >= 0 {
    return projected
  }
  let mut best = closest_on_edge(t.a, t.b, p)
  for candidate in [closest_on_edge(t.b, t.c, p), closest_on_edge(t.c, t.a, p)] {
    if squared_distance(candidate, p) < squared_distance(best, p) {
      best = candidate
    }
  }
  best
}

///|
/// Project onto the nearest walkable triangle within a caller-supplied radius.
/// Equal-distance ties use the lowest triangle index, including stacked floors.
pub fn NavMesh::nearest_point(
  self : NavMesh,
  point : Vec3,
  max_distance : Double,
) -> NearestPoint? raise NavError {
  guard valid_point(point) &&
    finite(max_distance) &&
    max_distance >= 0.0 &&
    max_distance <= 1000000000.0 else {
    raise InvalidQuery("A finite point and a distance in [0, 1e9] are required")
  }
  let mut best : NearestPoint? = None
  let mut best_squared = max_distance * max_distance
  for i = 0; i < self.cells.length(); i = i + 1 {
    let candidate = closest_point(self.cells[i], point)
    let d = squared_distance(candidate, point)
    if d <= best_squared && (best is None || d < best_squared) {
      best_squared = d
      best = Some({ point: candidate, triangle_index: i, distance: d.sqrt(), })
    }
  }
  best
}
