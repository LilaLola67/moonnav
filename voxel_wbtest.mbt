///|
fn voxel_test_field(
  columns : Array[Array[SolidSpan]],
  height : Int32,
  climb : Int32,
) -> VoxelHeightfield {
  let config = {
    ..default_voxel_config(),
    cell_size: 1,
    cell_height: 1,
    agent_height: height.to_double(),
    max_climb: climb.to_double(),
  }
  {
    grid: {
      origin: vec3(0, 0, 0),
      width: 5,
      depth: 5,
      cell_size: 1,
      cell_height: 1,
      walkable_height: height,
      climb_voxels: climb,
    },
    config,
    columns,
    build_stats: {
      input_triangles: 0,
      degenerate_triangles: 0,
      solid_spans: 0,
      raster_tests: 0,
    },
  }
}

///|
test "low hanging obstacle promotion does not propagate through successive obstacles" {
  let floor : SolidSpan = { bottom: 1, top: 2, walkable_top: 2, }
  let low : SolidSpan = { bottom: 3, top: 4, walkable_top: -1, }
  let high : SolidSpan = { bottom: 5, top: 6, walkable_top: -1, }
  let promoted = voxel_test_field(Array::makei(25, _ => [floor, low]), 2, 3).compact()
  assert_eq(promoted.span_count(), 9)
  for span in promoted.spans() {
    assert_eq(span.floor, 4)
  }
  let chain = voxel_test_field(Array::makei(25, _ => [floor, low, high]), 2, 3).compact()
  assert_eq(chain.span_count(), 0)
}

///|
test "compact adjacency respects climb and common headroom instead of only floor distance" {
  let columns : Array[Array[SolidSpan]] = Array::makei(25, _ => {
    [{ bottom: 1, top: 2, walkable_top: 2, }]
  })
  columns[2 + 2 * 5] = [{ bottom: 3, top: 4, walkable_top: 4, }]
  let stepped = voxel_test_field(columns, 2, 2).compact()
  let spans = stepped.spans()
  let mut crossings = 0
  for i = 0; i < spans.length(); i = i + 1 {
    for j in stepped.neighbor_indices(i) {
      if spans[i].floor != spans[j].floor {
        crossings = crossings + 1
      }
    }
  }
  assert_true(crossings > 0)
  let blocked = voxel_test_field(columns, 2, 1).compact()
  for span in blocked.spans() {
    assert_eq(span.floor, 2)
  }
}

///|
test "span union retains eligible heights rather than propagating walkability upward" {
  let config = { ..default_voxel_config(), max_work: 1000, }
  for order in [[0, 1, 2], [2, 1, 0], [1, 0, 2]] {
    let column : Array[SolidSpan] = []
    let budget : VoxelBudget = { work: 0, spans: 0, }
    for i in order {
      voxel_insert(column, i, i + 2, i == 0, budget, config)
    }
    assert_eq(column.length(), 1)
    assert_eq(column[0].top, 4)
    assert_eq(column[0].walkable_top, 2)
    assert_eq(budget.spans, 1)
  }
}

///|
test "compact work limit does not mutate the source heightfield" {
  let field = voxel_test_field(
    Array::makei(25, _ => [{ bottom: 1, top: 2, walkable_top: 2, }]),
    2,
    1,
  )
  let limited : VoxelHeightfield = {
    ..field,
    config: { ..field.config, max_work: 1, },
  }
  let failed = try {
    ignore(limited.compact())
    false
  } catch {
    BudgetExceeded => true
    _ => false
  }
  assert_true(failed)
  assert_eq(field.column(2, 2)[0].max, 2)
  assert_eq(field.compact().span_count(), 9)
}

///|
test "equal floor clearance does not imply sufficient headroom across a step" {
  let columns : Array[Array[SolidSpan]] = Array::makei(25, _ => {
    [{ bottom: 1, top: 2, walkable_top: 2, }]
  })
  columns[1 + 2 * 5] = [
    { bottom: 1, top: 2, walkable_top: 2, },
    { bottom: 4, top: 5, walkable_top: -1, },
  ]
  columns[2 + 2 * 5] = [{ bottom: 2, top: 3, walkable_top: 3, }]
  let compact = voxel_test_field(columns, 2, 1).compact()
  let spans = compact.spans()
  let mut low = -1
  let mut high = -1
  for i = 0; i < spans.length(); i = i + 1 {
    if spans[i].x == 1 && spans[i].z == 2 {
      low = i
    }
    if spans[i].x == 2 && spans[i].z == 2 {
      high = i
    }
  }
  assert_true(low >= 0 && high >= 0)
  assert_true(!compact.neighbor_indices(low).contains(high))
  assert_true(!compact.neighbor_indices(high).contains(low))
}
