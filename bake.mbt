///|
/// Build a static scene through voxelization, radius erosion, watershed,
/// convex decomposition and source-geometry detail sampling. Area boxes use
/// compact-span centers, inclusive bounds, with the last matching box winning.
pub fn bake_navmesh(
  vertices : Array[Vec3],
  indices : Array[Int32],
  config : BakeConfig,
  area_boxes : Array[AreaBox],
) -> PolygonNavMesh raise NavError {
  validate_poly_config(config.polygons)
  guard area_boxes.length() <= 4096 else {
    raise InvalidConfig("Too many area boxes")
  }
  for box in area_boxes {
    guard valid_point(box.min) &&
      valid_point(box.max) &&
      box.min.x <= box.max.x &&
      box.min.y <= box.max.y &&
      box.min.z <= box.max.z &&
      box.area >= 0 &&
      box.area <= 63 else {
      raise InvalidConfig("Invalid area box bounds or area ID")
    }
  }
  let voxels = voxelize(vertices, indices, config.voxel)
  ignore(validate_region_config(config.regions, voxels.grid))
  ignore(validate_detail_config(config.detail, voxels.grid))
  let compact = voxels.compact()
  let budget : VoxelBudget = { work: 0, spans: 0, }
  let areas = Array::make(compact.spans.length(), 1)
  for i = 0; i < compact.spans.length(); i = i + 1 {
    voxel_charge(budget, config.regions.max_work)
    let span = compact.spans[i]
    let corner = grid_point(compact.grid, span.x, span.z, span.floor)
    let p = vec3(
      corner.x + compact.grid.cell_size / 2,
      corner.y,
      corner.z + compact.grid.cell_size / 2,
    )
    for box in area_boxes {
      voxel_charge(budget, config.regions.max_work)
      if p.x >= box.min.x &&
        p.x <= box.max.x &&
        p.y >= box.min.y &&
        p.y <= box.max.y &&
        p.z >= box.min.z &&
        p.z <= box.max.z {
        areas[i] = box.area
      }
    }
  }
  let regions = compact.build_regions(config.regions, areas)
  let mesh = regions.build_mesh(config.polygons)
  let detailed = mesh.sample_details(
    vertices,
    indices,
    config.detail,
    config.voxel.max_slope_degrees,
  )
  { ..detailed, bake_config: Some(config), area_boxes: area_boxes.copy(), }
}

///|
pub fn bake_triangles(
  triangles : Array[Triangle],
  config : BakeConfig,
  area_boxes : Array[AreaBox],
) -> PolygonNavMesh raise NavError {
  ignore(validate_voxel_config(config.voxel))
  guard triangles.length() <= config.voxel.max_triangles &&
    triangles.length() <= config.voxel.max_work / 6 else {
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
  bake_navmesh(vertices, indices, config, area_boxes)
}

///|
pub fn bake_obj(
  source : String,
  config : BakeConfig,
  area_boxes : Array[AreaBox],
) -> PolygonNavMesh raise NavError {
  ignore(validate_voxel_config(config.voxel))
  let (vertices, indices) = parse_obj_geometry(
    source,
    config.voxel.max_triangles,
  )
  bake_navmesh(vertices, indices, config, area_boxes)
}
