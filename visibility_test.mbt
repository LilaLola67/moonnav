///|
test "surface line crosses shared edges but rejects holes and unsupported heights" {
  assert_true(
    square().has_surface_line(v(0.2, 0, 0.1), v(0.1, 0, 1.8), 0.0000001),
  )
  assert_true(
    !grid_with_hole().has_surface_line(
      v(0.2, 0, 0.2),
      v(2.8, 0, 2.8),
      0.0000001,
    ),
  )
  assert_true(
    !square().has_surface_line(v(0.2, 1, 0.1), v(1.8, 1, 0.1), 0.0000001),
  )
  assert_true(
    square().has_surface_line(v(0.2, 0, 0.1), v(0.2, 0, 0.1), 0.0000001),
  )
  assert_true(
    fails(() => square().has_surface_line(v(0, 0, 0), v(1, 0, 1), -1)),
  )
}

///|
test "surface line does not connect triangles that touch at a single vertex" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(1, 0, 1)),
      @moonnav.triangle(v(1, 0, 1), v(2, 0, 1), v(2, 0, 2)),
    ],
    @moonnav.default_config(),
  )
  assert_true(!mesh.has_surface_line(v(0.5, 0, 0.5), v(1.5, 0, 1.5), 0.0000001))
}
