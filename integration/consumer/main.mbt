///|
fn consume() -> Unit raise {
  let mesh = @nav.bake_navmesh(
    [
      @nav.vec3(0, 0, 0),
      @nav.vec3(0, 0, 8),
      @nav.vec3(8, 0, 8),
      @nav.vec3(8, 0, 0),
      @nav.vec3(12, 2, 0),
      @nav.vec3(12, 2, 8),
      @nav.vec3(20, 2, 8),
      @nav.vec3(20, 2, 0),
    ],
    [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7],
    @nav.default_bake_config(),
    [],
  ).with_connections([
    {
      start: @nav.vec3(6, 0, 4),
      end: @nav.vec3(14, 2, 4),
      max_snap_distance: 0.1,
      bidirectional: false,
    },
  ])
  let restored = @nav.decode_navmesh(mesh.encode())
  let start = @nav.vec3(2, 0, 4)
  let goal = @nav.vec3(18, 2, 4)
  let path = restored.find_path(start, goal, 0.1)
  assert_eq(path.off_mesh_segments.length(), 1)
  assert_true(path.length > 16)
  assert_true(restored.diagnostics().polygons >= 2)
  assert_eq(path.points, mesh.find_path(start, goal, 0.1).points)
  let reverse = try {
    ignore(restored.find_path(goal, start, 0.1))
    false
  } catch {
    @nav.NavError::NoPath => true
    error => raise error
  }
  assert_true(reverse)
  println("Consumer passed baking, data roundtrip, query and directed transfer")
}

///|
fn main {
  consume() catch {
    error => abort("Consumer failed: \{error}")
  }
}
