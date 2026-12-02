///|
/// A point in a right-handed, Y-up world.
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
pub fn vec3(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z, }
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct Triangle {
  a : Vec3
  b : Vec3
  c : Vec3
}

///|
pub fn triangle(a : Vec3, b : Vec3, c : Vec3) -> Triangle {
  { a, b, c, }
}

///|
/// Surface import settings. Distances use the input mesh's world units.
#derive(Eq, Debug)
pub(all) struct BuildConfig {
  max_slope_degrees : Double
  weld_epsilon : Double
}

///|
pub fn default_config() -> BuildConfig {
  { max_slope_degrees: 45.0, weld_epsilon: 0.000001, }
}

///|
#derive(Eq, Debug)
pub(all) struct BuildStats {
  input_triangles : Int32
  walkable_triangles : Int32
  degenerate_triangles : Int32
  steep_triangles : Int32
}

///|
#derive(Debug)
pub(all) suberror NavError {
  InvalidConfig(String)
  InvalidMesh(String)
  InvalidQuery(String)
  NoPath
  BudgetExceeded
}

///|
#derive(Debug)
priv struct Portal {
  to : Int32
  a : Vec3
  b : Vec3
  off_mesh : Bool
}

///|
/// An owned triangle surface and its shared-edge adjacency.
#derive(Debug)
pub struct NavMesh {
  priv cells : Array[Triangle]
  priv links : Array[Array[Portal]]
  priv stats : BuildStats
  priv components : Array[Int32]
}

///|
#derive(Eq, Debug)
pub(all) struct NearestPoint {
  point : Vec3
  triangle_index : Int32
  distance : Double
}

///|
/// An ordered triangle corridor with a continuous surface-following polyline.
#derive(Debug)
pub(all) struct SurfacePath {
  triangle_indices : Array[Int32]
  points : Array[Vec3]
  length : Double
  off_mesh_segments : Array[Int32]
}

///|
pub fn NavMesh::triangle_count(self : NavMesh) -> Int32 {
  self.cells.length()
}

///|
pub fn NavMesh::stats(self : NavMesh) -> BuildStats {
  self.stats
}

///|
/// Return an independent array; editing it does not change the mesh.
pub fn NavMesh::triangles(self : NavMesh) -> Array[Triangle] {
  self.cells.copy()
}

///|
pub fn NavMesh::neighbor_indices(
  self : NavMesh,
  index : Int32,
) -> Array[Int32] raise NavError {
  guard index >= 0 && index < self.cells.length() else {
    raise InvalidQuery("Triangle index is out of range")
  }
  self.links[index].map(p => p.to)
}
