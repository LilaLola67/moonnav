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
  assert_eq(empty.components, 0)
  assert_eq(empty.boundary_length, 0.0)
}

///|
test "polygon diagnostics cancel partial portals rather than counting region seams as boundaries" {
  let compact = @moonnav.VoxelHeightfield::from_triangles(
    region_floor(0, 0, 8, 8, 0),
    voxel_config(),
  ).compact()
  let areas = compact
    .spans()
    .map(s => if s.x < 4 { 1 } else if s.z < 4 { 2 } else { 3 })
  let field = compact.build_regions(
    {
      ..region_config(),
      agent_radius: 0.0,
      min_region_area: 0,
      merge_region_area: 0,
    },
    areas,
  )
  let mesh = field.build_mesh(@moonnav.default_poly_config())
  assert_true(mesh.polygon_count() >= 3)
  assert_eq(mesh.diagnostics().components, 1)
  assert_true((mesh.diagnostics().boundary_length - 24.0).abs() < 1.0e-6)
}

///|
test "polygon ground components remain separate after adding off mesh transfers" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(12, 0, 20, 8, 2) {
    geometry.push(t)
  }
  let mesh = @moonnav.bake_triangles(geometry, bake_config(), [])
  let connected = mesh.with_connections([
    {
      start: v(6, 0, 4),
      end: v(14, 2, 4),
      max_snap_distance: 0.1,
      bidirectional: true,
    },
  ])
  assert_eq(connected.diagnostics().components, 2)
  assert_eq(
    connected.diagnostics().boundary_length,
    mesh.diagnostics().boundary_length,
  )
  assert_true((connected.diagnostics().boundary_length - 56.0).abs() < 1.0e-6)
}
