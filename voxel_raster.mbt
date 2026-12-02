// MoonBit adaptation of Recast's raster/union pipeline, with owned arrays,
// bounded work and deterministic eligible-top tracking. This is an altered
// implementation, not the original Recast source. Original source notice:
// licenses/recast-source.txt; reference commit in docs/REFERENCES.md.

///|
fn voxel_axis(p : Vec3, axis : Int32) -> Double {
  if axis == 0 {
    p.x
  } else {
    p.z
  }
}

///|
// Sutherland-Hodgman clipping retains height along each clipped triangle edge.
fn voxel_clip(
  polygon : Array[Vec3],
  axis : Int32,
  plane : Double,
  keep_above : Bool,
) -> Array[Vec3] {
  let output : Array[Vec3] = []
  if polygon.is_empty() {
    return output
  }
  let mut previous = polygon[polygon.length() - 1]
  let mut d_previous = voxel_axis(previous, axis) - plane
  for point in polygon {
    let d = voxel_axis(point, axis) - plane
    let inside = if keep_above { d >= 0 } else { d <= 0 }
    let previous_inside = if keep_above {
      d_previous >= 0
    } else {
      d_previous <= 0
    }
    if inside != previous_inside {
      output.push(lerp(previous, point, d_previous / (d_previous - d)))
    }
    if inside {
      output.push(point)
    }
    previous = point
    d_previous = d
  }
  output
}

///|
fn voxel_insert(
  column : Array[SolidSpan],
  bottom : Int32,
  top : Int32,
  walkable : Bool,
  budget : VoxelBudget,
  config : VoxelConfig,
) -> Unit raise NavError {
  let mut lo = bottom
  let mut hi = top
  let mut eligible_top = if walkable { top } else { -1 }
  let mut at = 0
  while at < column.length() {
    voxel_charge(budget, config.max_work)
    let old = column[at]
    if old.top < lo {
      at = at + 1
    } else {
      break
    }
  }
  let mut end = at
  while end < column.length() && column[end].bottom <= hi {
    voxel_charge(budget, config.max_work)
    let old = column[end]
    lo = @cmp.minimum(lo, old.bottom)
    hi = @cmp.maximum(hi, old.top)
    eligible_top = @cmp.maximum(eligible_top, old.walkable_top)
    end = end + 1
  }
  let next_count = budget.spans - (end - at) + 1
  guard next_count <= config.max_spans else { raise BudgetExceeded }
  let merged : SolidSpan = { bottom: lo, top: hi, walkable_top: eligible_top, }
  if end == at {
    for i = at; i < column.length(); i = i + 1 {
      voxel_charge(budget, config.max_work)
    }
    column.insert(at, merged)
  } else {
    column[at] = merged
    let count = column.length() - end
    for i = 0; i < count; i = i + 1 {
      voxel_charge(budget, config.max_work)
      column[at + 1 + i] = column[end + i]
    }
    column.truncate(at + 1 + count)
  }
  budget.spans = next_count
}

///|
// A nonvertical face touching a cell only along an edge has no surface in it.
// Vertical source walls are handled separately and retain their solid spans.
fn voxel_has_projected_area(polygon : Array[Vec3], cell_size : Double) -> Bool {
  let mut twice_area = 0.0
  for i = 1; i + 1 < polygon.length(); i = i + 1 {
    let a = sub(polygon[i], polygon[0])
    let b = sub(polygon[i + 1], polygon[0])
    twice_area = twice_area + (a.x * b.z - a.z * b.x).abs()
  }
  twice_area > cell_size * cell_size * 1.0e-12
}

///|
/// Rasterize all solid triangles, retaining upward walkable tops. The result
/// is an intermediate heightfield, not a radius-eroded navigation mesh.
pub fn voxelize(
  vertices : Array[Vec3],
  indices : Array[Int32],
  config : VoxelConfig,
) -> VoxelHeightfield raise NavError {
  let (height, climb) = validate_voxel_config(config)
  guard indices.length() % 3 == 0 else {
    raise InvalidMesh("The index count must be a multiple of three")
  }
  guard indices.length() / 3 <= config.max_triangles &&
    vertices.length() <= config.max_triangles * 3 else {
    raise BudgetExceeded
  }
  let budget : VoxelBudget = { work: 0, spans: 0, }
  for vertex in vertices {
    voxel_charge(budget, config.max_work)
    guard valid_point(vertex) else {
      raise InvalidMesh("Invalid voxel input vertex")
    }
  }
  let mut low = vec3(1000000000, 1000000000, 1000000000)
  let mut high = vec3(-1000000000, -1000000000, -1000000000)
  for index in indices {
    voxel_charge(budget, config.max_work)
    guard index >= 0 && index < vertices.length() else {
      raise InvalidMesh("Voxel input index is out of range")
    }
    let p = vertices[index]
    low = vec3(
      @cmp.minimum(low.x, p.x),
      @cmp.minimum(low.y, p.y),
      @cmp.minimum(low.z, p.z),
    )
    high = vec3(
      @cmp.maximum(high.x, p.x),
      @cmp.maximum(high.y, p.y),
      @cmp.maximum(high.z, p.z),
    )
  }
  if indices.is_empty() {
    return {
      grid: {
        origin: vec3(0, 0, 0),
        width: 0,
        depth: 0,
        cell_size: config.cell_size,
        cell_height: config.cell_height,
        walkable_height: height,
        climb_voxels: climb,
      },
      config,
      columns: [],
      build_stats: {
        input_triangles: 0,
        degenerate_triangles: 0,
        solid_spans: 0,
        raster_tests: 0,
      },
    }
  }
  let width = @cmp.maximum(1.0, ((high.x - low.x) / config.cell_size).ceil())
  let depth = @cmp.maximum(1.0, ((high.z - low.z) / config.cell_size).ceil())
  guard width <= config.max_cells.to_double() &&
    depth <= config.max_cells.to_double() &&
    width * depth <= config.max_cells.to_double() else {
    raise BudgetExceeded
  }
  let vertical = (high.y - low.y) / config.cell_height + 1
  guard finite(vertical) && vertical.ceil() + 1 + height.to_double() <= 65535 else {
    raise InvalidConfig(
      "Scene vertical extent leaves insufficient voxel headroom",
    )
  }
  let grid : VoxelGridInfo = {
    origin: vec3(low.x, low.y - config.cell_height, low.z),
    width: width.to_int(),
    depth: depth.to_int(),
    cell_size: config.cell_size,
    cell_height: config.cell_height,
    walkable_height: height,
    climb_voxels: climb,
  }
  guard grid.width * grid.depth <= config.max_work - budget.work else {
    raise BudgetExceeded
  }
  budget.work = budget.work + grid.width * grid.depth
  let columns : Array[Array[SolidSpan]] = Array::makei(
    grid.width * grid.depth,
    _ => [],
  )
  let slope_cos = @math.cos(config.max_slope_degrees * 3.141592653589793 / 180)
  let mut degenerate = 0
  let mut raster_tests = 0
  for offset = 0; offset < indices.length(); offset = offset + 3 {
    voxel_charge(budget, config.max_work)
    let a = vertices[indices[offset]]
    let b = vertices[indices[offset + 1]]
    let c = vertices[indices[offset + 2]]
    let normal = cross(sub(b, a), sub(c, a))
    let area_squared = dot(normal, normal)
    if area_squared == 0 {
      degenerate = degenerate + 1
      continue
    }
    let walkable = normal.y > 0 && normal.y / area_squared.sqrt() >= slope_cos
    let min_x = @cmp.minimum(a.x, @cmp.minimum(b.x, c.x))
    let max_x = @cmp.maximum(a.x, @cmp.maximum(b.x, c.x))
    let min_z = @cmp.minimum(a.z, @cmp.minimum(b.z, c.z))
    let max_z = @cmp.maximum(a.z, @cmp.maximum(b.z, c.z))
    let x0 = @cmp.maximum(
      0,
      ((min_x - low.x) / config.cell_size).floor().to_int(),
    )
    let x1 = @cmp.minimum(
      grid.width - 1,
      ((max_x - low.x) / config.cell_size).floor().to_int(),
    )
    let z0 = @cmp.maximum(
      0,
      ((min_z - low.z) / config.cell_size).floor().to_int(),
    )
    let z1 = @cmp.minimum(
      grid.depth - 1,
      ((max_z - low.z) / config.cell_size).floor().to_int(),
    )
    for z = z0; z <= z1; z = z + 1 {
      for x = x0; x <= x1; x = x + 1 {
        voxel_charge(budget, config.max_work)
        raster_tests = raster_tests + 1
        let left = grid.origin.x + x.to_double() * config.cell_size
        let near = grid.origin.z + z.to_double() * config.cell_size
        let polygon = voxel_clip(
          voxel_clip(
            voxel_clip(
              voxel_clip([a, b, c], 0, left, true),
              0,
              left + config.cell_size,
              false,
            ),
            1,
            near,
            true,
          ),
          1,
          near + config.cell_size,
          false,
        )
        if polygon.length() < 3 {
          continue
        }
        if normal.y != 0 && !voxel_has_projected_area(polygon, grid.cell_size) {
          continue
        }
        let mut min_y = polygon[0].y
        let mut max_y = min_y
        for p in polygon {
          min_y = @cmp.minimum(min_y, p.y)
          max_y = @cmp.maximum(max_y, p.y)
        }
        let bottom = @cmp.maximum(
          0,
          ((min_y - grid.origin.y) / config.cell_height).floor().to_int(),
        )
        let top = @cmp.maximum(
          bottom + 1,
          ((max_y - grid.origin.y) / config.cell_height).ceil().to_int(),
        )
        guard top < 65535 else {
          raise InvalidConfig("Raster height exceeds voxel range")
        }
        voxel_insert(
          columns[x + z * grid.width],
          bottom,
          top,
          walkable,
          budget,
          config,
        )
      }
    }
  }
  {
    grid,
    config,
    columns,
    build_stats: {
      input_triangles: indices.length() / 3,
      degenerate_triangles: degenerate,
      solid_spans: budget.spans,
      raster_tests,
    },
  }
}

///|
pub fn VoxelHeightfield::from_triangles(
  triangles : Array[Triangle],
  config : VoxelConfig,
) -> VoxelHeightfield raise NavError {
  ignore(validate_voxel_config(config))
  guard triangles.length() <= config.max_triangles &&
    triangles.length() <= config.max_work / 6 else {
    raise BudgetExceeded
  }
  let vertices : Array[Vec3] = []
  let indices : Array[Int32] = []
  for t in triangles {
    let base = vertices.length()
    vertices.push(t.a)
    vertices.push(t.b)
    vertices.push(t.c)
    indices.push(base)
    indices.push(base + 1)
    indices.push(base + 2)
  }
  voxelize(vertices, indices, config)
}

///|
/// Rasterize original OBJ solids, including nonwalkable walls and ceilings.
pub fn voxelize_obj(
  source : String,
  config : VoxelConfig,
) -> VoxelHeightfield raise NavError {
  ignore(validate_voxel_config(config))
  let (vertices, indices) = parse_obj_geometry(source, config.max_triangles)
  voxelize(vertices, indices, config)
}
