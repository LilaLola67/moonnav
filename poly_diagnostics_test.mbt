///|
test "polygon diagnostics measure detail surface height and area" {
  let mesh = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  )
  let report = mesh.diagnostics()
  assert_eq(report.polygons, mesh.polygon_count())
  assert_eq(report.contours, mesh.contours().length())
  assert_eq(report.detail_triangles, 2)
  assert_eq(report.holes, 0)
  assert_eq(report.directed_portals, 0)
  assert_eq(report.surface_area, -polygon_area(mesh.polygons()[0].vertices))
  match report.bounds {
    Some(bounds) => {
      assert_eq(bounds.min.y, 0.0)
      assert_eq(bounds.max.y, 0.0)
    }
    None => fail("Missing bounds")
  }
}

///|
test "OBJ scene preview preserves all valid solid faces" {
  let geometry = @moonnav.read_scene_obj("v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
  assert_eq(geometry.vertices.length(), 3)
  assert_eq(geometry.indices, [0, 1, 2])
  assert_true(fails(() => @moonnav.read_scene_obj("v NaN 0 0\n")))
  let empty = @moonnav.bake_navmesh([], [], bake_config(), []).diagnostics()
  assert_true(empty.bounds is None)
  assert_eq(empty.surface_area, 0.0)
}
