///|
fn xz_weights(t : Triangle, point : Vec3) -> Array[Double] {
  let denominator = xz_area(t.a, t.b, t.c)
  let v = xz_area(t.a, point, t.c) / denominator
  let w = xz_area(t.a, t.b, point) / denominator
  [1 - v - w, v, w]
}

///|
fn detail_height(t : Triangle, point : Vec3) -> Vec3 {
  let w = xz_weights(t, point)
  vec3(point.x, w[0] * t.a.y + w[1] * t.b.y + w[2] * t.c.y, point.z)
}

///|
fn detail_interval(t : Triangle, a : Vec3, b : Vec3) -> (Double, Double)? {
  if xz_area(t.a, t.b, t.c) == 0 {
    return None
  }
  let first = xz_weights(t, a)
  let last = xz_weights(t, b)
  let mut lo = 0.0
  let mut hi = 1.0
  for i = 0; i < 3; i = i + 1 {
    let delta = last[i] - first[i]
    if delta == 0 {
      if first[i] < -1.0e-9 {
        return None
      }
    } else {
      let bound = (-1.0e-9 - first[i]) / delta
      if delta > 0 {
        lo = @cmp.maximum(lo, bound)
      } else {
        hi = @cmp.minimum(hi, bound)
      }
      if lo > hi {
        return None
      }
    }
  }
  Some((lo, hi))
}

///|
fn append_ground_point(
  points : Array[Vec3],
  steps : Array[Int32],
  p : Vec3,
  climb : Double,
) -> Unit raise NavError {
  if points.is_empty() {
    points.push(p)
    return
  }
  let previous = points[points.length() - 1]
  if squared_distance(previous, p) <= 1.0e-18 {
    return
  }
  if (previous.x - p.x).abs() <= 1.0e-8 &&
    (previous.z - p.z).abs() <= 1.0e-8 &&
    (previous.y - p.y).abs() > 1.0e-8 {
    guard (previous.y - p.y).abs() <= climb + 1.0e-8 else {
      raise InvalidMesh("Ground path exceeds step height")
    }
    steps.push(points.length() - 1)
  }
  points.push(p)
}

///|
fn PolygonNavMesh::drape_segment(
  self : PolygonNavMesh,
  polygon : Int32,
  a : Vec3,
  b : Vec3,
  points : Array[Vec3],
  steps : Array[Int32],
  budget : VoxelBudget,
  limit : Int32,
) -> Unit raise NavError {
  let intervals : Array[(Double, Double, Int32)] = []
  for i = 0; i < self.details[polygon].length(); i = i + 1 {
    voxel_charge(budget, limit)
    if detail_interval(self.details[polygon][i], a, b) is Some((lo, hi)) {
      intervals.push((lo, hi, i))
    }
  }
  intervals.sort_by((x, y) => {
    if x.0 < y.0 {
      -1
    } else if x.0 > y.0 {
      1
    } else if x.1 > y.1 {
      -1
    } else if x.1 < y.1 {
      1
    } else {
      x.2.compare(y.2)
    }
  })
  let climb = (self.info().climb_voxels + 1).to_double() *
    self.info().cell_height
  let mut covered = 0.0
  let mut supported = false
  for (lo, hi, index) in intervals {
    voxel_charge(budget, limit)
    if supported && hi <= covered {
      continue
    }
    guard lo <= covered + 1.0e-8 else {
      raise InvalidMesh("Ground path leaves detail coverage")
    }
    let t = self.details[polygon][index]
    append_ground_point(
      points,
      steps,
      detail_height(t, lerp(a, b, covered)),
      climb,
    )
    append_ground_point(points, steps, detail_height(t, lerp(a, b, hi)), climb)
    covered = hi
    supported = true
    if covered >= 1 {
      break
    }
  }
  guard supported && covered >= 1 - 1.0e-8 else {
    raise InvalidMesh("Incomplete ground detail coverage")
  }
}

///|
fn PolygonNavMesh::ground_block(
  self : PolygonNavMesh,
  start : Vec3,
  goal : Vec3,
  corridor : Array[Int32],
  portals : Array[PolyPortal],
  points : Array[Vec3],
  steps : Array[Int32],
  budget : VoxelBudget,
  limit : Int32,
) -> Unit raise NavError {
  let corners = self.funnel(start, goal, corridor, portals, budget, limit)
  for i = 1; i < corners.length(); i = i + 1 {
    let first = corners[i - 1]
    let last = corners[i]
    let mut previous = first.point
    let mut parameter = 0.0
    for j = first.portal + 1
        j <= last.portal && j < portals.length()
        j = j + 1 {
      voxel_charge(budget, limit)
      let portal = portals[j]
      let t = match
        portal_intersection(
          first.point,
          last.point,
          portal.a,
          portal.b,
          parameter,
        ) {
        Some(t) => t
        None =>
          raise InvalidMesh("Funnel path does not cross its ordered portals")
      }
      let crossing = lerp(first.point, last.point, t)
      self.drape_segment(
        corridor[j],
        previous,
        crossing,
        points,
        steps,
        budget,
        limit,
      )
      previous = crossing
      parameter = t
    }
    let polygon = corridor[@cmp.minimum(last.portal + 1, corridor.length() - 1)]
    self.drape_segment(
      polygon,
      previous,
      last.point,
      points,
      steps,
      budget,
      limit,
    )
  }
}
