///|
fn run() -> Unit raise {
  let results : Array[Json] = []
  for fixture in @fixtures.all() {
    let solid = @nav.VoxelHeightfield::from_triangles(
      fixture.geometry,
      fixture.config.voxel,
    )
    let compact = solid.compact()
    let grid = solid.info()
    let raw_spans : Array[Array[Int32]] = []
    for z = 0; z < grid.depth; z = z + 1 {
      for x = 0; x < grid.width; x = x + 1 {
        for span in solid.column(x, z) {
          raw_spans.push([
            x,
            z,
            span.min,
            span.max,
            if span.walkable {
              1
            } else {
              0
            },
          ])
        }
      }
    }
    let neighbors : Array[Array[Int32]] = []
    for i = 0; i < compact.span_count(); i = i + 1 {
      neighbors.push(compact.neighbor_indices(i))
    }
    let mesh = @nav.bake_triangles(
      fixture.geometry,
      fixture.config,
      fixture.areas,
    ).with_connections(fixture.connections)
    let queries : Array[Json] = []
    for spec in fixture.queries {
      let costs = Array::make(64, 1.0)
      costs[2] = spec.area_cost
      let options = {
        ..@nav.default_polygon_query_options(),
        blocked_areas: if spec.blocked_area == 0 {
          []
        } else {
          [spec.blocked_area]
        },
        area_costs: costs,
      }
      let actual : Json = try {
        let path = mesh.find_path_with_options(
          spec.start,
          spec.goal,
          spec.projection,
          options,
        )
        { "ok": true, "path": @json.to_json(path) }
      } catch {
        @nav.NavError::NoPath => { "ok": false, "status": "NoPath" }
        error => raise error
      }
      queries.push({ "spec": @json.to_json(spec), "actual": actual })
    }
    let connections : Array[Json] = fixture.connections.map(c => {
      "start": @json.to_json(c.start),
      "end": @json.to_json(c.end),
      "radius": c.max_snap_distance,
      "bidirectional": c.bidirectional,
    })
    results.push({
      "id": fixture.id,
      "config": @json.to_json(fixture.config),
      "geometry": @json.to_json(fixture.geometry),
      "areas": @json.to_json(fixture.areas),
      "connections": @json.to_json(connections),
      "solid": @json.to_json(raw_spans),
      "compact": @json.to_json(compact.spans()),
      "compact_links": @json.to_json(neighbors),
      "mesh": @json.parse(mesh.encode()),
      "queries": @json.to_json(queries),
    })
  }
  println(@json.to_json(results).stringify())
}

///|
fn main {
  run() catch {
    error => abort("Fixture verification failed: \{error}")
  }
}
