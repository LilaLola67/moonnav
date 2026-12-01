///|
fn floor() -> @nav.NavMesh raise {
  let triangles : Array[@nav.Triangle] = []
  for x = 0; x < 3; x = x + 1 {
    for z = 0; z < 3; z = z + 1 {
      if x == 1 && z == 1 {
        continue
      }
      let a = @nav.vec3(x.to_double(), 0, z.to_double())
      let b = @nav.vec3(x.to_double() + 1, 0, z.to_double())
      let c = @nav.vec3(x.to_double() + 1, 0, z.to_double() + 1)
      let d = @nav.vec3(x.to_double(), 0, z.to_double() + 1)
      triangles.push(@nav.triangle(a, b, c))
      triangles.push(@nav.triangle(a, c, d))
    }
  }
  @nav.NavMesh::from_triangles(triangles, @nav.default_config())
}

///|
fn scenarios() -> Unit raise {
  let mesh = floor()
  let start = @nav.vec3(0.2, 0, 0.2)
  let goal = @nav.vec3(2.8, 0, 2.8)
  let raw = mesh.find_path(start, goal, 0.01)
  let blocked = raw.triangle_indices[2]
  let rerouted = mesh.find_path_with_options(start, goal, 0.01, {
    blocked_triangles: [blocked],
    traversal_costs: [],
  })
  assert_true(!rerouted.triangle_indices.contains(blocked))
  let smooth = mesh.simplify_path(rerouted, 0.0000001)
  assert_true(smooth.length <= rerouted.length)
  assert_true(smooth.points.length() > 2)
  println("Game: rerouted around a closed triangle and the central hole")
  println("Waypoints: \{rerouted.points.length()} -> \{smooth.points.length()}")

  let imported = @nav.import_obj(
    "v 0 0 0\nv 2 0 0\nv 2 0 2\nv 0 0 2\nf 1 2 3\nf 1 3 4\n",
    @nav.default_config(),
  )
  let report = imported.diagnostics()
  assert_eq(report.surface_area, 4.0)
  assert_eq(report.boundary_edges, 4)
  assert_eq(report.components, 1)
  let cursor = imported.nearest_point(@nav.vec3(0.5, 2, 0.5), 3)
  assert_true(cursor is Some(_))
  println(
    "Editor: imported OBJ, area=\{report.surface_area}, boundary=\{report.boundary_edges}",
  )

  let islands = @nav.NavMesh::from_triangles(
    [
      @nav.triangle(@nav.vec3(0, 0, 0), @nav.vec3(2, 0, 0), @nav.vec3(0, 0, 2)),
      @nav.triangle(@nav.vec3(3, 1, 0), @nav.vec3(5, 1, 0), @nav.vec3(3, 1, 2)),
    ],
    @nav.default_config(),
  )
  let a = @nav.vec3(0.2, 0, 0.2)
  let b = @nav.vec3(3.2, 1, 0.2)
  let connected = islands.with_connections([
    { start: a, end: b, max_snap_distance: 0.01, bidirectional: false, },
  ])
  let transition = connected.find_path(a, b, 0.01)
  assert_eq(transition.off_mesh_segments, [0])
  let reverse_rejected = try {
    ignore(connected.find_path(b, a, 0.01))
    false
  } catch {
    @nav.NavError::NoPath => true
    _ => false
  }
  assert_true(reverse_rejected)
  println(
    "Simulation: marked one-way platform transition; reverse route rejected",
  )
}

///|
fn main {
  scenarios() catch {
    _ => abort("Application scenario failed")
  }
}
