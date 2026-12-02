///|
test "game scene bakes its ramp and replans around a disabled route" {
  let scene = @scenes.scene("game")
  let mesh = @scenes.build(scene, @scenes.default_config())
  let original = mesh.find_path(scene.start, scene.goal, 0.2)
  let rerouted = mesh.find_path_with_options(scene.start, scene.goal, 0.2, {
    ..@nav.default_polygon_query_options(),
    blocked_areas: [2],
  })
  assert_true(original.length > 0 && rerouted.length > 0)
  let polygons = mesh.polygons()
  for index in rerouted.polygon_indices {
    assert_true(polygons[index].area != 2)
  }
  assert_true(
    (rerouted.points[rerouted.points.length() - 1].y - 1.5).abs() < 1.0e-6,
  )
}

///|
test "editor scene imports solids and can save load and project its route" {
  let scene = @scenes.scene("editor")
  assert_true(scene.obj is Some(_))
  let mesh = @scenes.build(scene, @scenes.default_config())
  let report = mesh.diagnostics()
  assert_true(report.polygons > 0 && report.surface_area > 0)
  assert_true(mesh.nearest_point(@nav.vec3(1, 0, 4), 0.1) is None)
  let loaded = @nav.decode_navmesh(mesh.encode())
  assert_eq(
    loaded.find_path(scene.start, scene.goal, 0.2).points,
    mesh.find_path(scene.start, scene.goal, 0.2).points,
  )
}

///|
test "simulation scene marks platform transfer and rejects reverse movement" {
  let scene = @scenes.scene("simulation")
  let mesh = @scenes.build(scene, @scenes.default_config())
  let path = mesh.find_path(scene.start, scene.goal, 0.2)
  assert_eq(path.off_mesh_segments.length(), 1)
  assert_eq(path.step_segments, [])
  let reverse = try {
    ignore(mesh.find_path(scene.goal, scene.start, 0.2))
    false
  } catch {
    @nav.NavError::NoPath => true
    _ => false
  }
  assert_true(reverse)
}
