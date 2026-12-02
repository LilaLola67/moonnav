// Altered MoonBit portal-funnel implementation, using conventional XZ signed
// area and explicit work limits. Reference: DetourNavMeshQuery.cpp v1.6.0;
// original source notice in licenses/recast-source.txt.

///|
priv struct FunnelCorner {
  point : Vec3
  portal : Int32
}

///|
fn PolygonNavMesh::funnel(
  self : PolygonNavMesh,
  start : Vec3,
  goal : Vec3,
  corridor : Array[Int32],
  portals : Array[PolyPortal],
  budget : VoxelBudget,
  limit : Int32,
) -> Array[FunnelCorner] raise NavError {
  let pairs : Array[(Vec3, Vec3)] = []
  for i = 0; i < portals.length(); i = i + 1 {
    let p = portals[i]
    let from = poly_center(self.polygons[corridor[i]])
    let to = poly_center(self.polygons[corridor[i + 1]])
    let midpoint = lerp(p.a, p.b, 0.5)
    let delta = vec3(midpoint.x + to.x - from.x, 0, midpoint.z + to.z - from.z)
    if xz_area(midpoint, delta, p.a) > 0 {
      pairs.push((p.a, p.b))
    } else {
      pairs.push((p.b, p.a))
    }
  }
  pairs.push((goal, goal))
  let result : Array[FunnelCorner] = [{ point: start, portal: -1, }]
  let mut apex = start
  let mut left = start
  let mut right = start
  let mut left_index = -1
  let mut right_index = -1
  let mut i = 0
  while i < pairs.length() {
    voxel_charge(budget, limit)
    let (next_left, next_right) = pairs[i]
    if xz_area(apex, right, next_right) >= 0 {
      if same_xz(apex, right) || xz_area(apex, left, next_right) < 0 {
        right = next_right
        right_index = i
      } else {
        result.push({ point: left, portal: left_index, })
        apex = left
        right = apex
        i = left_index + 1
        right_index = left_index
        continue
      }
    }
    if xz_area(apex, left, next_left) <= 0 {
      if same_xz(apex, left) || xz_area(apex, right, next_left) > 0 {
        left = next_left
        left_index = i
      } else {
        result.push({ point: right, portal: right_index, })
        apex = right
        left = apex
        i = right_index + 1
        left_index = right_index
        continue
      }
    }
    i = i + 1
  }
  if result[result.length() - 1].portal != portals.length() {
    result.push({ point: goal, portal: portals.length(), })
  }
  result
}

///|
fn portal_intersection(
  start : Vec3,
  goal : Vec3,
  a : Vec3,
  b : Vec3,
  after : Double,
) -> Double? {
  let dx = goal.x - start.x
  let dz = goal.z - start.z
  let ex = b.x - a.x
  let ez = b.z - a.z
  let denominator = dx * ez - dz * ex
  if denominator != 0 {
    let t = ((a.x - start.x) * ez - (a.z - start.z) * ex) / denominator
    let u = ((a.x - start.x) * dz - (a.z - start.z) * dx) / denominator
    if t >= after - 1.0e-8 &&
      t >= -1.0e-8 &&
      t <= 1 + 1.0e-8 &&
      u >= -1.0e-8 &&
      u <= 1 + 1.0e-8 {
      Some(@cmp.minimum(1.0, @cmp.maximum(after, t)))
    } else {
      None
    }
  } else {
    let square = dx * dx + dz * dz
    if square == 0 {
      let edge_square = ex * ex + ez * ez
      if edge_square == 0 {
        return if same_xz(start, a) { Some(0) } else { None }
      }
      let u = ((start.x - a.x) * ex + (start.z - a.z) * ez) / edge_square
      return if u >= 0 &&
        u <= 1 &&
        xz_area(a, b, start).abs() <= 1.0e-8 * edge_square {
        Some(0)
      } else {
        None
      }
    }
    if xz_area(start, goal, a).abs() > 1.0e-8 * square {
      return None
    }
    let ta = ((a.x - start.x) * dx + (a.z - start.z) * dz) / square
    let tb = ((b.x - start.x) * dx + (b.z - start.z) * dz) / square
    let lo = @cmp.maximum(after, @cmp.maximum(0.0, @cmp.minimum(ta, tb)))
    let hi = @cmp.minimum(1.0, @cmp.maximum(ta, tb))
    if lo <= hi + 1.0e-8 {
      Some(@cmp.minimum(1.0, lo))
    } else {
      None
    }
  }
}
