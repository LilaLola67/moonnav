///|
/// Costs belong to filtered navigation triangle indices, not source indices.
/// An empty cost array means a uniform cost of one.
#derive(Debug)
pub(all) struct QueryOptions {
  blocked_triangles : Array[Int32]
  traversal_costs : Array[Double]
}

///|
pub fn default_query_options() -> QueryOptions {
  { blocked_triangles: [], traversal_costs: [], }
}

///|
fn NavMesh::validate_options(
  self : NavMesh,
  options : QueryOptions,
) -> Array[Bool] raise NavError {
  guard options.traversal_costs.is_empty() ||
    options.traversal_costs.length() == self.cells.length() else {
    raise InvalidQuery(
      "Traversal costs must be empty or match the triangle count",
    )
  }
  for cost in options.traversal_costs {
    guard finite(cost) && cost >= 1.0 && cost <= 1000000.0 else {
      raise InvalidQuery("Traversal costs must be finite and in [1, 1e6]")
    }
  }
  let blocked = Array::make(self.cells.length(), false)
  for index in options.blocked_triangles {
    guard index >= 0 && index < blocked.length() else {
      raise InvalidQuery("Blocked triangle index is out of range")
    }
    blocked[index] = true
  }
  blocked
}
