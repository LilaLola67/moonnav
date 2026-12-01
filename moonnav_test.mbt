///|
fn v(x : Double, y : Double, z : Double) -> @moonnav.Vec3 {
  @moonnav.vec3(x, y, z)
}

///|
fn[T] fails(action : () -> T raise @moonnav.NavError) -> Bool {
  try {
    ignore(action())
    false
  } catch {
    _ => true
  }
}

///|
fn square() -> @moonnav.NavMesh raise @moonnav.NavError {
  @moonnav.build_navmesh(
    [v(0, 0, 0), v(2, 0, 0), v(2, 0, 2), v(0, 0, 2)],
    [0, 1, 2, 0, 2, 3],
    @moonnav.default_config(),
  )
}

///|
fn grid_with_hole() -> @moonnav.NavMesh raise @moonnav.NavError {
  let triangles : Array[@moonnav.Triangle] = []
  for x = 0; x < 3; x = x + 1 {
    for z = 0; z < 3; z = z + 1 {
      if x != 1 || z != 1 {
        let a = v(x.to_double(), 0, z.to_double())
        let b = v((x + 1).to_double(), 0, z.to_double())
        let c = v((x + 1).to_double(), 0, (z + 1).to_double())
        let d = v(x.to_double(), 0, (z + 1).to_double())
        triangles.push(@moonnav.triangle(a, b, c))
        triangles.push(@moonnav.triangle(a, c, d))
      }
    }
  }
  @moonnav.NavMesh::from_triangles(triangles, @moonnav.default_config())
}

///|
test "shared edges produce reciprocal adjacency" {
  let mesh = square()
  assert_eq(mesh.triangle_count(), 2)
  assert_eq(mesh.neighbor_indices(0), [1])
  assert_eq(mesh.neighbor_indices(1), [0])
}

///|
test "triangle snapshots do not mutate mesh storage" {
  let mesh = square()
  let snapshot = mesh.triangles()
  snapshot.clear()
  assert_eq(mesh.triangle_count(), 2)
}

///|
test "a point above a face projects vertically onto the surface" {
  let mesh = square()
  let projected = mesh.nearest_point(v(0.5, 2, 0.5), 2)
  assert_true(projected is Some(_))
  if projected is Some(p) {
    assert_true(@moonnav.distance(p.point, v(0.5, 0, 0.5)) < 1.0e-10)
    assert_true((p.distance - 2.0).abs() < 1.0e-10)
  }
}

///|
test "projection radius is inclusive and does not snap from arbitrarily far away" {
  let mesh = square()
  assert_true(mesh.nearest_point(v(0.5, 2, 0.5), 1.99) is None)
  assert_true(mesh.nearest_point(v(0.5, 2, 0.5), 2.0) is Some(_))
}

///|
test "nearest points outside the mesh clamp to a boundary edge" {
  let mesh = square()
  let projected = mesh.nearest_point(v(-1, 0, 1), 2)
  assert_true(projected is Some(_))
  if projected is Some(p) {
    assert_true(@moonnav.distance(p.point, v(0, 0, 1)) < 1.0e-10)
  }
}

///|
test "same-triangle queries retain their projected endpoints" {
  let mesh = square()
  let start = v(1.5, 0.1, 0.2)
  let goal = v(1.5, 0.1, 0.8)
  let path = mesh.find_path(start, goal, 0.2)
  assert_eq(path.triangle_indices.length(), 1)
  assert_eq(path.points.length(), 2)
  assert_true((path.length - 0.6).abs() < 1.0e-10)
}

///|
test "identical endpoints yield a zero-length path" {
  let path = square().find_path(v(1, 0, 1), v(1, 0, 1), 0)
  assert_eq(path.points.length(), 1)
  assert_eq(path.length, 0)
}

///|
test "separate surfaces cannot be joined by projection or proximity" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(3, 0, 0), v(4, 0, 0), v(3, 0, 1)),
    ],
    @moonnav.default_config(),
  )
  assert_true(fails(() => mesh.find_path(v(0.2, 0, 0.2), v(3.2, 0, 0.2), 0.1)))
}

///|
test "touching at a single vertex does not create an edge portal" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(1, 0, 0), v(2, 0, 0), v(2, 0, 1)),
    ],
    @moonnav.default_config(),
  )
  assert_eq(mesh.neighbor_indices(0).length(), 0)
}

///|
test "stacked floors remain disconnected and projection uses height" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(2, 0, 0), v(0, 0, 2)),
      @moonnav.triangle(v(0, 3, 0), v(2, 3, 0), v(0, 3, 2)),
    ],
    @moonnav.default_config(),
  )
  let projected = mesh.nearest_point(v(0.2, 2.9, 0.2), 0.2)
  assert_true(projected is Some(_))
  if projected is Some(p) {
    assert_eq(p.triangle_index, 1)
  }
  assert_true(fails(() => mesh.find_path(v(0.2, 0, 0.2), v(0.2, 3, 0.2), 0.1)))
}

///|
test "slope and degeneracy filtering produce inspectable statistics" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(2, 0, 0), v(2, 1, 0), v(2, 0, 1)),
      @moonnav.triangle(v(5, 0, 0), v(5, 0, 0), v(5, 0, 0)),
    ],
    @moonnav.default_config(),
  )
  let stats = mesh.stats()
  assert_eq(stats.input_triangles, 3)
  assert_eq(stats.walkable_triangles, 1)
  assert_eq(stats.steep_triangles, 1)
  assert_eq(stats.degenerate_triangles, 1)
}

///|
test "winding does not change walkability" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(2, 0, 0), v(2, 0, 1), v(3, 0, 0)),
    ],
    @moonnav.default_config(),
  )
  assert_eq(mesh.triangle_count(), 2)
}

///|
test "welding joins complete shared edges of a triangle soup" {
  let mesh = @moonnav.NavMesh::from_triangles(
    [
      @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
      @moonnav.triangle(v(1.0000001, 0, 0), v(1, 0, 1), v(0, 0, 1.0000001)),
    ],
    @moonnav.default_config(),
  )
  assert_eq(mesh.neighbor_indices(0), [1])
}

///|
test "non-manifold shared edges are rejected" {
  let rejected = fails(() => {
    @moonnav.NavMesh::from_triangles(
      [
        @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1)),
        @moonnav.triangle(v(1, 0, 0), v(0, 0, 0), v(0, 0, -1)),
        @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0.5, 0, 2)),
      ],
      @moonnav.default_config(),
    )
  })
  assert_true(rejected)
}

///|
test "duplicate triangles are rejected instead of creating ambiguous links" {
  let t = @moonnav.triangle(v(0, 0, 0), v(1, 0, 0), v(0, 0, 1))
  assert_true(
    fails(() => {
      @moonnav.NavMesh::from_triangles([t, t], @moonnav.default_config())
    }),
  )
}

///|
test "invalid indices and malformed triangle lists are rejected" {
  assert_true(
    fails(() => {
      @moonnav.build_navmesh([v(0, 0, 0)], [0], @moonnav.default_config())
    }),
  )
  assert_true(
    fails(() => {
      @moonnav.build_navmesh([v(0, 0, 0)], [0, 1, 0], @moonnav.default_config())
    }),
  )
  assert_true(
    fails(() => {
      @moonnav.build_navmesh(
        [v(0, 0, 0)],
        [0, -1, 0],
        @moonnav.default_config(),
      )
    }),
  )
}

///|
test "invalid configuration and projection distances are rejected" {
  let invalid : @moonnav.BuildConfig = {
    max_slope_degrees: 90,
    weld_epsilon: 0.000001,
  }
  assert_true(fails(() => @moonnav.build_navmesh([], [], invalid)))
  let mesh = square()
  assert_true(fails(() => mesh.nearest_point(v(0, 0, 0), -1)))
  assert_true(fails(() => mesh.neighbor_indices(-1)))
  assert_true(fails(() => mesh.neighbor_indices(2)))
}

///|
test "an empty mesh has no nearest surface and no path" {
  let mesh = @moonnav.build_navmesh([], [], @moonnav.default_config())
  assert_eq(mesh.triangle_count(), 0)
  assert_true(mesh.nearest_point(v(0, 0, 0), 1) is None)
  assert_true(fails(() => mesh.find_path(v(0, 0, 0), v(0, 0, 0), 1)))
}

///|
test "the complete path stays on the floor and goes around its missing tile" {
  let mesh = grid_with_hole()
  let path = mesh.find_path(v(0.2, 0, 0.2), v(2.8, 0, 2.8), 0.1)
  assert_true(path.triangle_indices.length() > 2)
  assert_eq(path.points[0], v(0.2, 0, 0.2))
  assert_true(
    @moonnav.distance(path.points[path.points.length() - 1], v(2.8, 0, 2.8)) <
    1.0e-10,
  )
  let mut measured_length = 0.0
  for i = 1; i < path.points.length(); i = i + 1 {
    let a = path.points[i - 1]
    let b = path.points[i]
    measured_length = measured_length + @moonnav.distance(a, b)
    for sample = 0; sample <= 20; sample = sample + 1 {
      let t = sample.to_double() / 20.0
      let p = v(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t,
      )
      assert_true(mesh.nearest_point(p, 0.0000001) is Some(_))
      assert_true(
        !(p.x > 1.0000001 &&
        p.x < 1.9999999 &&
        p.z > 1.0000001 &&
        p.z < 1.9999999),
      )
    }
  }
  assert_true((measured_length - path.length).abs() < 1.0e-10)
}

///|
test "ramp paths interpolate the shared edge height" {
  let mesh = @moonnav.build_navmesh(
    [v(0, 0, 0), v(1, 0, 0), v(0, 0, 1), v(1, 1, 1)],
    [0, 1, 2, 1, 3, 2],
    { max_slope_degrees: 60, weld_epsilon: 0.000001, },
  )
  let path = mesh.find_path(v(0.1, 0, 0.1), v(0.9, 0.8, 0.9), 0.01)
  assert_eq(path.triangle_indices.length(), 2)
  for point in path.points {
    assert_true(mesh.nearest_point(point, 0.0000001) is Some(_))
  }
}
