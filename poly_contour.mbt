///|
priv struct BoundaryEdge {
  region : Int32
  area : Int32
  x0 : Int32
  z0 : Int32
  x1 : Int32
  z1 : Int32
  floor : Int32
  direction : Int32
}

///|
fn contour_redundant(a : Vec3, b : Vec3, c : Vec3, error : Double) -> Bool {
  let dx = c.x - a.x
  let dz = c.z - a.z
  let square = dx * dx + dz * dz
  if square == 0 {
    return false
  }
  let t = ((b.x - a.x) * dx + (b.z - a.z) * dz) / square
  if t <= 0 || t >= 1 {
    return false
  }
  // Horizontal boundary must remain exactly the same grid line; only height
  // interpolation may use the requested simplification error.
  let horizontal = (a.x == b.x && b.x == c.x) || (a.z == b.z && b.z == c.z)
  horizontal && (b.y - (a.y + (c.y - a.y) * t)).abs() <= error
}

///|
fn simplify_contour(
  vertices : Array[Vec3],
  error : Double,
  budget : VoxelBudget,
  limit : Int32,
) -> Array[Vec3] raise NavError {
  let result : Array[Vec3] = []
  for v in vertices {
    voxel_charge(budget, limit)
    while result.length() >= 2 &&
          contour_redundant(
            result[result.length() - 2],
            result[result.length() - 1],
            v,
            error,
          ) {
      ignore(result.pop())
    }
    result.push(v)
  }
  while result.length() > 3 &&
        contour_redundant(
          result[result.length() - 2],
          result[result.length() - 1],
          result[0],
          error,
        ) {
    voxel_charge(budget, limit)
    ignore(result.pop())
  }
  while result.length() > 3 &&
        contour_redundant(
          result[result.length() - 1],
          result[0],
          result[1],
          error,
        ) {
    for _ in result {
      voxel_charge(budget, limit)
    }
    ignore(result.remove(0))
  }
  result
}

///|
fn RegionField::trace_contours(
  self : RegionField,
  config : PolyConfig,
  budget : VoxelBudget,
) -> Array[NavContour] raise NavError {
  let edges : Array[BoundaryEdge] = []
  let starts : Map[(Int32, Int32, Int32), Array[Int32]] = Map([])
  let grid = self.compact.grid
  for i = 0; i < self.labels.length(); i = i + 1 {
    if self.labels[i] == 0 {
      continue
    }
    let p = self.compact.spans[i]
    let internal = Array::make(4, false)
    for j in self.compact.links[i] {
      voxel_charge(budget, config.max_work)
      if self.labels[j] == self.labels[i] {
        internal[self.compact.direction(i, j)] = true
      }
    }
    for direction = 0; direction < 4; direction = direction + 1 {
      voxel_charge(budget, config.max_work)
      if internal[direction] {
        continue
      }
      let (x0, z0, x1, z1, heading) = match direction {
        0 => (p.x, p.z, p.x, p.z + 1, 1)
        1 => (p.x, p.z + 1, p.x + 1, p.z + 1, 0)
        2 => (p.x + 1, p.z + 1, p.x + 1, p.z, 3)
        _ => (p.x + 1, p.z, p.x, p.z, 2)
      }
      let key = (self.labels[i], x0, z0)
      let bucket = match starts.get(key) {
        Some(bucket) => bucket
        None => {
          let bucket = []
          starts.set(key, bucket)
          bucket
        }
      }
      bucket.push(edges.length())
      edges.push({
        region: self.labels[i],
        area: self.areas[i],
        x0,
        z0,
        x1,
        z1,
        floor: p.floor,
        direction: heading,
      })
    }
  }
  let visited = Array::make(edges.length(), false)
  let contours : Array[NavContour] = []
  for seed = 0; seed < edges.length(); seed = seed + 1 {
    if visited[seed] {
      continue
    }
    let first = edges[seed]
    let vertices : Array[Vec3] = []
    let mut current = seed
    let mut signed_area = 0.0
    while true {
      voxel_charge(budget, config.max_work)
      guard !visited[current] else {
        raise InvalidMesh("Contour boundary did not close")
      }
      visited[current] = true
      let edge = edges[current]
      vertices.push(grid_point(grid, edge.x0, edge.z0, edge.floor))
      signed_area = signed_area +
        edge.x0.to_double() * edge.z1.to_double() -
        edge.x1.to_double() * edge.z0.to_double()
      if edge.x1 == first.x0 && edge.z1 == first.z0 {
        break
      }
      let mut selected = -1
      let mut best = 5
      if starts.get((edge.region, edge.x1, edge.z1)) is Some(bucket) {
        for next in bucket {
          voxel_charge(budget, config.max_work)
          if visited[next] {
            continue
          }
          let turn = (edges[next].direction - edge.direction + 4) % 4
          let priority = match turn {
            3 => 0
            0 => 1
            1 => 2
            _ => 3
          }
          if priority < best {
            selected = next
            best = priority
          }
        }
      }
      guard selected >= 0 else { raise InvalidMesh("Open region contour") }
      current = selected
    }
    guard signed_area != 0 else {
      raise InvalidMesh("Zero-area region contour")
    }
    contours.push({
      vertices: simplify_contour(
        vertices,
        config.contour_max_error,
        budget,
        config.max_work,
      ),
      region: first.region,
      area: first.area,
      hole: signed_area > 0,
    })
  }
  contours
}
