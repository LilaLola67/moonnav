///|
test "fixed geometric regression fixtures preserve expected reachability" {
  for fixture in @fixtures.all() {
    let mesh = @nav.bake_triangles(
      fixture.geometry,
      fixture.config,
      fixture.areas,
    ).with_connections(fixture.connections)
    for spec in fixture.queries {
      let costs = Array::make(64, 1.0)
      costs[2] = spec.area_cost
      let actual = try {
        let path = mesh.find_path_with_options(
          spec.start,
          spec.goal,
          spec.projection,
          {
            ..@nav.default_polygon_query_options(),
            blocked_areas: if spec.blocked_area == 0 {
              []
            } else {
              [spec.blocked_area]
            },
            area_costs: costs,
          },
        )
        assert_true(path.points.length() >= 2)
        true
      } catch {
        @nav.NavError::NoPath => false
        error => raise error
      }
      assert_eq(actual, spec.expected, msg=fixture.id)
    }
  }
}
