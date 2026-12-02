///|
fn voxel_config() -> @moonnav.VoxelConfig {
  {
    ..@moonnav.default_voxel_config(),
    cell_size: 1.0,
    cell_height: 0.1,
    agent_height: 1.8,
  }
}

///|
fn voxel_floor(y : Double) -> Array[@moonnav.Triangle] {
  [
    @moonnav.triangle(v(0, y, 0), v(0, y, 4), v(4, y, 4)),
    @moonnav.triangle(v(0, y, 0), v(4, y, 4), v(4, y, 0)),
  ]
}

///|
test "voxel floor merges shared diagonals and owns its snapshots" {
  let field = @moonnav.VoxelHeightfield::from_triangles(
    voxel_floor(0),
    voxel_config(),
  )
  assert_eq(field.info().width, 4)
  assert_eq(field.info().depth, 4)
  assert_eq(field.info().climb_voxels, 3)
  assert_eq(field.stats().solid_spans, 16)
  let snapshot = field.column(1, 1)
  assert_eq(snapshot.length(), 1)
  assert_true(snapshot[0].walkable)
  assert_true(snapshot[0].max > snapshot[0].min)
  snapshot.clear()
  assert_eq(field.column(1, 1).length(), 1)
  assert_true(fails(() => field.column(-1, 0)))
}

///|
test "raster clipping does not fill the whole triangle bounding rectangle" {
  let field = @moonnav.VoxelHeightfield::from_triangles(
    [@moonnav.triangle(v(0, 0, 0), v(0, 0, 4), v(4, 0, 0))],
    voxel_config(),
  )
  assert_eq(field.column(3, 3).length(), 0)
  assert_eq(field.column(0, 0).length(), 1)
}

///|
test "downward surfaces occupy space without becoming walkable floors" {
  let down = voxel_floor(0).map(t => @moonnav.triangle(t.a, t.c, t.b))
  let field = @moonnav.VoxelHeightfield::from_triangles(down, voxel_config())
  assert_eq(field.stats().solid_spans, 16)
  assert_true(!field.column(1, 1)[0].walkable)
  assert_eq(field.compact().span_count(), 0)
}

///|
test "compact flat floor excludes ledges and connects its surviving interior" {
  let field = @moonnav.VoxelHeightfield::from_triangles(
    voxel_floor(0),
    voxel_config(),
  )
  let compact = field.compact()
  assert_eq(compact.span_count(), 4)
  let spans = compact.spans()
  assert_eq(spans[0].x, 1)
  assert_eq(spans[0].z, 1)
  for i = 0; i < spans.length(); i = i + 1 {
    let neighbors = compact.neighbor_indices(i)
    assert_eq(neighbors.length(), 2)
    for j in neighbors {
      assert_true(compact.neighbor_indices(j).contains(i))
    }
    neighbors.clear()
    assert_eq(compact.neighbor_indices(i).length(), 2)
  }
  spans.clear()
  assert_eq(compact.span_count(), 4)
  assert_true(fails(() => compact.neighbor_indices(4)))
  assert_eq(field.compact().spans(), compact.spans())
}

///|
test "stacked floors retain independent open intervals without vertical links" {
  let triangles = voxel_floor(0)
  for t in voxel_floor(3) {
    triangles.push(t)
  }
  let field = @moonnav.VoxelHeightfield::from_triangles(
    triangles,
    voxel_config(),
  )
  assert_eq(field.column(1, 1).length(), 2)
  let compact = field.compact()
  assert_eq(compact.span_count(), 8)
  let spans = compact.spans()
  for i = 0; i < spans.length(); i = i + 1 {
    for j in compact.neighbor_indices(i) {
      assert_eq(spans[i].floor, spans[j].floor)
    }
  }
}

///|
test "ceiling filters depend on agent height and preserve nonwalkable roofs" {
  for roof in [1.4, 2.4] {
    let triangles = voxel_floor(0)
    for t in voxel_floor(roof) {
      triangles.push(@moonnav.triangle(t.a, t.c, t.b))
    }
    let field = @moonnav.VoxelHeightfield::from_triangles(
      triangles,
      voxel_config(),
    )
    assert_eq(field.column(1, 1).length(), 2)
    assert_true(!field.column(1, 1)[1].walkable)
    assert_eq(field.compact().span_count(), if roof < 1.8 { 0 } else { 4 })
    let short = @moonnav.VoxelHeightfield::from_triangles(triangles, {
      ..voxel_config(),
      agent_height: 1.0,
    })
    assert_eq(short.compact().span_count(), 4)
  }
}

///|
test "slope classification uses upward normals and configurable slope limit" {
  for rise in [2.0, 8.0] {
    let triangles = [
      @moonnav.triangle(v(0, 0, 0), v(0, 0, 4), v(4, rise, 4)),
      @moonnav.triangle(v(0, 0, 0), v(4, rise, 4), v(4, rise, 0)),
    ]
    let field = @moonnav.VoxelHeightfield::from_triangles(triangles, {
      ..voxel_config(),
      cell_size: 0.25,
      max_climb: 0.5,
    })
    assert_eq(field.column(3, 3)[0].walkable, rise < 4)
    if rise < 4 {
      assert_true(field.compact().span_count() > 0)
    } else {
      assert_eq(field.compact().span_count(), 0)
    }
  }
}

///|
test "shared solid unions are independent of triangle insertion order" {
  let triangles = voxel_floor(0)
  for t in voxel_floor(0.05) {
    triangles.push(t)
  }
  let reversed : Array[@moonnav.Triangle] = []
  for i = triangles.length() - 1; i >= 0; i = i - 1 {
    reversed.push(triangles[i])
  }
  let a = @moonnav.VoxelHeightfield::from_triangles(triangles, voxel_config())
  let b = @moonnav.VoxelHeightfield::from_triangles(reversed, voxel_config())
  for z = 0; z < 4; z = z + 1 {
    for x = 0; x < 4; x = x + 1 {
      assert_eq(a.column(x, z), b.column(x, z))
    }
  }
  assert_eq(a.compact().spans(), b.compact().spans())
}

///|
test "voxel inputs reject invalid coordinates indices configurations and vertical ranges" {
  assert_true(
    fails(() => @moonnav.voxelize([v(0, 0, 0)], [0, 1, 2], voxel_config())),
  )
  assert_true(fails(() => @moonnav.voxelize([], [0], voxel_config())))
  assert_true(
    fails(() => @moonnav.voxelize([v(0.0 / 0.0, 0, 0)], [], voxel_config())),
  )
  for
    config in [
      { ..voxel_config(), cell_size: 0, },
      { ..voxel_config(), cell_height: -1, },
      { ..voxel_config(), agent_height: 0, },
      { ..voxel_config(), max_climb: -1, },
      { ..voxel_config(), max_slope_degrees: 90, },
      { ..voxel_config(), max_cells: 0, },
      { ..voxel_config(), max_spans: 4000001, },
      { ..voxel_config(), agent_height: 100000, },
      { ..voxel_config(), max_work: 0, },
    ] {
    assert_true(
      fails(() => @moonnav.VoxelHeightfield::from_triangles([], config)),
    )
  }
  assert_true(
    fails(() => {
      @moonnav.VoxelHeightfield::from_triangles(
        [@moonnav.triangle(v(0, 0, 0), v(0, 100000, 4), v(4, 0, 0))],
        voxel_config(),
      )
    }),
  )
}

///|
test "voxel resource exhaustion is distinct from unreachable paths" {
  for
    config in [
      { ..voxel_config(), max_cells: 15, },
      { ..voxel_config(), max_spans: 1, },
      { ..voxel_config(), max_triangles: 1, },
      { ..voxel_config(), max_work: 1, },
    ] {
    let exhausted = try {
      ignore(@moonnav.VoxelHeightfield::from_triangles(voxel_floor(0), config))
      false
    } catch {
      @moonnav.NavError::BudgetExceeded => true
      _ => false
    }
    assert_true(exhausted)
  }
}

///|
test "voxel empty and degenerate inputs remain inspectable" {
  let empty = @moonnav.voxelize([], [], voxel_config())
  assert_eq(empty.info().width, 0)
  assert_eq(empty.compact().span_count(), 0)
  let field = @moonnav.VoxelHeightfield::from_triangles(
    [@moonnav.triangle(v(0, 0, 0), v(1, 0, 1), v(2, 0, 2))],
    voxel_config(),
  )
  assert_eq(field.stats().degenerate_triangles, 1)
  assert_eq(field.stats().solid_spans, 0)
}

///|
test "agent dimensions round conservatively while decimal voxel multiples remain stable" {
  let a = @moonnav.voxelize([], [], @moonnav.default_voxel_config()).info()
  assert_eq(a.walkable_height, 36)
  assert_eq(a.climb_voxels, 6)
  let b = @moonnav.voxelize([], [], {
    ..voxel_config(),
    agent_height: 1.81,
    max_climb: 0.299,
  }).info()
  assert_eq(b.walkable_height, 19)
  assert_eq(b.climb_voxels, 2)
  assert_eq(
    @moonnav.voxelize([], [], {
      ..voxel_config(),
      agent_height: 0.000000000001,
    }).info().walkable_height,
    1,
  )
}

///|
test "OBJ voxelization keeps a downward roof that surface import would discard as an obstacle" {
  let source = "v 0 0 0\nv 0 0 4\nv 4 0 4\nv 4 0 0\nv 0 1.4 0\nv 0 1.4 4\nv 4 1.4 4\nv 4 1.4 0\nf 1 2 3\nf 1 3 4\nf 5 7 6\nf 5 8 7\n"
  let field = @moonnav.voxelize_obj(source, voxel_config())
  assert_eq(field.column(1, 1).length(), 2)
  assert_true(!field.column(1, 1)[1].walkable)
  assert_eq(field.compact().span_count(), 0)
  let exhausted = try {
    ignore(
      @moonnav.voxelize_obj(source, { ..voxel_config(), max_triangles: 1, }),
    )
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    _ => false
  }
  assert_true(exhausted)
}

///|
test "indexed voxel input ignores unused vertices when choosing grid bounds" {
  let field = @moonnav.voxelize(
    [v(0, 0, 0), v(0, 0, 4), v(4, 0, 0), v(1000000000, 0, 1000000000)],
    [0, 1, 2],
    voxel_config(),
  )
  assert_eq(field.info().width, 4)
  assert_eq(field.info().depth, 4)
}

///|
test "raster height intervals follow the clipped ramp rather than its full triangle height range" {
  let field = @moonnav.VoxelHeightfield::from_triangles(
    [@moonnav.triangle(v(0, 0, 0), v(0, 0, 4), v(4, 4, 0))],
    voxel_config(),
  )
  let first = field.column(0, 0)[0]
  let next = field.column(2, 0)[0]
  assert_true(next.min > first.min)
  assert_true(first.max - first.min <= 12)
  assert_true(next.max - next.min <= 12)
}

///|
test "voxel grid size preserves a fractional final cell and negative world coordinates" {
  let field = @moonnav.voxelize(
    [v(-2, -3, -2), v(-2, -3, 0.1), v(0.1, -3, -2)],
    [0, 1, 2],
    voxel_config(),
  )
  assert_eq(field.info().width, 3)
  assert_eq(field.info().depth, 3)
  assert_eq(field.info().origin.x, -2.0)
  assert_true(field.column(2, 0).length() > 0)
}

///|
test "voxel work budget succeeds exactly at the required limit and fails immediately below" {
  let triangles = voxel_floor(0)
  let mut lo = 1
  let mut hi = 10000
  while lo < hi {
    let mid = (lo + hi) / 2
    let success = try {
      ignore(
        @moonnav.VoxelHeightfield::from_triangles(triangles, {
          ..voxel_config(),
          max_work: mid,
        }),
      )
      true
    } catch {
      @moonnav.NavError::BudgetExceeded => false
      _ => fail("Unexpected build error")
    }
    if success {
      hi = mid
    } else {
      lo = mid + 1
    }
  }
  let result = @moonnav.VoxelHeightfield::from_triangles(triangles, {
    ..voxel_config(),
    max_work: lo,
  })
  assert_eq(result.stats().solid_spans, 16)
  let exhausted = try {
    ignore(
      @moonnav.VoxelHeightfield::from_triangles(triangles, {
        ..voxel_config(),
        max_work: lo - 1,
      }),
    )
    false
  } catch {
    @moonnav.NavError::BudgetExceeded => true
    _ => false
  }
  assert_true(exhausted)
}

///|
test "rasterized platforms connect only across permitted step heights" {
  for step in [0.2, 0.6] {
    let triangles = [
      @moonnav.triangle(v(0, 0, 0), v(0, 0, 4), v(3, 0, 4)),
      @moonnav.triangle(v(0, 0, 0), v(3, 0, 4), v(3, 0, 0)),
      @moonnav.triangle(v(3, step, 0), v(3, step, 4), v(6, step, 4)),
      @moonnav.triangle(v(3, step, 0), v(6, step, 4), v(6, step, 0)),
    ]
    let compact = @moonnav.VoxelHeightfield::from_triangles(
      triangles,
      voxel_config(),
    ).compact()
    let spans = compact.spans()
    let mut transitions = 0
    for i = 0; i < spans.length(); i = i + 1 {
      for j in compact.neighbor_indices(i) {
        if spans[i].floor != spans[j].floor {
          transitions = transitions + 1
        }
      }
    }
    assert_eq(transitions > 0, step < 0.3)
  }
}

///|
test "vertical triangles remain solid even when their horizontal projection is a line" {
  let triangles = voxel_floor(0)
  triangles.push(@moonnav.triangle(v(2, 0, 0), v(2, 3, 0), v(2, 3, 4)))
  triangles.push(@moonnav.triangle(v(2, 0, 0), v(2, 3, 4), v(2, 0, 4)))
  let field = @moonnav.VoxelHeightfield::from_triangles(
    triangles,
    voxel_config(),
  )
  let wall = field.column(2, 1)
  assert_eq(wall.length(), 1)
  assert_true(wall[0].max - wall[0].min >= 30)
  assert_true(!wall[0].walkable)
  for span in field.compact().spans() {
    assert_true(span.x != 2)
  }
}

///|
test "span budget counts merged live intervals rather than raster submissions" {
  let triangles = voxel_floor(0)
  for t in voxel_floor(0) {
    triangles.push(t)
  }
  let field = @moonnav.VoxelHeightfield::from_triangles(triangles, {
    ..voxel_config(),
    max_spans: 16,
  })
  assert_eq(field.stats().solid_spans, 16)
  assert_eq(field.compact().span_count(), 4)
}

///|
test "zero-area cell contact does not extend floors or provide ledge support" {
  let geometry = voxel_floor(0)
  // Expand the overall bounds while leaving this patch's x=4 boundary internal.
  geometry.push(@moonnav.triangle(v(6, 0, 0), v(6, 0, 4), v(8, 0, 4)))
  let field = @moonnav.VoxelHeightfield::from_triangles(
    geometry,
    voxel_config(),
  )
  let edge = field.column(4, 1)
  assert_eq(edge.length(), 0)
  assert_true(field.column(3, 1)[0].walkable)
  for span in field.compact().spans() {
    assert_true(span.x != 4)
  }
}
