///|
fn query_ring() -> @moonnav.PolygonNavMesh raise @moonnav.NavError {
  let geometry = region_floor(0, 0, 12, 4, 0)
  for t in region_floor(0, 8, 12, 12, 0) {
    geometry.push(t)
  }
  for t in region_floor(0, 4, 4, 8, 0) {
    geometry.push(t)
  }
  for t in region_floor(8, 4, 12, 8, 0) {
    geometry.push(t)
  }
  let compact = @moonnav.VoxelHeightfield::from_triangles(
    geometry,
    voxel_config(),
  ).compact()
  let areas = compact.spans().map(p => if p.z < 4 { 2 } else { 1 })
  compact
  .build_regions({ ..region_config(), merge_region_area: 1000000, }, areas)
  .build_mesh(@moonnav.default_poly_config())
}

///|
test "polygon projection and same face funnel route keep precise endpoints" {
  let mesh = polygon_regions(region_floor(0, 0, 8, 8, 0)).build_mesh(
    @moonnav.default_poly_config(),
  )
  let start = v(2, 0.1, 2)
  let goal = v(6, 0.1, 6)
  let path = mesh.find_path(start, goal, 0.5)
  assert_eq(path.polygon_indices, [0])
  assert_true((path.length - @moonnav.distance(start, goal)).abs() < 1.0e-8)
  assert_eq(path.points[0], start)
  assert_eq(path.points[path.points.length() - 1], goal)
  assert_eq(path.off_mesh_segments, [])
  assert_eq(path.step_segments, [])
  assert_true(mesh.nearest_point(v(2, 10, 2), 1) is None)
  assert_true(mesh.is_reachable(0, 0))
}

///|
test "funnel routes around a hole and every ordinary segment remains in retained polygons" {
  let mesh = query_ring()
  let path = mesh.find_path(v(2, 0, 6), v(10, 0, 6), 0.5)
  assert_true(path.polygon_indices.length() > 1)
  let polygons = mesh.polygons()
  for i = 1; i < path.points.length(); i = i + 1 {
    for sample = 0; sample <= 20; sample = sample + 1 {
      let t = sample.to_double() / 20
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
test "polygon query filters and area costs select an alternative corridor" {
  let mesh = query_ring()
  let costs = Array::make(64, 1.0)
  costs[2] = 100
  let expensive = mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, {
    ..@moonnav.default_polygon_query_options(),
    area_costs: costs,
  })
  let blocked = mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, {
    ..@moonnav.default_polygon_query_options(),
    blocked_areas: [2],
  })
  for path in [expensive, blocked] {
    for index in path.polygon_indices {
      assert_true(mesh.polygons()[index].area != 2)
    }
  }
  assert_true(
    fails(() => {
      mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, {
        ..@moonnav.default_polygon_query_options(),
        blocked_polygons: [blocked.polygon_indices[0]],
      })
    }),
  )
}

///|
test "directed polygon connections preserve the original mesh and mark transfer segments" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(12, 0, 20, 8, 0) {
    geometry.push(t)
  }
  let original = polygon_regions(geometry).build_mesh(
    @moonnav.default_poly_config(),
  )
  let a = v(2, 0.1, 2)
  let b = v(14, 0.1, 2)
  assert_true(fails(() => original.find_path(a, b, 0.1)))
  let mesh = original.with_connections([
    { start: a, end: b, max_snap_distance: 0.1, bidirectional: false, },
  ])
  let path = mesh.find_path(a, b, 0.1)
  assert_eq(path.off_mesh_segments, [0])
  assert_eq(path.points, [a, b])
  assert_eq(path.step_segments, [])
  assert_true(fails(() => mesh.find_path(b, a, 0.1)))
  assert_true(fails(() => original.find_path(a, b, 0.1)))
  let both = original.with_connections([
    { start: a, end: b, max_snap_distance: 0.1, bidirectional: true, },
  ])
  assert_eq(both.find_path(b, a, 0.1).off_mesh_segments, [0])
  assert_true(
    fails(() => {
      mesh.with_connections([
        { start: a, end: a, max_snap_distance: 0.1, bidirectional: false, },
      ])
    }),
  )
}

///|
test "step transitions restore both floor heights and have explicit segment markers" {
  let geometry = region_floor(0, 0, 4, 8, 0)
  for t in region_floor(4, 0, 8, 8, 0.2) {
    geometry.push(t)
  }
  let mesh = polygon_regions(geometry).build_mesh(
    @moonnav.default_poly_config(),
  )
  let path = mesh.find_path(v(2, 0, 4), v(6, 0.2, 4), 0.5)
  assert_true(!path.step_segments.is_empty())
  for i in path.step_segments {
    assert_true((path.points[i].x - path.points[i + 1].x).abs() < 1.0e-6)
    assert_true((path.points[i].z - path.points[i + 1].z).abs() < 1.0e-6)
    assert_true((path.points[i].y - path.points[i + 1].y).abs() <= 0.3)
  }
}

///|
test "polygon query validation and budget errors are distinct from NoPath" {
  let mesh = query_ring()
  for
    options in [
      { ..@moonnav.default_polygon_query_options(), area_costs: [1], },
      {
        ..@moonnav.default_polygon_query_options(),
        area_costs: Array::make(64, 0.0),
      },
      { ..@moonnav.default_polygon_query_options(), blocked_polygons: [-1], },
      { ..@moonnav.default_polygon_query_options(), blocked_areas: [64], },
      { ..@moonnav.default_polygon_query_options(), max_expansions: 0, },
    ] {
    assert_true(
      fails(() => {
        mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, options)
      }),
    )
  }
  for
    options in [
      { ..@moonnav.default_polygon_query_options(), max_expansions: 1, },
      { ..@moonnav.default_polygon_query_options(), max_work: 1, },
    ] {
    let exhausted = try {
      ignore(mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, options))
      false
    } catch {
      @moonnav.NavError::BudgetExceeded => true
      _ => false
    }
    assert_true(exhausted)
  }
  assert_true(fails(() => mesh.nearest_point(v(0, 0, 0), -1)))
  assert_true(fails(() => mesh.is_reachable(-1, 0)))
}

///|
test "A star graph cost matches an independent quadratic Dijkstra implementation" {
  let mesh = query_ring()
  let start = mesh.nearest_point(v(2, 0, 6), 0.5).unwrap().polygon_index
  let goal = mesh.nearest_point(v(10, 0, 6), 0.5).unwrap().polygon_index
  let polygons = mesh.polygons()
  let centers = polygons.map(p => {
    let mut x = 0.0
    let mut y = 0.0
    let mut z = 0.0
    for v in p.vertices {
      x = x + v.x
      y = y + v.y
      z = z + v.z
    }
    let n = p.vertices.length().to_double()
    v(x / n, y / n, z / n)
  })
  for multiplier in [1.0, 3.0, 100.0] {
    let costs = Array::make(64, 1.0)
    costs[2] = multiplier
    let distances = Array::make(polygons.length(), 1.0e300)
    let done = Array::make(polygons.length(), false)
    distances[start] = 0
    for iteration = 0; iteration < polygons.length(); iteration = iteration + 1 {
      let mut selected = -1
      for i = 0; i < polygons.length(); i = i + 1 {
        if !done[i] && (selected < 0 || distances[i] < distances[selected]) {
          selected = i
        }
      }
      if selected < 0 {
        break
      }
      done[selected] = true
      for j in mesh.neighbor_indices(selected) {
        let candidate = distances[selected] +
          @moonnav.distance(centers[selected], centers[j]) *
          (costs[polygons[selected].area] + costs[polygons[j].area]) /
          2
        if candidate < distances[j] {
          distances[j] = candidate
        }
      }
    }
    let result = mesh.find_path_with_options(v(2, 0, 6), v(10, 0, 6), 0.5, {
      ..@moonnav.default_polygon_query_options(),
      area_costs: costs,
    })
    assert_true((result.search_cost - distances[goal]).abs() < 1.0e-8)
  }
}
