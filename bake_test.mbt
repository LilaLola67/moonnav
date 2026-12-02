///|
fn bake_config() -> @moonnav.BakeConfig {
  {
    ..@moonnav.default_bake_config(),
    voxel: { ..@moonnav.default_voxel_config(), cell_size: 0.25, },
    regions: {
      ..@moonnav.default_region_config(),
      agent_radius: 0.25,
      min_region_area: 0,
    },
    detail: { ..@moonnav.default_detail_config(), sample_distance: 0.25, },
  }
}

///|
test "complete bake restores original flat height rather than voxel surface thickness" {
  let mesh = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  )
  assert_eq(mesh.polygon_count(), 1)
  assert_true(mesh.bake_config() is Some(_))
  assert_true(mesh.nearest_point(v(2, 0, 2), 0.001) is Some(_))
  for t in mesh.detail_triangles(0) {
    assert_eq(t.a.y, 0.0)
    assert_eq(t.b.y, 0.0)
    assert_eq(t.c.y, 0.0)
  }
  let path = mesh.find_path(v(2, 0, 2), v(6, 0, 6), 0.01)
  assert_true(
    (path.length - @moonnav.distance(v(2, 0, 2), v(6, 0, 6))).abs() < 1.0e-6,
  )
}

///|
test "source detail restores continuous thirty degree ramp heights along funnel segments" {
  let slope = 0.5773502691896257
  let geometry = [
    @moonnav.triangle(v(0, 0, 0), v(0, 0, 8), v(8, 8 * slope, 8)),
    @moonnav.triangle(v(0, 0, 0), v(8, 8 * slope, 8), v(8, 8 * slope, 0)),
  ]
  let mesh = @moonnav.bake_triangles(geometry, bake_config(), [])
  let path = mesh.find_path(v(1.5, 1.5 * slope, 4), v(6.5, 6.5 * slope, 4), 0.1)
  assert_true(path.polygon_indices.length() > 1)
  assert_eq(path.step_segments, [])
  for p in path.points {
    assert_true((p.y - p.x * slope).abs() < 1.0e-6)
  }
  assert_true(
    (path.length -
    @moonnav.distance(path.points[0], path.points[path.points.length() - 1])).abs() <
    1.0e-5,
  )
}

///|
test "source detail preserves discrete stair heights and explicit climb markers" {
  let geometry = region_floor(0, 0, 4, 8, 0)
  for t in region_floor(4, 0, 8, 8, 0.2) {
    geometry.push(t)
  }
  let mesh = @moonnav.bake_triangles(geometry, bake_config(), [])
  let path = mesh.find_path(v(2, 0, 4), v(6, 0.2, 4), 0.1)
  assert_true(!path.step_segments.is_empty())
  for p in path.points {
    assert_true(p.y.abs() < 1.0e-6 || (p.y - 0.2).abs() < 1.0e-6)
  }
  for i in path.step_segments {
    assert_true((path.points[i + 1].y - path.points[i].y).abs() <= 0.3)
  }
}

///|
test "complete room bake rejects low ceilings and responds to changed height" {
  for roof in [1.4, 2.4] {
    let geometry = region_floor(0, 0, 8, 8, 0)
    for t in region_floor(0, 0, 8, 8, roof) {
      geometry.push(@moonnav.triangle(t.a, t.c, t.b))
    }
    let tall = @moonnav.bake_triangles(geometry, bake_config(), [])
    assert_eq(tall.polygon_count() > 0, roof > 1.8)
    let short = @moonnav.bake_triangles(
      geometry,
      { ..bake_config(), voxel: { ..bake_config().voxel, agent_height: 1.0, }, },
      [],
    )
    assert_true(short.polygon_count() > 0)
    assert_true(short.nearest_point(v(2, 0, 2), 0.01) is Some(_))
  }
}

///|
test "complete narrow corridor bake depends on radius rather than a query-only rule" {
  let geometry = region_floor(0, 0, 4, 0.4, 0)
  let config = {
    ..bake_config(),
    voxel: { ..bake_config().voxel, cell_size: 0.05, },
    regions: { ..bake_config().regions, agent_radius: 0.3, },
    detail: { ..bake_config().detail, sample_distance: 0.05, },
  }
  assert_eq(@moonnav.bake_triangles(geometry, config, []).polygon_count(), 0)
  let smaller = @moonnav.bake_triangles(
    geometry,
    { ..config, regions: { ..config.regions, agent_radius: 0.05, }, },
    [],
  )
  assert_true(smaller.polygon_count() > 0)
}

///|
test "bake area boxes label retained polygons and preserve query filtering" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  let mesh = @moonnav.bake_triangles(geometry, bake_config(), [
    { min: v(4, -1, 0), max: v(8, 1, 8), area: 2, },
  ])
  assert_true(mesh.polygons().iter().any(p => p.area == 1))
  assert_true(mesh.polygons().iter().any(p => p.area == 2))
  assert_true(
    fails(() => {
      mesh.find_path_with_options(v(2, 0, 4), v(6, 0, 4), 0.1, {
        ..@moonnav.default_polygon_query_options(),
        blocked_areas: [2],
      })
    }),
  )
  assert_true(mesh.find_path(v(2, 0, 4), v(6, 0, 4), 0.1).length > 0)
}

///|
test "OBJ scene bake shares the complete source sampling pipeline" {
  let obj = "v 0 0 0\nv 0 0 8\nv 8 0 8\nv 8 0 0\nf 1 2 3\nf 1 3 4\n"
  let mesh = @moonnav.bake_obj(obj, bake_config(), [])
  assert_eq(mesh.polygon_count(), 1)
  assert_true(mesh.find_path(v(2, 0, 2), v(6, 0, 6), 0.01).length > 0)
}

///|
test "detail sampling subdivides a crease within a cell to satisfy configured height error" {
  let geometry = region_floor(0, 0, 3.3, 8, 0)
  for
    t in [
      @moonnav.triangle(v(3.3, 0, 0), v(3.3, 0, 8), v(8, 0.94, 8)),
      @moonnav.triangle(v(3.3, 0, 0), v(8, 0.94, 8), v(8, 0.94, 0)),
    ] {
    geometry.push(t)
  }
  let config = {
    ..bake_config(),
    voxel: {
      ..bake_config().voxel,
      cell_size: 1,
      cell_height: 0.1,
      max_climb: 0.5,
    },
    regions: { ..bake_config().regions, agent_radius: 0, },
    detail: { ..bake_config().detail, sample_distance: 1, max_error: 0.01, },
  }
  let mesh = @moonnav.bake_triangles(geometry, config, [])
  let mut refined = false
  for i = 0; i < mesh.polygon_count(); i = i + 1 {
    if mesh.detail_triangles(i).length() > 2 {
      refined = true
    }
  }
  assert_true(refined)
  let path = mesh.find_path(v(2, 0, 4), v(6, 0.54, 4), 0.1)
  for i = 1; i < path.points.length(); i = i + 1 {
    for sample = 0; sample <= 8; sample = sample + 1 {
      let t = sample.to_double() / 8
      let a = path.points[i - 1]
      let b = path.points[i]
      let x = a.x + (b.x - a.x) * t
      let y = a.y + (b.y - a.y) * t
      let expected = if x < 3.3 { 0.0 } else { (x - 3.3) * 0.2 }
      assert_true((y - expected).abs() <= 0.011)
    }
  }
}

///|
test "bake rejects invalid detail and area parameters and reports sampling resource exhaustion" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for
    detail in [
      { ..bake_config().detail, sample_distance: 0, },
      { ..bake_config().detail, sample_distance: 0.000001, },
      { ..bake_config().detail, max_error: 1, },
      { ..bake_config().detail, max_triangles: 0, },
    ] {
    assert_true(
      fails(() => {
        @moonnav.bake_triangles(geometry, { ..bake_config(), detail, }, [])
      }),
    )
  }
  assert_true(
    fails(() => {
      @moonnav.bake_triangles(geometry, bake_config(), [
        { min: v(2, 0, 0), max: v(1, 1, 1), area: 1, },
      ])
    }),
  )
  let exhausted = try {
    ignore(
      @moonnav.bake_triangles(
        geometry,
        {
          ..bake_config(),
          detail: { ..bake_config().detail, max_triangles: 1, },
        },
        [],
      ),
    )
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    _ => false
  }
  assert_true(exhausted)
}

///|
test "funnel crosses a zigzag corridor in order without cutting outside the baked surface" {
  let geometry = region_floor(0, 0, 20, 4, 0)
  for t in region_floor(16, 4, 20, 12, 0) {
    geometry.push(t)
  }
  for t in region_floor(0, 12, 20, 16, 0) {
    geometry.push(t)
  }
  for t in region_floor(0, 16, 4, 24, 0) {
    geometry.push(t)
  }
  for t in region_floor(0, 24, 20, 28, 0) {
    geometry.push(t)
  }
  let config = {
    ..bake_config(),
    voxel: { ..bake_config().voxel, cell_size: 0.5, },
    regions: { ..bake_config().regions, agent_radius: 0.5, },
    detail: { ..bake_config().detail, sample_distance: 0.5, },
  }
  let mesh = @moonnav.bake_triangles(geometry, config, [])
  let path = mesh.find_path(v(2, 0, 2), v(18, 0, 26), 0.1)
  assert_true(path.length > 60)
  let polygons = mesh.polygons()
  for i = 1; i < path.points.length(); i = i + 1 {
    for sample = 0; sample <= 30; sample = sample + 1 {
      let t = sample.to_double() / 30
      let a = path.points[i - 1]
      let b = path.points[i]
      let x = a.x + (b.x - a.x) * t
      let z = a.z + (b.z - a.z) * t
      assert_true(
        polygons
        .iter()
        .any(p => {
          x >= p.vertices[0].x - 1.0e-6 &&
          x <= p.vertices[2].x + 1.0e-6 &&
          z >= p.vertices[0].z - 1.0e-6 &&
          z <= p.vertices[2].z + 1.0e-6
        }),
      )
    }
  }
}

///|
test "promoted low obstacles keep their physical top instead of sampling the floor below" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(0, 0, 8, 8, 0.2) {
    geometry.push(@moonnav.triangle(t.a, t.c, t.b))
  }
  let mesh = @moonnav.bake_triangles(geometry, bake_config(), [])
  let path = mesh.find_path(v(2, 0.2, 2), v(6, 0.2, 6), 0.01)
  for p in path.points {
    assert_true((p.y - 0.2).abs() < 1.0e-7)
  }
  assert_true(fails(() => mesh.find_path(v(2, 0, 2), v(6, 0, 6), 0.01)))
  let downward = region_floor(0, 0, 8, 8, 0.2).map(t => {
    @moonnav.triangle(t.a, t.c, t.b)
  })
  assert_eq(
    @moonnav.bake_triangles(downward, bake_config(), []).polygon_count(),
    0,
  )
}

///|
test "low steep obstacle promotion does not lower the path into occupied geometry" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  geometry.push(@moonnav.triangle(v(0, 0, 0), v(0, 0, 8), v(8, 0.2, 8)))
  geometry.push(@moonnav.triangle(v(0, 0, 0), v(8, 0.2, 8), v(8, 0.2, 0)))
  let config = {
    ..bake_config(),
    voxel: { ..bake_config().voxel, max_slope_degrees: 0, },
  }
  let mesh = @moonnav.bake_triangles(geometry, config, [])
  let path = mesh.find_path(v(2, 0.05, 4), v(6, 0.15, 4), 0.01)
  for p in path.points {
    assert_true(p.y >= p.x * 0.025 - 1.0e-7)
  }
}
