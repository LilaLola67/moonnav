///|
test "directed transitions join islands and mark unsupported movement" {
  let base = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(2, 0, 0), v(0, 0, 2)),
      @moonnav.triangle(v(3, 0, 0), v(5, 0, 0), v(3, 0, 2)),
    ],
    @moonnav.default_config(),
  )
  let a = v(0.2, 0, 0.2)
  let b = v(3.2, 0, 0.2)
  let mesh = base.with_connections([
    { start: a, end: b, max_snap_distance: 0.01, bidirectional: false, },
  ])
  assert_true(mesh.is_reachable(0, 1))
  assert_true(!mesh.is_reachable(1, 0))
  assert_true(!base.is_reachable(0, 1))
  assert_eq(mesh.component_count(), 1)
  let path = mesh.find_path(a, b, 0.01)
  assert_eq(path.off_mesh_segments, [0])
  assert_eq(path.points, [a, b])
  assert_true(fails(() => mesh.find_path(b, a, 0.01)))
  assert_true(!mesh.has_surface_line(a, b, 0.0000001))
  assert_true(fails(() => mesh.simplify_path(path, 0.0000001)))
  assert_eq(mesh.diagnostics().boundary_edges, 6)
  let both = base.with_connections([
    { start: a, end: b, max_snap_distance: 0.01, bidirectional: true, },
  ])
  assert_eq(both.find_path(b, a, 0.01).off_mesh_segments, [0])
  assert_true(
    fails(() => {
      base.with_connections([
        {
          start: a,
          end: v(99, 0, 0),
          max_snap_distance: 0.01,
          bidirectional: true,
        },
      ])
    }),
  )
}
