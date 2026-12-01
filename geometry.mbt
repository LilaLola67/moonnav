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
// Closest point by the vertex, edge and face Voronoi regions of a triangle.
fn closest_point(t : Triangle, p : Vec3) -> Vec3 {
  let ab = sub(t.b, t.a)
  let ac = sub(t.c, t.a)
  let ap = sub(p, t.a)
  let d1 = dot(ab, ap)
  let d2 = dot(ac, ap)
  if d1 <= 0.0 && d2 <= 0.0 {
    return t.a
  }
  let bp = sub(p, t.b)
  let d3 = dot(ab, bp)
  let d4 = dot(ac, bp)
  if d3 >= 0.0 && d4 <= d3 {
    return t.b
  }
  let vc = d1 * d4 - d3 * d2
  if vc <= 0.0 && d1 >= 0.0 && d3 <= 0.0 {
    return lerp(t.a, t.b, d1 / (d1 - d3))
  }
  let cp = sub(p, t.c)
  let d5 = dot(ab, cp)
  let d6 = dot(ac, cp)
  if d6 >= 0.0 && d5 <= d6 {
    return t.c
  }
  let vb = d5 * d2 - d1 * d6
  if vb <= 0.0 && d2 >= 0.0 && d6 <= 0.0 {
    return lerp(t.a, t.c, d2 / (d2 - d6))
  }
  let va = d3 * d6 - d5 * d4
  if va <= 0.0 && d4 - d3 >= 0.0 && d5 - d6 >= 0.0 {
    return lerp(t.b, t.c, (d4 - d3) / (d4 - d3 + (d5 - d6)))
  }
  let inv = 1.0 / (va + vb + vc)
  let v = vb * inv
  let w = vc * inv
  vec3(
    t.a.x + ab.x * v + ac.x * w,
    t.a.y + ab.y * v + ac.y * w,
    t.a.z + ab.z * v + ac.z * w,
  )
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
