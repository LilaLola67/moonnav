///|
#derive(Debug, @json.ToJson)
pub(all) struct SceneGeometry {
  vertices : Array[Vec3]
  indices : Array[Int32]
}

///|
/// Parse original OBJ geometry for editor preview without dropping solids.
pub fn read_scene_obj(source : String) -> SceneGeometry raise NavError {
  let (vertices, indices) = parse_obj_geometry(source, 1000000)
  for p in vertices {
    guard valid_point(p) else {
      raise InvalidMesh("Invalid OBJ preview coordinate")
    }
  }
  { vertices, indices, }
}
