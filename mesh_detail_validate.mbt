///|
fn data_depth_check(
  source : String,
  budget : VoxelBudget,
  limit : Int32,
) -> Unit raise NavError {
  let mut depth = 0
  let mut quoted = false
  let mut escaped = false
  for ch in source.iter() {
    voxel_charge(budget, limit)
    if quoted {
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        quoted = false
      }
    } else if ch == '"' {
      quoted = true
    } else if ch == '{' || ch == '[' {
      depth = depth + 1
      guard depth <= 16 else {
        raise InvalidMesh("Navigation data nesting exceeds 16")
      }
    } else if ch == '}' || ch == ']' {
      depth = depth - 1
      guard depth >= 0 else { raise InvalidMesh("Unbalanced navigation JSON") }
    }
  }
}

///|
fn data_point(p : Vec3, grid : VoxelGridInfo) -> Bool {
  let bound = 1000000000.0 + grid.cell_size + grid.cell_height
  finite(p.x) &&
  finite(p.y) &&
  finite(p.z) &&
  p.x.abs() <= bound &&
  p.y.abs() <= bound &&
  p.z.abs() <= bound
}

///|
fn data_same_xz(a : Vec3, b : Vec3) -> Bool {
  a.x == b.x && a.z == b.z
}

///|
fn data_quad_pair(
  first : Triangle,
  second : Triangle,
  a : Vec3,
  b : Vec3,
  c : Vec3,
  d : Vec3,
) -> Bool {
  data_same_xz(first.a, a) &&
  data_same_xz(first.b, b) &&
  data_same_xz(first.c, c) &&
  data_same_xz(second.a, a) &&
  data_same_xz(second.b, c) &&
  data_same_xz(second.c, d)
}

///|
fn data_detail_layout(
  file : MeshFile,
  polygon : Int32,
  budget : VoxelBudget,
  limit : Int32,
) -> Unit raise NavError {
  let p = file.polygons[polygon]
  let faces = file.details[polygon]
  guard faces.length() >= 2 else {
    raise InvalidMesh("Missing polygon detail triangles")
  }
  let heights : Map[(Double, Double), (Double, Double)] = Map([])
  let reference_height = p.vertices[0].y
  let height_margin = match file.bake_config {
    Some(config) =>
      detail_height_margin(file.grid, config.voxel.max_slope_degrees)
    None => 0.0
  }
  let climb = (file.grid.climb_voxels + 1).to_double() * file.grid.cell_height +
    1.0e-7
  for face in faces {
    voxel_charge(budget, limit)
    guard data_point(face.a, file.grid) &&
      data_point(face.b, file.grid) &&
      data_point(face.c, file.grid) &&
      xz_area(face.a, face.b, face.c) < 0 else {
      raise InvalidMesh("Invalid or degenerate detail triangle")
    }
    for point in [face.a, face.b, face.c] {
      guard (point.y - reference_height).abs() <= height_margin + 1.0e-7 else {
        raise InvalidMesh("Detail height disagrees with its voxel layer")
      }
      let key = (point.x, point.z)
      let old = heights.get(key).unwrap_or((point.y, point.y))
      let low = @cmp.minimum(old.0, point.y)
      let high = @cmp.maximum(old.1, point.y)
      guard high - low <= climb else {
        raise InvalidMesh("Inconsistent detail seam heights")
      }
      heights.set(key, (low, high))
    }
  }
  if faces.length() == 2 &&
    data_quad_pair(
      faces[0],
      faces[1],
      p.vertices[0],
      p.vertices[1],
      p.vertices[2],
      p.vertices[3],
    ) {
    return
  }
  let mut cursor = 0
  for span_index in p.span_indices {
    voxel_charge(budget, limit)
    guard cursor < faces.length() else {
      raise InvalidMesh("Incomplete detail cell layout")
    }
    let span = file.spans[span_index]
    let corner = grid_point(file.grid, span.x, span.z, span.floor)
    let first = faces[cursor]
    let step_x = first.c.x - first.a.x
    let step_z = first.b.z - first.a.z
    guard step_x > 0 && step_z > 0 else {
      raise InvalidMesh("Invalid detail cell step")
    }
    let value = (file.grid.cell_size / step_x).round()
    guard value >= 1 && value <= 16 else {
      raise InvalidMesh("Unsupported detail subdivision")
    }
    let parts = value.to_int()
    let step = file.grid.cell_size / parts.to_double()
    guard 2 * parts * parts <= faces.length() - cursor else {
      raise InvalidMesh("Truncated detail cell")
    }
    for z = 0; z < parts; z = z + 1 {
      for x = 0; x < parts; x = x + 1 {
        voxel_charge(budget, limit)
        let a = vec3(
          corner.x + x.to_double() * step,
          0,
          corner.z + z.to_double() * step,
        )
        let b = vec3(a.x, 0, a.z + step)
        let c = vec3(a.x + step, 0, a.z + step)
        let d = vec3(a.x + step, 0, a.z)
        guard data_quad_pair(faces[cursor], faces[cursor + 1], a, b, c, d) else {
          raise InvalidMesh("Detail layout overlaps or leaves a coverage gap")
        }
        cursor = cursor + 2
      }
    }
  }
  guard cursor == faces.length() else {
    raise InvalidMesh("Unexpected extra detail triangles")
  }
}

///|
fn data_surface_height(
  faces : Array[Triangle],
  p : Vec3,
  budget : VoxelBudget,
  limit : Int32,
) -> Vec3 raise NavError {
  for face in faces {
    voxel_charge(budget, limit)
    if xz_weights(face, p).iter().all(w => w >= -1.0e-7) {
      return detail_height(face, p)
    }
  }
  raise InvalidMesh("Portal endpoint is outside its detail surface")
}

///|
fn data_surface_contains(
  faces : Array[Triangle],
  p : Vec3,
  tolerance : Double,
  budget : VoxelBudget,
  limit : Int32,
) -> Bool raise NavError {
  for face in faces {
    voxel_charge(budget, limit)
    if squared_distance(closest_point(face, p), p) <= tolerance * tolerance {
      return true
    }
  }
  false
}
