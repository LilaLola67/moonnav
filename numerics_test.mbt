///|
test "projection preserves interior points in skinny large triangles" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [@moonnav.triangle(v(0, 0, 0), v(100000000, 0, 0), v(100000000, 0, 1))],
    @moonnav.default_config(),
  )
  let point = v(75000000, 0, 0.25)
  match mesh.nearest_point(v(75000000, 2, 0.25), 3) {
    Some(projected) => {
      assert_eq(projected.point, point)
      assert_eq(projected.distance, 2.0)
    }
    None => fail("Missing projection")
  }
  assert_true(mesh.has_surface_line(point, v(90000000, 0, 0.5), 0.0000001))
}
