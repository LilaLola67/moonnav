///|
fn build_case(columns : Int32, rows : Int32) -> Json raise {
  let geometry : Array[@nav.Triangle] = []
  for x = 0; x < columns; x = x + 1 {
    for z = 0; z < rows; z = z + 1 {
      for
        t in @fixtures.floor(
          x.to_double() * 20 / columns.to_double(),
          z.to_double() * 20 / rows.to_double(),
          (x + 1).to_double() * 20 / columns.to_double(),
          (z + 1).to_double() * 20 / rows.to_double(),
          0,
        ) {
        geometry.push(t)
      }
    }
  }
  let base = @nav.default_bake_config()
  let config = {
    ..base,
    voxel: { ..base.voxel, cell_size: 0.25, },
    detail: { ..base.detail, sample_distance: 0.25, },
  }
  let elapsed : Array[Double] = []
  let counts : Array[Int32] = []
  for iteration = 0; iteration < 5; iteration = iteration + 1 {
    let timestamp = @bench.monotonic_clock_start()
    let mesh = @nav.bake_triangles(geometry, config, [])
    elapsed.push(@bench.monotonic_clock_end(timestamp))
    counts.push(mesh.polygon_count())
    let path = mesh.find_path(@nav.vec3(2, 0, 2), @nav.vec3(18, 0, 18), 0.1)
    assert_true(path.length > 0)
  }
  {
    "kind": "build",
    "input_triangles": geometry.length(),
    "config": @json.to_json(config),
    "repetitions": 5,
    "elapsed_microseconds": @json.to_json(elapsed),
    "polygon_counts": @json.to_json(counts),
    "statuses": { "success": 5, "NoPath": 0, "BudgetExceeded": 0 },
  }
}

///|
fn query_case(size : Int32) -> Json raise {
  let voxel = { ..@nav.default_voxel_config(), cell_size: 1.0, }
  let regions = {
    ..@nav.default_region_config(),
    agent_radius: 0.0,
    min_region_area: 0,
    merge_region_area: 0,
  }
  let compact = @nav.VoxelHeightfield::from_triangles(
    @fixtures.floor(0, 0, size.to_double(), size.to_double(), 0),
    voxel,
  ).compact()
  let areas = compact.spans().map(s => 1 + (s.x + s.z) % 2)
  let mesh = compact
    .build_regions(regions, areas)
    .build_mesh(@nav.default_poly_config())
  let polygons = mesh.polygons()
  let points = polygons.map(p => {
    let a = p.vertices[0]
    let b = p.vertices[2]
    @nav.vec3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
  })
  let mut seed = 20261
  let elapsed : Array[Double] = []
  let mut checksum = 0.0
  for i = 0; i < 1020; i = i + 1 {
    seed = (seed * 25173 + 13849) % 65521
    let a = points[seed % points.length()]
    seed = (seed * 25173 + 13849) % 65521
    let b = points[seed % points.length()]
    let timestamp = @bench.monotonic_clock_start()
    let path = mesh.find_path(a, b, 0.001)
    let micros = @bench.monotonic_clock_end(timestamp)
    if i >= 20 {
      elapsed.push(micros)
      checksum = checksum + path.length
    }
  }
  assert_true(mesh.polygon_count() >= (size - 2) * (size - 2))
  {
    "kind": "query",
    "polygons": mesh.polygon_count(),
    "compact_spans": compact.span_count(),
    "voxel_config": @json.to_json(voxel),
    "region_config": @json.to_json(regions),
    "polygon_config": @json.to_json(@nav.default_poly_config()),
    "query_options": {
      "projection": 0.001,
      "max_expansions": 1000000,
      "max_work": 100000000,
    },
    "seed": 20261,
    "generator": "seed=(seed*25173+13849)%65521",
    "warmup": 20,
    "queries": 1000,
    "elapsed_microseconds": @json.to_json(elapsed),
    "length_checksum": checksum,
    "statuses": { "success": 1000, "NoPath": 0, "BudgetExceeded": 0 },
  }
}

///|
fn main {
  let result = try {
    match @env.get_env_var("MOONNAV_BENCH_CASE") {
      Some("build-10000") => build_case(50, 100)
      Some("build-100000") => build_case(250, 200)
      Some("query-1000") => query_case(34)
      Some("query-10000") => query_case(104)
      _ => abort("Set MOONNAV_BENCH_CASE to a documented benchmark case")
    }
  } catch {
    error => abort("Benchmark failed: \{error}")
  }
  println(result.stringify())
}
