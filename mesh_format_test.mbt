///|
fn data_fields(source : String) -> Map[String, Json] raise {
  match @json.parse(source) {
    Object(fields) => fields
    _ => fail("Expected object")
  }
}

///|
test "navigation JSON round trip preserves grid polygons contours details and routes" {
  let original = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  )
  let encoded = original.encode()
  let loaded = @moonnav.decode_navmesh(encoded)
  assert_eq(loaded.info(), original.info())
  assert_eq(loaded.bake_config(), original.bake_config())
  assert_eq(loaded.polygons(), original.polygons())
  assert_eq(loaded.contours(), original.contours())
  assert_eq(loaded.detail_triangles(0), original.detail_triangles(0))
  let before = original.find_path(v(2, 0, 2), v(6, 0, 6), 0.1)
  let after = loaded.find_path(v(2, 0, 2), v(6, 0, 6), 0.1)
  assert_eq(before.points, after.points)
  assert_eq(before.polygon_indices, after.polygon_indices)
  assert_eq(before.length, after.length)
  assert_eq(loaded.encode(), encoded)
}

///|
test "JSON round trip preserves area costs filters and directed off mesh connections" {
  let geometry = region_floor(0, 0, 8, 8, 0)
  for t in region_floor(12, 0, 20, 8, 3) {
    geometry.push(t)
  }
  let a = v(2, 0, 2)
  let b = v(14, 3, 2)
  let original = @moonnav.bake_triangles(geometry, bake_config(), [
    { min: v(12, 2, 0), max: v(20, 4, 8), area: 2, },
  ]).with_connections([
    { start: a, end: b, max_snap_distance: 0.1, bidirectional: false, },
  ])
  let loaded = @moonnav.decode_navmesh(original.encode())
  assert_eq(loaded.find_path(a, b, 0.1).off_mesh_segments, [0])
  assert_true(fails(() => loaded.find_path(b, a, 0.1)))
  assert_true(
    fails(() => {
      loaded.find_path_with_options(a, b, 0.1, {
        ..@moonnav.default_polygon_query_options(),
        blocked_areas: [2],
      })
    }),
  )
  let costs = Array::make(64, 1.0)
  costs[2] = 7.0
  let options = {
    ..@moonnav.default_polygon_query_options(),
    area_costs: costs,
  }
  assert_eq(
    original.find_path_with_options(a, b, 0.1, options).search_cost,
    loaded.find_path_with_options(a, b, 0.1, options).search_cost,
  )
}

///|
test "JSON loader rejects unsupported versions duplicate keys nesting and truncated records" {
  let encoded = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  ).encode()
  let fields = data_fields(encoded)
  fields.set("schema_version", Json::number(99))
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(fields).stringify())),
  )
  for
    text in [
      "{", "[]", "{\"format\":\"MoonNav\",\"format\":\"MoonNav\"}", "[[[[[[[[[[[[[[[[[[0]]]]]]]]]]]]]]]]]]",
      "{\"schema_version\":1e999}",
    ] {
    assert_true(fails(() => @moonnav.decode_navmesh(text)))
  }
  assert_true(
    fails(() => {
      @moonnav.decode_navmesh(encoded[:encoded.length() - 1].to_owned())
    }),
  )
}

///|
test "JSON loader rejects inconsistent counts and forged large grid metadata" {
  let encoded = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  ).encode()
  let fields = data_fields(encoded)
  fields.set("region_ids", Json::array([]))
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(fields).stringify())),
  )
  let huge = data_fields(encoded)
  let grid = match huge.get("grid").unwrap() {
    Object(g) => g
    _ => fail("Expected grid")
  }
  grid.set("width", Json::number(2147483647))
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(huge).stringify())),
  )
}

///|
test "JSON loader rejects illegal references inconsistent polygons and missing detail coverage" {
  let encoded = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  ).encode()
  let refs = data_fields(encoded)
  let links = match refs.get("span_links").unwrap() {
    Array(a) => a
    _ => fail("Expected links")
  }
  links[0] = Json::array([Json::number(99999999)])
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(refs).stringify())),
  )
  let polygons = data_fields(encoded)
  let faces = match polygons.get("polygons").unwrap() {
    Array(a) => a
    _ => fail("Expected polygons")
  }
  let face = match faces[0] {
    Object(o) => o
    _ => fail("Expected face")
  }
  face.set("span_indices", Json::array([Json::number(-1)]))
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(polygons).stringify())),
  )
  let details = data_fields(encoded)
  details.set("details", Json::array([Json::array([])]))
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(details).stringify())),
  )
}

///|
test "JSON loader refuses duplicated detail coverage instead of accepting equal summed area" {
  let encoded = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  ).encode()
  let fields = data_fields(encoded)
  let detail = match fields.get("details").unwrap() {
    Array(rows) => rows
    _ => fail("Expected details")
  }
  let row = match detail[0] {
    Array(row) => row
    _ => fail("Expected triangles")
  }
  row[1] = row[0]
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(fields).stringify())),
  )
}

///|
test "JSON data limits fail before accepting oversized input or partial state" {
  let mesh = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  )
  let encoded = mesh.encode()
  for
    limits in [
      { ..@moonnav.default_data_limits(), max_code_units: 1, },
      { ..@moonnav.default_data_limits(), max_spans: 1, },
      { ..@moonnav.default_data_limits(), max_detail_triangles: 1, },
      { ..@moonnav.default_data_limits(), max_work: 1, },
    ] {
    let rejected = try {
      ignore(@moonnav.decode_navmesh_with_limits(encoded, limits))
      false
    } catch {
      @moonnav.NavError::BudgetExceeded => true
      _ => false
    }
    assert_true(rejected)
    assert_true(fails(() => mesh.encode_with_limits(limits)))
  }
  assert_true(
    fails(() => {
      @moonnav.decode_navmesh_with_limits(encoded, {
        ..@moonnav.default_data_limits(),
        max_work: 0,
      })
    }),
  )
  assert_eq(mesh.polygon_count(), 1)
}

///|
test "empty navigation data round trips without allocating declared grid extents" {
  let empty = @moonnav.bake_navmesh([], [], bake_config(), [])
  let loaded = @moonnav.decode_navmesh(empty.encode())
  assert_eq(loaded.polygon_count(), 0)
  assert_true(fails(() => loaded.find_path(v(0, 0, 0), v(1, 0, 1), 1)))
}

///|
test "data format retains nonbinary subdivision cells and low level meshes without bake settings" {
  let geometry = region_floor(0, 0, 3.3, 8, 0)
  geometry.push(@moonnav.triangle(v(3.3, 0, 0), v(3.3, 0, 8), v(8, 0.94, 8)))
  geometry.push(@moonnav.triangle(v(3.3, 0, 0), v(8, 0.94, 8), v(8, 0.94, 0)))
  let config = {
    ..bake_config(),
    voxel: {
      ..bake_config().voxel,
      cell_size: 1,
      cell_height: 0.1,
      max_climb: 0.5,
    },
    regions: { ..bake_config().regions, agent_radius: 0, },
    detail: { ..bake_config().detail, sample_distance: 0.4, max_error: 0.02, },
  }
  let mesh = @moonnav.bake_triangles(geometry, config, [])
  let loaded = @moonnav.decode_navmesh(mesh.encode()) catch {
    @moonnav.NavError::InvalidMesh(message) => fail(message)
    _ => fail("Unexpected detail round-trip error")
  }
  for i = 0; i < mesh.polygon_count(); i = i + 1 {
    assert_eq(mesh.detail_triangles(i), loaded.detail_triangles(i))
  }
  assert_eq(
    mesh.find_path(v(2, 0, 4), v(6, 0.54, 4), 0.1).points,
    loaded.find_path(v(2, 0, 4), v(6, 0.54, 4), 0.1).points,
  )
  let raw = polygon_regions(region_floor(0, 0, 8, 8, 0)).build_mesh(
    @moonnav.default_poly_config(),
  )
  let lowlevel = @moonnav.decode_navmesh(raw.encode()) catch {
    @moonnav.NavError::InvalidMesh(message) => fail(message)
    _ => fail("Unexpected low-level round-trip error")
  }
  assert_true(lowlevel.bake_config() is None)
  assert_eq(lowlevel.polygons(), raw.polygons())
}

///|
test "data loader rejects coherent but displaced detail surfaces on the wrong voxel layer" {
  let encoded = @moonnav.bake_triangles(
    region_floor(0, 0, 8, 8, 0),
    bake_config(),
    [],
  ).encode()
  let fields = data_fields(encoded)
  let rows = match fields.get("details").unwrap() {
    Array(rows) => rows
    _ => fail("Expected details")
  }
  let triangles = match rows[0] {
    Array(faces) => faces
    _ => fail("Expected faces")
  }
  for value in triangles {
    let face = match value {
      Object(face) => face
      _ => fail("Expected face")
    }
    for name in ["a", "b", "c"] {
      let point = match face.get(name).unwrap() {
        Object(point) => point
        _ => fail("Expected point")
      }
      point.set("y", Json::number(10))
    }
  }
  assert_true(
    fails(() => @moonnav.decode_navmesh(Json::object(fields).stringify())),
  )
}
