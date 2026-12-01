///|
test "mesh diagnostics measure topology bounds and world-space area" {
  let report = square().diagnostics()
  assert_eq(report.surface_area, 4)
  assert_eq(report.boundary_edges, 4)
  assert_eq(report.shared_edges, 1)
  assert_eq(report.components, 1)
  assert_eq(report.bounds, Some({ min: v(0, 0, 0), max: v(2, 0, 2), }))
  let empty = @moonnav.build_navmesh([], [], @moonnav.default_config()).diagnostics()
  assert_true(empty.bounds is None)
  assert_eq(empty.surface_area, 0)
}

///|
test "surface area includes the vertical component of slopes" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [@moonnav.triangle(v(0, 0, 0), v(1, 1, 0), v(0, 0, 1))],
    { max_slope_degrees: 60, weld_epsilon: 0.000001, },
  )
  assert_true(
    (mesh.diagnostics().surface_area - 2.0.sqrt() / 2.0).abs() < 0.000000001,
  )
}
