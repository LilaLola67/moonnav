///|
test "search budgets terminate long queries without changing later searches" {
  let mesh = grid_with_hole()
  assert_true(
    fails(() => {
      mesh.find_path_limited(
        v(0.2, 0, 0.2),
        v(2.8, 0, 2.8),
        0.1,
        @moonnav.default_query_options(),
        1,
      )
    }),
  )
  assert_true(
    fails(() => {
      mesh.find_path_limited(
        v(0.2, 0, 0.2),
        v(2.8, 0, 2.8),
        0.1,
        @moonnav.default_query_options(),
        0,
      )
    }),
  )
  let full = mesh.find_path_limited(
    v(0.2, 0, 0.2),
    v(2.8, 0, 2.8),
    0.1,
    @moonnav.default_query_options(),
    100,
  )
  assert_eq(
    full.triangle_indices,
    mesh.find_path(v(0.2, 0, 0.2), v(2.8, 0, 2.8), 0.1).triangle_indices,
  )
}
