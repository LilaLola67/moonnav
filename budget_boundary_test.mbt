///|
fn exact_budget(run : (Int32) -> Unit raise) -> Unit raise {
  let mut low = 1
  let mut high = 1000000
  run(high)
  while low < high {
    let middle = low + (high - low) / 2
    let succeeds = try {
      run(middle)
      true
    } catch {
      @moonnav.NavError::BudgetExceeded => false
      error => raise error
    }
    if succeeds {
      high = middle
    } else {
      low = middle + 1
    }
  }
  assert_true(low > 1)
  run(low)
  let exhausted = try {
    run(low - 1)
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    error => raise error
  }
  assert_true(exhausted)
}

///|
test "full baking finishes at its exact work boundary and rejects one unit less" {
  let base = @moonnav.default_bake_config()
  let geometry = voxel_floor(0)
  exact_budget(limit => {
    let config : @moonnav.BakeConfig = {
      voxel: { ..base.voxel, cell_size: 0.5, max_work: limit, },
      regions: { ..base.regions, max_work: limit, },
      polygons: { ..base.polygons, max_work: limit, },
      detail: { ..base.detail, sample_distance: 0.5, max_work: limit, },
    }
    assert_true(
      @moonnav.bake_triangles(geometry, config, []).polygon_count() > 0,
    )
  })
}

///|
test "polygon queries distinguish exact work and expansion exhaustion from NoPath" {
  let mesh = query_ring()
  for work_limit in [true, false] {
    exact_budget(limit => {
      let base = @moonnav.default_polygon_query_options()
      let options = if work_limit {
        { ..base, max_work: limit, }
      } else {
        { ..base, max_expansions: limit, }
      }
      let path = mesh.find_path_with_options(
        v(2, 0, 6),
        v(10, 0, 6),
        0.5,
        options,
      )
      assert_true(path.length > 0)
    })
  }
}
