///|
test "connected overlapping floors never share a projected watershed region" {
  let grid : VoxelGridInfo = {
    origin: vec3(0, 0, 0),
    width: 4,
    depth: 4,
    cell_size: 1,
    cell_height: 1,
    walkable_height: 1,
    climb_voxels: 4,
  }
  let compact : CompactHeightfield = {
    grid,
    spans: [
      { x: 1, z: 1, floor: 2, ceiling: 4, },
      { x: 1, z: 1, floor: 5, ceiling: 10, },
      { x: 2, z: 1, floor: 2, ceiling: 10, },
    ],
    links: [[2], [2], [0, 1]],
  }
  let regions = compact.build_regions(
    {
      ..default_region_config(),
      agent_radius: 0,
      min_region_area: 0,
      merge_region_area: 1000,
    },
    [],
  )
  assert_eq(regions.stats().regions, 2)
  assert_true(regions.region_ids()[0] != regions.region_ids()[1])
  assert_eq(regions.neighbor_indices(2), [0, 1])
  let limited = try {
    ignore(
      compact.build_regions(
        {
          ..default_region_config(),
          agent_radius: 0,
          min_region_area: 0,
          max_regions: 1,
        },
        [],
      ),
    )
    false
  } catch {
    BudgetExceeded => true
    _ => false
  }
  assert_true(limited)
}
