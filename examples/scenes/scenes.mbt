///|
#derive(Debug)
pub(all) struct Scene {
  name : String
  triangles : Array[@nav.Triangle]
  obj : String?
  areas : Array[@nav.AreaBox]
  connections : Array[@nav.OffMeshConnection]
  start : @nav.Vec3
  goal : @nav.Vec3
}

///|
pub fn default_config() -> @nav.BakeConfig {
  let base = @nav.default_bake_config()
  {
    ..base,
    voxel: { ..base.voxel, cell_size: 0.25, },
    detail: { ..base.detail, sample_distance: 0.25, },
  }
}

///|
fn floor(
  x0 : Double,
  z0 : Double,
  x1 : Double,
  z1 : Double,
  y : Double,
) -> Array[@nav.Triangle] {
  [
    @nav.triangle(
      @nav.vec3(x0, y, z0),
      @nav.vec3(x0, y, z1),
      @nav.vec3(x1, y, z1),
    ),
    @nav.triangle(
      @nav.vec3(x0, y, z0),
      @nav.vec3(x1, y, z1),
      @nav.vec3(x1, y, z0),
    ),
  ]
}

///|
pub fn obj_triangles(
  source : String,
) -> Array[@nav.Triangle] raise @nav.NavError {
  let geometry = @nav.read_scene_obj(source)
  let result : Array[@nav.Triangle] = []
  for i = 0; i < geometry.indices.length(); i = i + 3 {
    result.push(
      @nav.triangle(
        geometry.vertices[geometry.indices[i]],
        geometry.vertices[geometry.indices[i + 1]],
        geometry.vertices[geometry.indices[i + 2]],
      ),
    )
  }
  result
}

///|
pub fn scene(name : String) -> Scene raise @nav.NavError {
  match name {
    "game" => {
      let geometry = floor(0, 0, 12, 4, 0)
      for t in floor(0, 8, 12, 12, 0) {
        geometry.push(t)
      }
      for t in floor(0, 4, 4, 8, 0) {
        geometry.push(t)
      }
      for t in floor(8, 4, 12, 8, 0) {
        geometry.push(t)
      }
      geometry.push(
        @nav.triangle(
          @nav.vec3(12, 0, 0),
          @nav.vec3(12, 0, 4),
          @nav.vec3(20, 2, 4),
        ),
      )
      geometry.push(
        @nav.triangle(
          @nav.vec3(12, 0, 0),
          @nav.vec3(20, 2, 4),
          @nav.vec3(20, 2, 0),
        ),
      )
      {
        name,
        triangles: geometry,
        obj: None,
        areas: [{ min: @nav.vec3(4, -1, 0), max: @nav.vec3(8, 1, 4), area: 2, }],
        connections: [],
        start: @nav.vec3(2, 0, 6),
        goal: @nav.vec3(18, 1.5, 2),
      }
    }
    "editor" => {
      let source = "v 0 0 0\nv 0 0 8\nv 8 0 8\nv 8 0 0\nv 0 1.4 0\nv 0 1.4 8\nv 4 1.4 8\nv 4 1.4 0\nf 1 2 3\nf 1 3 4\nf 5 7 6\nf 5 8 7\n"
      {
        name,
        triangles: obj_triangles(source),
        obj: Some(source),
        areas: [],
        connections: [],
        start: @nav.vec3(5, 0, 2),
        goal: @nav.vec3(7, 0, 6),
      }
    }
    "simulation" => {
      let geometry = floor(0, 0, 8, 8, 0)
      for t in floor(12, 0, 20, 8, 2) {
        geometry.push(t)
      }
      {
        name,
        triangles: geometry,
        obj: None,
        areas: [],
        connections: [
          {
            start: @nav.vec3(6, 0, 4),
            end: @nav.vec3(14, 2, 4),
            max_snap_distance: 0.5,
            bidirectional: false,
          },
        ],
        start: @nav.vec3(2, 0, 4),
        goal: @nav.vec3(18, 2, 4),
      }
    }
    _ => raise @nav.NavError::InvalidQuery("Unknown example scene")
  }
}

///|
pub fn build(
  scene : Scene,
  config : @nav.BakeConfig,
) -> @nav.PolygonNavMesh raise @nav.NavError {
  let mesh = match scene.obj {
    Some(source) => @nav.bake_obj(source, config, scene.areas)
    None => @nav.bake_triangles(scene.triangles, config, scene.areas)
  }
  mesh.with_connections(scene.connections)
}
