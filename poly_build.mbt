///|
priv struct PortalRun {
  low : Int32
  high : Int32
}

///|
fn RegionField::rectangle_cell(
  self : RegionField,
  lookup : Map[(Int32, Int32, Int32), Int32],
  owners : Array[Int32],
  region : Int32,
  x : Int32,
  z : Int32,
  floor : Int32,
) -> Int32 {
  match lookup.get((region, x, z)) {
    Some(i) =>
      if owners[i] < 0 && self.compact.spans[i].floor == floor {
        i
      } else {
        -1
      }
    None => -1
  }
}

///|
/// Convex rectangle decomposition exactly covers the retained grid regions.
/// Contour holes stay empty; partial shared edges become explicit portals.
pub fn RegionField::build_mesh(
  self : RegionField,
  config : PolyConfig,
) -> PolygonNavMesh raise NavError {
  validate_poly_config(config)
  let budget : VoxelBudget = { work: 0, spans: 0, }
  let contours = self.trace_contours(config, budget)
  let grid = self.compact.grid
  let lookup : Map[(Int32, Int32, Int32), Int32] = Map([])
  let owners = Array::make(self.labels.length(), -1)
  for i = 0; i < self.labels.length(); i = i + 1 {
    voxel_charge(budget, config.max_work)
    if self.labels[i] > 0 {
      let p = self.compact.spans[i]
      lookup.set((self.labels[i], p.x, p.z), i)
    }
  }
  let polygons : Array[NavPolygon] = []
  let details : Array[Array[Triangle]] = []
  for seed = 0; seed < owners.length(); seed = seed + 1 {
    if self.labels[seed] == 0 || owners[seed] >= 0 {
      continue
    }
    guard polygons.length() < config.max_polygons else { raise BudgetExceeded }
    let p = self.compact.spans[seed]
    let region = self.labels[seed]
    let mut width = 1
    let mut previous = seed
    while true {
      voxel_charge(budget, config.max_work)
      let next = self.rectangle_cell(
        lookup,
        owners,
        region,
        p.x + width,
        p.z,
        p.floor,
      )
      if next < 0 || !self.compact.links[previous].contains(next) {
        break
      }
      previous = next
      width = width + 1
    }
    let mut depth = 1
    while true {
      let mut can_grow = true
      for dx = 0; dx < width; dx = dx + 1 {
        voxel_charge(budget, config.max_work)
        let next = self.rectangle_cell(
          lookup,
          owners,
          region,
          p.x + dx,
          p.z + depth,
          p.floor,
        )
        if next < 0 {
          can_grow = false
          break
        }
        let above = lookup.get((region, p.x + dx, p.z + depth - 1)).unwrap()
        if !self.compact.links[above].contains(next) {
          can_grow = false
          break
        }
      }
      if !can_grow {
        break
      }
      depth = depth + 1
    }
    let members : Array[Int32] = []
    for dz = 0; dz < depth; dz = dz + 1 {
      for dx = 0; dx < width; dx = dx + 1 {
        voxel_charge(budget, config.max_work)
        let i = lookup.get((region, p.x + dx, p.z + dz)).unwrap()
        owners[i] = polygons.length()
        members.push(i)
      }
    }
    let a = grid_point(grid, p.x, p.z, p.floor)
    let b = grid_point(grid, p.x, p.z + depth, p.floor)
    let c = grid_point(grid, p.x + width, p.z + depth, p.floor)
    let d = grid_point(grid, p.x + width, p.z, p.floor)
    polygons.push({
      vertices: [a, b, c, d],
      region,
      area: self.areas[seed],
      span_indices: members,
    })
    details.push([triangle(a, b, c), triangle(a, c, d)])
  }
  let runs : Map[(Int32, Int32, Int32, Int32), Array[PortalRun]] = Map([])
  for i = 0; i < owners.length(); i = i + 1 {
    if owners[i] < 0 {
      continue
    }
    let p = self.compact.spans[i]
    for j in self.compact.links[i] {
      voxel_charge(budget, config.max_work)
      if j <= i || owners[j] < 0 || owners[i] == owners[j] {
        continue
      }
      let q = self.compact.spans[j]
      let axis = if p.x != q.x { 0 } else { 1 }
      let line = if axis == 0 {
        @cmp.maximum(p.x, q.x)
      } else {
        @cmp.maximum(p.z, q.z)
      }
      let low = if axis == 0 { p.z } else { p.x }
      let key = (
        @cmp.minimum(owners[i], owners[j]),
        @cmp.maximum(owners[i], owners[j]),
        axis,
        line,
      )
      let bucket = match runs.get(key) {
        Some(bucket) => bucket
        None => {
          let bucket = []
          runs.set(key, bucket)
          bucket
        }
      }
      bucket.push({ low, high: low + 1, })
    }
  }
  let links : Array[Array[PolyPortal]] = Array::makei(polygons.length(), _ => [])
  let keys = runs.keys().collect()
  keys.sort()
  for key in keys {
    let (a, b, axis, line) = key
    let bucket = runs.get(key).unwrap()
    bucket.sort_by_key(run => run.low)
    let merged : Array[PortalRun] = []
    for run in bucket {
      voxel_charge(budget, config.max_work)
      if !merged.is_empty() && merged[merged.length() - 1].high >= run.low {
        let old = merged[merged.length() - 1]
        merged[merged.length() - 1] = {
          low: old.low,
          high: @cmp.maximum(old.high, run.high),
        }
      } else {
        merged.push(run)
      }
    }
    for run in merged {
      let (x0, z0, x1, z1) = if axis == 0 {
        (line, run.low, line, run.high)
      } else {
        (run.low, line, run.high, line)
      }
      let af = self.compact.spans[polygons[a].span_indices[0]].floor
      let bf = self.compact.spans[polygons[b].span_indices[0]].floor
      let p = grid_point(grid, x0, z0, af)
      let q = grid_point(grid, x1, z1, af)
      let r = grid_point(grid, x0, z0, bf)
      let s = grid_point(grid, x1, z1, bf)
      links[a].push({
        to: b,
        a: p,
        b: q,
        landing_a: r,
        landing_b: s,
        off_mesh: false,
      })
      links[b].push({
        to: a,
        a: r,
        b: s,
        landing_a: p,
        landing_b: q,
        off_mesh: false,
      })
    }
  }
  {
    bake_config: None,
    area_boxes: [],
    field: self,
    config,
    polygons,
    links,
    contours,
    details,
  }
}
