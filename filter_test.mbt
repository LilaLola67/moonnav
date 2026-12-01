///|
test "filters reroute around blocked triangles without changing the mesh" {
  let mesh = grid_with_hole()
  let a = v(0.2, 0, 0.2)
  let b = v(2.8, 0, 2.8)
  let original = mesh.find_path(a, b, 0.1)
  let blocked = original.triangle_indices[2]
  let rerouted = mesh.find_path_with_options(a, b, 0.1, {
    blocked_triangles: [blocked],
    traversal_costs: [],
  })
  assert_true(!rerouted.triangle_indices.contains(blocked))
  assert_eq(
    mesh.find_path(a, b, 0.1).triangle_indices,
    original.triangle_indices,
  )
}

///|
test "high traversal costs prefer the alternative corridor" {
  let mesh = grid_with_hole()
  let original = mesh.find_path(v(0.2, 0, 0.2), v(2.8, 0, 2.8), 0.1)
  let expensive = original.triangle_indices[2]
  let costs = Array::make(mesh.triangle_count(), 1.0)
  costs[expensive] = 1000.0
  let path = mesh.find_path_with_options(v(0.2, 0, 0.2), v(2.8, 0, 2.8), 0.1, {
    blocked_triangles: [],
    traversal_costs: costs,
  })
  assert_true(!path.triangle_indices.contains(expensive))
}

///|
test "filters validate indices costs and blocked endpoints" {
  let mesh = square()
  assert_true(
    fails(() => {
      mesh.find_path_with_options(v(1.5, 0, 0.2), v(1.5, 0, 0.8), 0.1, {
        blocked_triangles: [0],
        traversal_costs: [],
      })
    }),
  )
  assert_true(
    fails(() => {
      mesh.find_path_with_options(v(0, 0, 0), v(1, 0, 1), 0.1, {
        blocked_triangles: [8],
        traversal_costs: [],
      })
    }),
  )
  assert_true(
    fails(() => {
      mesh.find_path_with_options(v(0, 0, 0), v(1, 0, 1), 0.1, {
        blocked_triangles: [],
        traversal_costs: [0.5, 1.0],
      })
    }),
  )
}
