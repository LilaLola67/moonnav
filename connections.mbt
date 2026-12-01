///|
/// Explicit point-agent transition, such as a jump or ladder. The application
/// executes the marked movement segment; it is not a walkable surface.
#derive(Debug)
pub(all) struct OffMeshConnection {
  start : Vec3
  end : Vec3
  max_snap_distance : Double
  bidirectional : Bool
}

///|
/// Return an independent graph; the original mesh remains unchanged.
pub fn NavMesh::with_connections(
  self : NavMesh,
  connections : Array[OffMeshConnection],
) -> NavMesh raise NavError {
  let links = self.links.map(edges => edges.copy())
  for connection in connections {
    let from = match
      self.nearest_point(connection.start, connection.max_snap_distance) {
      Some(p) => p
      None => raise InvalidQuery("Off-mesh start cannot be projected")
    }
    let to = match
      self.nearest_point(connection.end, connection.max_snap_distance) {
      Some(p) => p
      None => raise InvalidQuery("Off-mesh end cannot be projected")
    }
    guard from.triangle_index != to.triangle_index else {
      raise InvalidQuery("An off-mesh connection must join different triangles")
    }
    links[from.triangle_index].push({
      to: to.triangle_index,
      a: from.point,
      b: to.point,
      off_mesh: true,
    })
    if connection.bidirectional {
      links[to.triangle_index].push({
        to: from.triangle_index,
        a: to.point,
        b: from.point,
        off_mesh: true,
      })
    }
  }
  {
    cells: self.cells.copy(),
    links,
    stats: self.stats,
    components: component_labels(links),
  }
}
