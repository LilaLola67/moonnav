///|
test "visibility smoothing removes unnecessary crossings on a flat floor" {
  let mesh = square()
  let raw = mesh.find_path(v(1.8, 0, 0.2), v(0.2, 0, 1.8), 0.01)
  let smooth = mesh.simplify_path(raw, 0.0000001)
  assert_eq(smooth.points.length(), 2)
  assert_true(
    (smooth.length -
    @moonnav.distance(raw.points[0], raw.points[raw.points.length() - 1])).abs() <
    0.000000001,
  )
}

///|
test "smoothing preserves hole avoidance and endpoints while shortening the path" {
  let mesh = grid_with_hole()
  let raw = mesh.find_path(v(0.2, 0, 0.2), v(2.8, 0, 2.8), 0.1)
  let smooth = mesh.simplify_path(raw, 0.0000001)
  assert_true(smooth.length <= raw.length)
  assert_true(smooth.points.length() > 2)
  assert_eq(smooth.points[0], raw.points[0])
  assert_eq(
    smooth.points[smooth.points.length() - 1],
    raw.points[raw.points.length() - 1],
  )
  for i = 1; i < smooth.points.length(); i = i + 1 {
    let a = smooth.points[i - 1]
    let b = smooth.points[i]
    for j = 1; j < 20; j = j + 1 {
      let t = j.to_double() / 20.0
      let x = a.x + (b.x - a.x) * t
      let z = a.z + (b.z - a.z) * t
      assert_true(
        !(x > 1.000001 && x < 1.999999 && z > 1.000001 && z < 1.999999),
      )
    }
  }
}

///|
test "smoothing validates untrusted corridor indices" {
  let invalid : @moonnav.SurfacePath = {
    triangle_indices: [-1],
    points: [v(0, 0, 0)],
    length: 0,
    off_mesh_segments: [],
  }
  assert_true(fails(() => square().simplify_path(invalid, 0.0000001)))
}
