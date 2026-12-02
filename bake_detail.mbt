///|
fn source_height(
  triangles : Array[Triangle],
  candidates : Array[Int32],
  floor : Double,
  point : Vec3,
  budget : VoxelBudget,
  limit : Int32,
) -> Vec3 raise NavError {
  let mut best = vec3(point.x, floor, point.z)
  let mut found = false
  for i in candidates {
    voxel_charge(budget, limit)
    let t = triangles[i]
    let weights = xz_weights(t, point)
    if weights.iter().any(w => w < -1.0e-8) {
      continue
    }
    let candidate = detail_height(t, point)
    if candidate.y <= floor + 1.0e-8 && (!found || candidate.y > best.y) {
      best = candidate
      found = true
    }
  }
  best
}

///|
fn source_candidates(
  triangles : Array[Triangle],
  candidates : Array[Int32],
  corner : Vec3,
  grid : VoxelGridInfo,
  height_margin : Double,
  budget : VoxelBudget,
  limit : Int32,
) -> Array[Int32] raise NavError {
  let result : Array[Int32] = []
  for i in candidates {
    voxel_charge(budget, limit)
    let t = triangles[i]
    let clipped = voxel_clip(
      voxel_clip(
        voxel_clip(
          voxel_clip([t.a, t.b, t.c], 0, corner.x, true),
          0,
          corner.x + grid.cell_size,
          false,
        ),
        1,
        corner.z,
        true,
      ),
      1,
      corner.z + grid.cell_size,
      false,
    )
    if clipped.is_empty() {
      continue
    }
    let mut top = clipped[0].y
    for p in clipped {
      top = @cmp.maximum(top, p.y)
    }
    if top <= corner.y + 1.0e-8 && top >= corner.y - height_margin - 1.0e-8 {
      result.push(i)
    }
  }
  result
}

///|
fn detail_cell(
  triangles : Array[Triangle],
  candidates : Array[Int32],
  grid : VoxelGridInfo,
  height_margin : Double,
  span : CompactSpan,
  config : DetailConfig,
  initial_parts : Int32,
  available : Int32,
  budget : VoxelBudget,
) -> Array[Triangle] raise NavError {
  let corner = grid_point(grid, span.x, span.z, span.floor)
  let eligible = source_candidates(
    triangles,
    candidates,
    corner,
    grid,
    height_margin,
    budget,
    config.max_work,
  )
  let base = corner.y
  let mut parts = initial_parts
  while true {
    guard parts * parts * 2 <= available else { raise BudgetExceeded }
    let result : Array[Triangle] = []
    let step = grid.cell_size / parts.to_double()
    let mut valid = true
    for z = 0; z < parts; z = z + 1 {
      for x = 0; x < parts; x = x + 1 {
        let p = vec3(
          corner.x + x.to_double() * step,
          0,
          corner.z + z.to_double() * step,
        )
        let a = source_height(
          triangles,
          eligible,
          base,
          p,
          budget,
          config.max_work,
        )
        let b = source_height(
          triangles,
          eligible,
          base,
          vec3(p.x, 0, p.z + step),
          budget,
          config.max_work,
        )
        let c = source_height(
          triangles,
          eligible,
          base,
          vec3(p.x + step, 0, p.z + step),
          budget,
          config.max_work,
        )
        let d = source_height(
          triangles,
          eligible,
          base,
          vec3(p.x + step, 0, p.z),
          budget,
          config.max_work,
        )
        let first = triangle(a, b, c)
        let second = triangle(a, c, d)
        for point in [a, b, c, d] {
          guard data_point(point, grid) else {
            raise InvalidMesh(
              "Source detail extrapolation exceeds supported coordinates",
            )
          }
        }
        for t in [first, second] {
          let samples = [
            centroid(t),
            lerp(t.a, t.b, 0.5),
            lerp(t.b, t.c, 0.5),
            lerp(t.c, t.a, 0.5),
          ]
          for sample in samples {
            let source = source_height(
              triangles,
              eligible,
              base,
              sample,
              budget,
              config.max_work,
            )
            if (source.y - detail_height(t, sample).y).abs() >
              config.max_error + 1.0e-8 {
              valid = false
            }
          }
        }
        result.push(first)
        result.push(second)
      }
    }
    if valid {
      return result
    }
    guard parts < 16 else { raise BudgetExceeded }
    parts = @cmp.minimum(16, parts * 2)
  }
  raise BudgetExceeded
}

///|
fn PolygonNavMesh::sample_details(
  self : PolygonNavMesh,
  vertices : Array[Vec3],
  indices : Array[Int32],
  config : DetailConfig,
  max_slope : Double,
) -> PolygonNavMesh raise NavError {
  let grid = self.info()
  let height_margin = detail_height_margin(grid, max_slope)
  let initial_parts = validate_detail_config(config, grid)
  let budget : VoxelBudget = { work: 0, spans: 0, }
  let triangles : Array[Triangle] = []
  let bins : Map[Int32, Array[Int32]] = Map([])
  for offset = 0; offset < indices.length(); offset = offset + 3 {
    voxel_charge(budget, config.max_work)
    let t = triangle(
      vertices[indices[offset]],
      vertices[indices[offset + 1]],
      vertices[indices[offset + 2]],
    )
    let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
    let squared = dot(normal, normal)
    if squared == 0 || normal.y == 0 {
      continue
    }
    let index = triangles.length()
    triangles.push(t)
    let min_x = @cmp.minimum(t.a.x, @cmp.minimum(t.b.x, t.c.x))
    let max_x = @cmp.maximum(t.a.x, @cmp.maximum(t.b.x, t.c.x))
    let min_z = @cmp.minimum(t.a.z, @cmp.minimum(t.b.z, t.c.z))
    let max_z = @cmp.maximum(t.a.z, @cmp.maximum(t.b.z, t.c.z))
    let x0 = @cmp.maximum(
      0,
      ((min_x - grid.origin.x) / grid.cell_size).floor().to_int(),
    )
    let x1 = @cmp.minimum(
      grid.width - 1,
      ((max_x - grid.origin.x) / grid.cell_size).floor().to_int(),
    )
    let z0 = @cmp.maximum(
      0,
      ((min_z - grid.origin.z) / grid.cell_size).floor().to_int(),
    )
    let z1 = @cmp.minimum(
      grid.depth - 1,
      ((max_z - grid.origin.z) / grid.cell_size).floor().to_int(),
    )
    for z = z0; z <= z1; z = z + 1 {
      for x = x0; x <= x1; x = x + 1 {
        voxel_charge(budget, config.max_work)
        let p = grid_point(grid, x, z, 0)
        let clipped = voxel_clip(
          voxel_clip(
            voxel_clip(
              voxel_clip([t.a, t.b, t.c], 0, p.x, true),
              0,
              p.x + grid.cell_size,
              false,
            ),
            1,
            p.z,
            true,
          ),
          1,
          p.z + grid.cell_size,
          false,
        )
        if clipped.length() < 3 {
          continue
        }
        let key = x + z * grid.width
        let bin = match bins.get(key) {
          Some(bin) => bin
          None => {
            let bin = []
            bins.set(key, bin)
            bin
          }
        }
        bin.push(index)
      }
    }
  }
  let details : Array[Array[Triangle]] = []
  let mut total = 0
  for polygon in self.polygons {
    let faces : Array[Triangle] = []
    for span_index in polygon.span_indices {
      let span = self.field.compact.spans[span_index]
      let candidates = match bins.get(span.x + span.z * grid.width) {
        Some(bin) => bin
        None => raise InvalidMesh("Missing source detail candidates")
      }
      let cell = detail_cell(
        triangles,
        candidates,
        grid,
        height_margin,
        span,
        config,
        initial_parts,
        config.max_triangles - total,
        budget,
      )
      total = total + cell.length()
      for t in cell {
        faces.push(t)
      }
    }
    if !faces.is_empty() {
      let reference = faces[0]
      let mut planar = true
      for t in faces {
        for p in [t.a, t.b, t.c] {
          voxel_charge(budget, config.max_work)
          if (detail_height(reference, p).y - p.y).abs() > 1.0e-9 {
            planar = false
          }
        }
      }
      if planar {
        let a = detail_height(reference, polygon.vertices[0])
        let b = detail_height(reference, polygon.vertices[1])
        let c = detail_height(reference, polygon.vertices[2])
        let d = detail_height(reference, polygon.vertices[3])
        total = total - faces.length() + 2
        faces.clear()
        faces.push(triangle(a, b, c))
        faces.push(triangle(a, c, d))
      }
    }
    details.push(faces)
  }
  { ..self, details, }
}
