// Altered MoonBit implementation of the Recast filtering/compact pipeline.
// See licenses/recast-source.txt and docs/REFERENCES.md for original notice.

///|
fn voxel_neighbor(x : Int32, z : Int32, direction : Int32) -> (Int32, Int32) {
  match direction {
    0 => (x - 1, z)
    1 => (x, z + 1)
    2 => (x + 1, z)
    _ => (x, z - 1)
  }
}

///|
fn voxel_ceiling(column : Array[SolidSpan], index : Int32) -> Int32 {
  if index + 1 < column.length() {
    column[index + 1].bottom
  } else {
    65535
  }
}

///|
fn VoxelHeightfield::voxel_has_ledge(
  self : VoxelHeightfield,
  x : Int32,
  z : Int32,
  index : Int32,
  budget : VoxelBudget,
) -> Bool raise NavError {
  let grid = self.grid
  let column = self.columns[x + z * grid.width]
  let floor = column[index].top
  let ceiling = voxel_ceiling(column, index)
  let climb = grid.climb_voxels
  let mut lowest = 65535
  let mut accessible_low = floor
  let mut accessible_high = floor
  for direction = 0; direction < 4; direction = direction + 1 {
    let (nx, nz) = voxel_neighbor(x, z, direction)
    if nx < 0 || nz < 0 || nx >= grid.width || nz >= grid.depth {
      return true
    }
    let neighbor = self.columns[nx + nz * grid.width]
    let first_ceiling = if neighbor.is_empty() {
      65535
    } else {
      neighbor[0].bottom
    }
    if @cmp.minimum(ceiling, first_ceiling) - floor >= grid.walkable_height {
      return true // Open space below the first neighboring solid: a drop.
    }
    for j = 0; j < neighbor.length(); j = j + 1 {
      voxel_charge(budget, self.config.max_work)
      let nf = neighbor[j].top
      let nc = voxel_ceiling(neighbor, j)
      if @cmp.minimum(ceiling, nc) - @cmp.maximum(floor, nf) >=
        grid.walkable_height {
        lowest = @cmp.minimum(lowest, nf - floor)
        if (nf - floor).abs() <= climb {
          accessible_low = @cmp.minimum(accessible_low, nf)
          accessible_high = @cmp.maximum(accessible_high, nf)
        }
      }
    }
  }
  lowest < -climb || accessible_high - accessible_low > climb
}

///|
/// Filter low obstacles, ledges and insufficient headroom, then build compact
/// open spans and cardinal connections. Does not erode for agent radius.
pub fn VoxelHeightfield::compact(
  self : VoxelHeightfield,
) -> CompactHeightfield raise NavError {
  let grid = self.grid
  let budget : VoxelBudget = { work: 0, spans: 0, }
  let spans : Array[CompactSpan] = []
  let cells : Array[Array[Int32]] = Array::makei(self.columns.length(), _ => [])
  for z = 0; z < grid.depth; z = z + 1 {
    for x = 0; x < grid.width; x = x + 1 {
      voxel_charge(budget, self.config.max_work)
      let column = self.columns[x + z * grid.width]
      let mut previous_walkable = false
      let mut previous_top = 0
      for i = 0; i < column.length(); i = i + 1 {
        voxel_charge(budget, self.config.max_work)
        let solid = column[i]
        let original_walkable = solid.walkable_top >= 0 &&
          solid.top - solid.walkable_top <= grid.climb_voxels
        let walkable = original_walkable ||
          (previous_walkable && solid.top - previous_top <= grid.climb_voxels)
        previous_walkable = original_walkable // No promotion chains.
        previous_top = solid.top
        let ceiling = voxel_ceiling(column, i)
        if walkable &&
          ceiling - solid.top >= grid.walkable_height &&
          !self.voxel_has_ledge(x, z, i, budget) {
          cells[x + z * grid.width].push(spans.length())
          spans.push({ x, z, floor: solid.top, ceiling, })
        }
      }
    }
  }
  let links : Array[Array[Int32]] = Array::makei(spans.length(), _ => [])
  for i = 0; i < spans.length(); i = i + 1 {
    let span = spans[i]
    for direction = 0; direction < 4; direction = direction + 1 {
      let (nx, nz) = voxel_neighbor(span.x, span.z, direction)
      if nx < 0 || nz < 0 || nx >= grid.width || nz >= grid.depth {
        continue
      }
      for j in cells[nx + nz * grid.width] {
        voxel_charge(budget, self.config.max_work)
        let neighbor = spans[j]
        if (neighbor.floor - span.floor).abs() <= grid.climb_voxels &&
          @cmp.minimum(span.ceiling, neighbor.ceiling) -
          @cmp.maximum(span.floor, neighbor.floor) >=
          grid.walkable_height {
          links[i].push(j)
        }
      }
    }
  }
  { grid, spans, links, }
}
