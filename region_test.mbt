///|
fn region_floor(
  x0 : Double,
  z0 : Double,
  x1 : Double,
  z1 : Double,
  y : Double,
) -> Array[@moonnav.Triangle] {
  [
    @moonnav.triangle(v(x0, y, z0), v(x0, y, z1), v(x1, y, z1)),
    @moonnav.triangle(v(x0, y, z0), v(x1, y, z1), v(x1, y, z0)),
  ]
}

///|
fn region_config() -> @moonnav.RegionConfig {
  {
    ..@moonnav.default_region_config(),
    agent_radius: 0,
    min_region_area: 0,
    merge_region_area: 0,
  }
}

///|
fn region_square() -> @moonnav.CompactHeightfield raise @moonnav.NavError {
  @moonnav.VoxelHeightfield::from_triangles(
    region_floor(0, 0, 8, 8, 0),
    voxel_config(),
  ).compact()
}

///|
test "chamfer distance measures cardinal clearance and watershed floods flat plateaus" {
  let compact = region_square()
  let regions = compact.build_regions(region_config(), [])
  assert_eq(regions.stats().regions, 1)
  let spans = regions.spans()
  let distances = regions.distance_field()
  for i = 0; i < spans.length(); i = i + 1 {
    let p = spans[i]
    let dx = if p.x < 4 { p.x - 1 } else { 6 - p.x }
    let dz = if p.z < 4 { p.z - 1 } else { 6 - p.z }
    assert_eq(distances[i], 2 * (if dx < dz { dx } else { dz }))
    assert_eq(regions.region_ids()[i], 1)
  }
  assert_eq(compact.span_count(), 36)
}

///|
test "radius erosion removes boundary rings without changing the compact source" {
  let compact = region_square()
  let regions = compact.build_regions(
    { ..region_config(), agent_radius: 1.0, },
    [],
  )
  assert_eq(regions.stats().eroded_spans, 20)
  assert_eq(regions.region_ids().filter(id => id > 0).length(), 16)
  assert_eq(compact.span_count(), 36)
  let labels = regions.region_ids()
  labels.clear()
  assert_eq(regions.region_ids().length(), 36)
  let blocked = compact.build_regions(
    { ..region_config(), agent_radius: 3.0, },
    [],
  )
  assert_eq(blocked.stats().regions, 0)
}

///|
test "narrow and wide corridors respond to actual radius and resolution" {
  for width in [0.4, 1.2] {
    let compact = @moonnav.VoxelHeightfield::from_triangles(
      region_floor(0, 0, 4, width, 0),
      { ..voxel_config(), cell_size: 0.05, },
    ).compact()
    let big = compact.build_regions({ ..region_config(), agent_radius: 0.3, }, [])
    assert_eq(big.stats().regions > 0, width > 0.6)
    let small = compact.build_regions(
      { ..region_config(), agent_radius: 0.05, },
      [],
    )
    assert_true(small.stats().regions > 0)
  }
}

///|
test "stacked floors do not leak distance or region labels between layers" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(0, 0, 8, 8, 3) {
    geometry.push(t)
  }
  let field = @moonnav.VoxelHeightfield::from_triangles(
      geometry,
      voxel_config(),
    )
    .compact()
    .build_regions({ ..region_config(), agent_radius: 1, }, [])
  assert_eq(field.stats().regions, 2)
  let spans = field.spans()
  let labels = field.region_ids()
  for i = 0; i < spans.length(); i = i + 1 {
    for j in field.neighbor_indices(i) {
      assert_eq(spans[i].floor, spans[j].floor)
    }
    for j = i + 1; j < spans.length(); j = j + 1 {
      if spans[i].x == spans[j].x &&
        spans[i].z == spans[j].z &&
        labels[i] > 0 &&
        labels[j] > 0 {
        assert_true(labels[i] != labels[j])
      }
    }
  }
}

///|
test "area boundaries survive watershed merging and disabled spans break adjacency" {
  let compact = region_square()
  let areas = compact.spans().map(p => if p.x < 4 { 1 } else { 2 })
  let field = compact.build_regions(
    { ..region_config(), merge_region_area: 1000, },
    areas,
  )
  assert_eq(field.stats().regions, 2)
  let ids = field.region_ids()
  let seen : Map[Int32, Int32] = Map([])
  for i = 0; i < ids.length(); i = i + 1 {
    match seen.get(ids[i]) {
      Some(area) => assert_eq(area, areas[i])
      None => seen.set(ids[i], areas[i])
    }
  }
  let blocked = compact.spans().map(p => if p.x == 3 { 0 } else { 1 })
  let divided = compact.build_regions(region_config(), blocked)
  assert_eq(divided.stats().regions, 2)
  let labels = divided.region_ids()
  for i = 0; i < labels.length(); i = i + 1 {
    if blocked[i] == 0 {
      assert_eq(labels[i], 0)
      assert_eq(divided.neighbor_indices(i), [])
    }
  }
}

///|
test "watershed separates room peaks and merges adjacent small basins" {
  let triangles = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(12, 0, 20, 8, 0) {
    triangles.push(t)
  }
  for t in region_floor(8, 2, 12, 6, 0) {
    triangles.push(t)
  }
  let compact = @moonnav.VoxelHeightfield::from_triangles(
    triangles,
    voxel_config(),
  ).compact()
  let separate = compact.build_regions(region_config(), [])
  assert_true(separate.stats().regions >= 2)
  let merged = compact.build_regions(
    { ..region_config(), merge_region_area: 1000, },
    [],
  )
  assert_eq(merged.stats().regions, 1)
  assert_eq(
    merged.region_ids().filter(id => id > 0).length(),
    separate.region_ids().filter(id => id > 0).length(),
  )
}

///|
test "small disconnected islands are removed independently of large connected surfaces" {
  let triangles = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(12, 0, 16, 4, 0) {
    triangles.push(t)
  }
  let field = @moonnav.VoxelHeightfield::from_triangles(
      triangles,
      voxel_config(),
    )
    .compact()
    .build_regions({ ..region_config(), min_region_area: 10, }, [])
  assert_eq(field.stats().regions, 1)
  assert_true(field.stats().removed_island_spans > 0)
  let spans = field.spans()
  let labels = field.region_ids()
  for i = 0; i < spans.length(); i = i + 1 {
    if spans[i].x >= 12 {
      assert_eq(labels[i], 0)
    }
  }
}

///|
test "region validation and budgets reject errors before exposing partial results" {
  let compact = region_square()
  for
    config in [
      { ..region_config(), agent_radius: -1, },
      { ..region_config(), agent_radius: 1.0 / 0.0, },
      { ..region_config(), agent_radius: 1000000, },
      { ..region_config(), min_region_area: -1, },
      { ..region_config(), merge_region_area: -1, },
      { ..region_config(), max_regions: 0, },
      { ..region_config(), max_work: 0, },
    ] {
    assert_true(fails(() => compact.build_regions(config, [])))
  }
  assert_true(fails(() => compact.build_regions(region_config(), [1])))
  assert_true(
    fails(() => compact.build_regions(region_config(), Array::make(36, 64))),
  )
  let exhausted = try {
    ignore(compact.build_regions({ ..region_config(), max_work: 36, }, []))
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    _ => false
  }
  assert_true(exhausted)
  assert_eq(compact.span_count(), 36)
}

///|
test "region output is deterministic and empty fields remain valid" {
  let compact = region_square()
  let a = compact.build_regions(region_config(), [])
  let b = compact.build_regions(region_config(), [])
  assert_eq(a.region_ids(), b.region_ids())
  assert_eq(a.distance_field(), b.distance_field())
  assert_true(fails(() => a.neighbor_indices(-1)))
  let empty = @moonnav.voxelize([], [], voxel_config())
    .compact()
    .build_regions(region_config(), [])
  assert_eq(empty.stats().regions, 0)
  assert_eq(empty.region_ids(), [])
}
