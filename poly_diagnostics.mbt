///|
#derive(Debug, @json.ToJson)
pub(all) struct PolygonDiagnostics {
  polygons : Int32
  regions : Int32
  contours : Int32
  holes : Int32
  detail_triangles : Int32
  directed_portals : Int32
  walkable_spans : Int32
  components : Int32
  boundary_length : Double
  surface_area : Double
  bounds : MeshBounds?
}

///|
pub fn PolygonNavMesh::diagnostics(self : PolygonNavMesh) -> PolygonDiagnostics {
  let mut low = vec3(1000000000000, 1000000000000, 1000000000000)
  let mut high = vec3(-1000000000000, -1000000000000, -1000000000000)
  let mut area = 0.0
  let mut triangles = 0
  let mut portals = 0
  let mut perimeter = 0.0
  for i = 0; i < self.field.labels.length(); i = i + 1 {
    if self.field.labels[i] == 0 {
      continue
    }
    let present = [false, false, false, false]
    for j in self.field.compact.links[i] {
      if self.field.labels[j] != 0 {
        present[self.field.compact.direction(i, j)] = true
      }
    }
    for connected in present {
      if !connected {
        perimeter = perimeter + self.field.compact.grid.cell_size
      }
    }
  }
  for row in self.links {
    portals = portals + row.length()
  }
  let visited = Array::make(self.polygons.length(), false)
  let mut components = 0
  let queue : Array[Int32] = []
  for seed = 0; seed < visited.length(); seed = seed + 1 {
    if visited[seed] {
      continue
    }
    components = components + 1
    visited[seed] = true
    queue.clear()
    queue.push(seed)
    let mut cursor = 0
    while cursor < queue.length() {
      let index = queue[cursor]
      cursor = cursor + 1
      for portal in self.links[index] {
        if !portal.off_mesh && !visited[portal.to] {
          visited[portal.to] = true
          queue.push(portal.to)
        }
      }
    }
  }
  for faces in self.details {
    for t in faces {
      triangles = triangles + 1
      let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
      area = area + dot(normal, normal).sqrt() / 2
      for p in [t.a, t.b, t.c] {
        low = vec3(
          @cmp.minimum(low.x, p.x),
          @cmp.minimum(low.y, p.y),
          @cmp.minimum(low.z, p.z),
        )
        high = vec3(
          @cmp.maximum(high.x, p.x),
          @cmp.maximum(high.y, p.y),
          @cmp.maximum(high.z, p.z),
        )
      }
    }
  }
  {
    polygons: self.polygons.length(),
    regions: self.field.build_stats.regions,
    contours: self.contours.length(),
    holes: self.contours.filter(c => c.hole).length(),
    detail_triangles: triangles,
    directed_portals: portals,
    walkable_spans: self.field.labels.filter(id => id > 0).length(),
    components,
    boundary_length: @cmp.maximum(0.0, perimeter),
    surface_area: area,
    bounds: if triangles == 0 {
      None
    } else {
      Some({ min: low, max: high, })
    },
  }
}
