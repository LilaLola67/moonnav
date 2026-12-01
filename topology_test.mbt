///|
test "components distinguish disconnected islands and preserve connected triangles" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(1, 0, 0), v(1, 0, 1), v(0, 0, 1)),
      @moonnav.triangle(v(5, 0, 0), v(6, 0, 0), v(5, 0, 1)),
    ],
    @moonnav.default_config(),
  )
  assert_eq(mesh.component_count(), 2)
  assert_true(mesh.is_reachable(0, 1))
  assert_true(!mesh.is_reachable(0, 2))
  assert_true(fails(() => mesh.component_id(3)))
  assert_eq(
    @moonnav.build_navmesh([], [], @moonnav.default_config()).component_count(),
    0,
  )
}
