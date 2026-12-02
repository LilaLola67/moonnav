///|
#derive(Eq, Debug, @json.ToJson)
pub(all) struct MeshBounds {
  min : Vec3
  max : Vec3
}

///|
#derive(Debug)
pub(all) struct MeshDiagnostics {
  bounds : MeshBounds?
  surface_area : Double
  boundary_edges : Int32
  shared_edges : Int32
  components : Int32
  triangles : Int32
}

///|
/// Statistics of the retained, welded navigation surface in world units.
pub fn NavMesh::diagnostics(self : NavMesh) -> MeshDiagnostics {
  let mut bounds : MeshBounds? = None
  let mut area = 0.0
  let mut shared = 0
  for i = 0; i < self.cells.length(); i = i + 1 {
    let t = self.cells[i]
    let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
    area = area + dot(normal, normal).sqrt() / 2.0
    for edge in self.links[i] {
      if !edge.off_mesh {
        shared = shared + 1
      }
    }
    for p in [t.a, t.b, t.c] {
      bounds = match bounds {
        None => Some({ min: p, max: p, })
        Some(b) =>
          Some({
            min: vec3(
              if p.x < b.min.x {
                p.x
              } else {
                b.min.x
              },
              if p.y < b.min.y {
                p.y
              } else {
                b.min.y
              },
              if p.z < b.min.z {
                p.z
              } else {
                b.min.z
              },
            ),
            max: vec3(
              if p.x > b.max.x {
                p.x
              } else {
                b.max.x
              },
              if p.y > b.max.y {
                p.y
              } else {
                b.max.y
              },
              if p.z > b.max.z {
                p.z
              } else {
                b.max.z
              },
            ),
          })
      }
    }
  }
  {
    bounds,
    surface_area: area,
    boundary_edges: self.cells.length() * 3 - shared,
    shared_edges: shared / 2,
    components: self.component_count(),
    triangles: self.cells.length(),
  }
}
