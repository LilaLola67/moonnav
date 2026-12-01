///|
fn polygon_regions(
  geometry : Array[@moonnav.Triangle],
) -> @moonnav.RegionField raise @moonnav.NavError {
  @moonnav.VoxelHeightfield::from_triangles(geometry, voxel_config())
  .compact()
  .build_regions({ ..region_config(), merge_region_area: 1000000, }, [])
}

///|
fn polygon_area(vertices : Array[@moonnav.Vec3]) -> Double {
  let mut area = 0.0
  for i = 0; i < vertices.length(); i = i + 1 {
    let a = vertices[i]
    let b = vertices[(i + 1) % vertices.length()]
    area = area + a.x * b.z - b.x * a.z
  }
  area / 2
}

///|
test "flat region becomes one convex quad and a simplified four vertex contour" {
  let field = polygon_regions(region_floor(0, 0, 8, 8, 0))
  let mesh = field.build_mesh(@moonnav.default_poly_config())
  assert_eq(mesh.polygon_count(), 1)
  assert_eq(mesh.polygons()[0].vertices.length(), 4)
  assert_eq(polygon_area(mesh.polygons()[0].vertices), -36.0)
  assert_eq(mesh.contours().length(), 1)
  assert_eq(mesh.contours()[0].vertices.length(), 4)
  assert_true(!mesh.contours()[0].hole)
  assert_eq(mesh.neighbor_indices(0), [])
  assert_eq(mesh.detail_triangles(0).length(), 2)
}

///|
test "hole contours and convex cell decomposition preserve exact retained area" {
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
  let field = polygon_regions(geometry)
  let mesh = field.build_mesh(@moonnav.default_poly_config())
  assert_true(mesh.contours().iter().any(c => c.hole))
  assert_true(mesh.contours().iter().any(c => !c.hole))
  let active = field.region_ids().filter(id => id > 0).length()
  let mut area = 0.0
  let mut outline = 0.0
  let owned : Map[Int32, Bool] = Map([])
  for contour in mesh.contours() {
    let signed = polygon_area(contour.vertices)
    assert_eq(signed > 0, contour.hole)
    outline = outline - signed
  }
  for p in mesh.polygons() {
    let a = polygon_area(p.vertices)
    assert_true(a < 0)
    area = area - a
    assert_eq(-a, p.span_indices.length().to_double())
    for i in p.span_indices {
      assert_true(owned.get(i) is None)
      owned.set(i, true)
    }
  }
  assert_eq(area, active.to_double())
  assert_eq(outline, area)
  assert_eq(owned.length(), active)
}

///|
test "partial shared boundaries keep T junction polygons connected" {
  let compact = region_square()
  let areas = compact
    .spans()
    .map(p => if p.x < 3 { 1 } else if p.z < 4 { 2 } else { 3 })
  let field = compact.build_regions(
    { ..region_config(), merge_region_area: 1000, },
    areas,
  )
  let mesh = field.build_mesh(@moonnav.default_poly_config())
  assert_eq(mesh.polygon_count(), 3)
  for i = 0; i < 3; i = i + 1 {
    assert_eq(mesh.neighbor_indices(i).length(), 2)
    for j in mesh.neighbor_indices(i) {
      assert_true(mesh.neighbor_indices(j).contains(i))
    }
  }
}

///|
test "polygon snapshots including nested arrays do not mutate internal storage" {
  let mesh = polygon_regions(region_floor(0, 0, 8, 8, 0)).build_mesh(
    @moonnav.default_poly_config(),
  )
  let polygons = mesh.polygons()
  polygons[0].vertices.clear()
  polygons[0].span_indices.clear()
  let contours = mesh.contours()
  contours[0].vertices.clear()
  mesh.detail_triangles(0).clear()
  assert_eq(mesh.polygons()[0].vertices.length(), 4)
  assert_eq(mesh.polygons()[0].span_indices.length(), 36)
  assert_eq(mesh.contours()[0].vertices.length(), 4)
  assert_eq(mesh.detail_triangles(0).length(), 2)
}

///|
test "stacked region mesh keeps independent contours and polygons per floor" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(0, 0, 8, 8, 3) {
    geometry.push(t)
  }
  let mesh = polygon_regions(geometry).build_mesh(
    @moonnav.default_poly_config(),
  )
  assert_eq(mesh.polygon_count(), 2)
  assert_eq(mesh.contours().length(), 2)
  assert_eq(mesh.neighbor_indices(0), [])
  assert_eq(mesh.neighbor_indices(1), [])
  assert_true(
    mesh.polygons()[0].vertices[0].y != mesh.polygons()[1].vertices[0].y,
  )
}

///|
test "polygon budgets and invalid simplification parameters report errors" {
  let field = polygon_regions(region_floor(0, 0, 8, 8, 0))
  for
    config in [
      { ..@moonnav.default_poly_config(), contour_max_error: -1, },
      { ..@moonnav.default_poly_config(), contour_max_error: 0.0 / 0.0, },
      { ..@moonnav.default_poly_config(), max_vertices_per_polygon: 3, },
      { ..@moonnav.default_poly_config(), max_polygons: 0, },
      { ..@moonnav.default_poly_config(), max_work: 0, },
    ] {
    assert_true(fails(() => field.build_mesh(config)))
  }
  let exhausted = try {
    ignore(field.build_mesh({ ..@moonnav.default_poly_config(), max_work: 1, }))
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    _ => false
  }
  assert_true(exhausted)
  let mesh = field.build_mesh(@moonnav.default_poly_config())
  assert_true(fails(() => mesh.neighbor_indices(-1)))
  assert_true(fails(() => mesh.detail_triangles(1)))
}

///|
test "empty regions produce an empty polygon mesh without invalid contours" {
  let empty = @moonnav.voxelize([], [], voxel_config())
    .compact()
    .build_regions(region_config(), [])
  let mesh = empty.build_mesh(@moonnav.default_poly_config())
  assert_eq(mesh.polygon_count(), 0)
  assert_eq(mesh.contours().length(), 0)
}
