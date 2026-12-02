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
  for row in self.links {
    portals = portals + row.length()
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
    surface_area: area,
    bounds: if triangles == 0 {
      None
    } else {
      Some({ min: low, max: high, })
    },
  }
}
