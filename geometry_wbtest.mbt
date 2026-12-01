///|
test "skinny large triangles retain finite barycentric clipping" {
  let t = triangle(vec3(0, 0, 0), vec3(100000000, 0, 0), vec3(100000000, 0, 1))
  let weights = barycentric(t, vec3(75000000, 0, 0.25))
  assert_eq(weights, [0.25, 0.5, 0.25])
  assert_true(
    triangle_interval(t, vec3(50000000, 0, 1), vec3(75000000, 0, 1), 0) is None,
  )
}
