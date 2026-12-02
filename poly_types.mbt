///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct PolyConfig {
  contour_max_error : Double
  max_vertices_per_polygon : Int32
  max_polygons : Int32
  max_work : Int32
}

///|
pub fn default_poly_config() -> PolyConfig {
  {
    contour_max_error: 0.05,
    max_vertices_per_polygon: 6,
    max_polygons: 1000000,
    max_work: 100000000,
  }
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct NavContour {
  vertices : Array[Vec3]
  region : Int32
  area : Int32
  hole : Bool
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct NavPolygon {
  vertices : Array[Vec3]
  region : Int32
  area : Int32
  span_indices : Array[Int32]
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
priv struct PolyPortal {
  to : Int32
  a : Vec3
  b : Vec3
  landing_a : Vec3
  landing_b : Vec3
  off_mesh : Bool
}

///|
#derive(Debug)
pub struct PolygonNavMesh {
  priv bake_config : BakeConfig?
  priv area_boxes : Array[AreaBox]
  priv field : RegionField
  priv config : PolyConfig
  priv polygons : Array[NavPolygon]
  priv links : Array[Array[PolyPortal]]
  priv contours : Array[NavContour]
  priv details : Array[Array[Triangle]]
}

///|
pub fn PolygonNavMesh::polygon_count(self : PolygonNavMesh) -> Int32 {
  self.polygons.length()
}

///|
pub fn PolygonNavMesh::info(self : PolygonNavMesh) -> VoxelGridInfo {
  self.field.compact.grid
}

///|
pub fn PolygonNavMesh::config(self : PolygonNavMesh) -> PolyConfig {
  self.config
}

///|
pub fn PolygonNavMesh::polygons(self : PolygonNavMesh) -> Array[NavPolygon] {
  self.polygons.map(p => {
    ..p,
    vertices: p.vertices.copy(),
    span_indices: p.span_indices.copy(),
  })
}

///|
pub fn PolygonNavMesh::contours(self : PolygonNavMesh) -> Array[NavContour] {
  self.contours.map(c => { ..c, vertices: c.vertices.copy(), })
}

///|
pub fn PolygonNavMesh::detail_triangles(
  self : PolygonNavMesh,
  index : Int32,
) -> Array[Triangle] raise NavError {
  guard index >= 0 && index < self.polygons.length() else {
    raise InvalidQuery("Polygon index is out of range")
  }
  self.details[index].copy()
}

///|
pub fn PolygonNavMesh::neighbor_indices(
  self : PolygonNavMesh,
  index : Int32,
) -> Array[Int32] raise NavError {
  guard index >= 0 && index < self.polygons.length() else {
    raise InvalidQuery("Polygon index is out of range")
  }
  let result : Array[Int32] = []
  for portal in self.links[index] {
    if !result.contains(portal.to) {
      result.push(portal.to)
    }
  }
  result
}

///|
fn validate_poly_config(config : PolyConfig) -> Unit raise NavError {
  guard finite(config.contour_max_error) &&
    config.contour_max_error >= 0 &&
    config.contour_max_error <= 1000 &&
    config.max_vertices_per_polygon >= 4 &&
    config.max_vertices_per_polygon <= 12 &&
    config.max_polygons > 0 &&
    config.max_polygons <= 1000000 &&
    config.max_work > 0 &&
    config.max_work <= 1000000000 else {
    raise InvalidConfig("Invalid contour, polygon or work limit")
  }
}

///|
fn grid_point(
  grid : VoxelGridInfo,
  x : Int32,
  z : Int32,
  floor : Int32,
) -> Vec3 {
  vec3(
    grid.origin.x + x.to_double() * grid.cell_size,
    grid.origin.y + floor.to_double() * grid.cell_height,
    grid.origin.z + z.to_double() * grid.cell_size,
  )
}
