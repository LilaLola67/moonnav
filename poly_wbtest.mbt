///|
test "diagonal touching boundaries form separate loops instead of a figure eight" {
  let grid : VoxelGridInfo = {
    origin: vec3(0, 0, 0),
    width: 2,
    depth: 2,
    cell_size: 1,
    cell_height: 1,
    walkable_height: 1,
    climb_voxels: 1,
  }
  let compact : CompactHeightfield = {
    grid,
    spans: [
      { x: 0, z: 0, floor: 1, ceiling: 10, },
      { x: 1, z: 1, floor: 1, ceiling: 10, },
    ],
    links: [[], []],
  }
  let field : RegionField = {
    compact,
    config: default_region_config(),
    labels: [1, 1],
    areas: [1, 1],
    distances: [0, 0],
    build_stats: {
      input_spans: 2,
      eroded_spans: 0,
      removed_island_spans: 0,
      regions: 1,
    },
  }
  let mesh = field.build_mesh(default_poly_config())
  assert_eq(mesh.contours.length(), 2)
  for c in mesh.contours {
    assert_eq(c.vertices.length(), 4)
    assert_true(!c.hole)
  }
  assert_eq(mesh.polygon_count(), 2)
  assert_eq(mesh.neighbor_indices(0), [])
}

///|
test "contour simplification preserves grid silhouette while bounding height error" {
  let points = [
    vec3(0, 0, 0),
    vec3(1, 0.1, 0),
    vec3(2, 0, 0),
    vec3(2, 0, 1),
    vec3(0, 0, 1),
  ]
  let exact = simplify_contour(points, 0, { work: 0, spans: 0, }, 100)
  let simplified = simplify_contour(points, 0.11, { work: 0, spans: 0, }, 100)
  assert_eq(exact.length(), 5)
  assert_eq(simplified.length(), 4)
}
