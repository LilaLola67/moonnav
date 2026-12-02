///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct DetailConfig {
  sample_distance : Double
  max_error : Double
  max_triangles : Int32
  max_work : Int32
}

///|
pub fn default_detail_config() -> DetailConfig {
  {
    sample_distance: 0.1,
    max_error: 0.025,
    max_triangles: 2000000,
    max_work: 100000000,
  }
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct BakeConfig {
  voxel : VoxelConfig
  regions : RegionConfig
  polygons : PolyConfig
  detail : DetailConfig
}

///|
pub fn default_bake_config() -> BakeConfig {
  {
    voxel: default_voxel_config(),
    regions: default_region_config(),
    polygons: default_poly_config(),
    detail: default_detail_config(),
  }
}

///|
fn detail_height_margin(grid : VoxelGridInfo, max_slope : Double) -> Double {
  grid.climb_voxels.to_double() * grid.cell_height +
  2 * grid.cell_height +
  1.4142135623730951 *
  grid.cell_size *
  @math.tan(max_slope * 3.141592653589793 / 180)
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct AreaBox {
  min : Vec3
  max : Vec3
  area : Int32
}

///|
fn validate_detail_config(
  config : DetailConfig,
  grid : VoxelGridInfo,
) -> Int32 raise NavError {
  guard finite(config.sample_distance) &&
    config.sample_distance >= 0.000001 &&
    config.sample_distance <= 1000000 &&
    finite(config.max_error) &&
    config.max_error >= 0 &&
    config.max_error <= grid.cell_height &&
    config.max_triangles > 0 &&
    config.max_triangles <= 8000000 &&
    config.max_work > 0 &&
    config.max_work <= 1000000000 else {
    raise InvalidConfig("Invalid detail sample, error or budget")
  }
  let parts = @cmp.maximum(
    1.0,
    (grid.cell_size / config.sample_distance).ceil(),
  )
  guard parts <= 16 else {
    raise InvalidConfig("Detail sampling exceeds 16 subdivisions per cell")
  }
  parts.to_int()
}

///|
pub fn PolygonNavMesh::bake_config(self : PolygonNavMesh) -> BakeConfig? {
  self.bake_config
}
