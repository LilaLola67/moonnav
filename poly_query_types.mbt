///|
#derive(Eq, Debug)
pub(all) struct PolygonPoint {
  point : Vec3
  polygon_index : Int32
  distance : Double
}

///|
#derive(Debug)
pub(all) struct PolygonQueryOptions {
  blocked_polygons : Array[Int32]
  blocked_areas : Array[Int32]
  area_costs : Array[Double]
  max_expansions : Int32
  max_work : Int32
}

///|
pub fn default_polygon_query_options() -> PolygonQueryOptions {
  {
    blocked_polygons: [],
    blocked_areas: [],
    area_costs: [],
    max_expansions: 1000000,
    max_work: 100000000,
  }
}

///|
#derive(Debug, @json.ToJson)
pub(all) struct NavPath {
  polygon_indices : Array[Int32]
  points : Array[Vec3]
  off_mesh_segments : Array[Int32]
  step_segments : Array[Int32]
  length : Double
  search_cost : Double
}

///|
fn PolygonNavMesh::validate_query(
  self : PolygonNavMesh,
  options : PolygonQueryOptions,
) -> Array[Bool] raise NavError {
  guard options.max_expansions > 0 &&
    options.max_expansions <= 1000000000 &&
    options.max_work > 0 &&
    options.max_work <= 1000000000 else {
    raise InvalidQuery("Invalid polygon query budget")
  }
  guard options.area_costs.is_empty() || options.area_costs.length() == 64 else {
    raise InvalidQuery("Area costs must be empty or contain 64 entries")
  }
  for cost in options.area_costs {
    guard finite(cost) && cost >= 1 && cost <= 1000000 else {
      raise InvalidQuery("Area costs must be finite and in [1, 1e6]")
    }
  }
  let areas = Array::make(64, false)
  for area in options.blocked_areas {
    guard area >= 0 && area < 64 else {
      raise InvalidQuery("Blocked area ID is out of range")
    }
    areas[area] = true
  }
  let blocked = self.polygons.map(p => areas[p.area])
  for index in options.blocked_polygons {
    guard index >= 0 && index < blocked.length() else {
      raise InvalidQuery("Blocked polygon is out of range")
    }
    blocked[index] = true
  }
  blocked
}

///|
fn poly_center(poly : NavPolygon) -> Vec3 {
  let mut x = 0.0
  let mut y = 0.0
  let mut z = 0.0
  for v in poly.vertices {
    x = x + v.x
    y = y + v.y
    z = z + v.z
  }
  let n = poly.vertices.length().to_double()
  vec3(x / n, y / n, z / n)
}

///|
fn xz_area(a : Vec3, b : Vec3, c : Vec3) -> Double {
  (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
}

///|
fn same_xz(a : Vec3, b : Vec3) -> Bool {
  a.x == b.x && a.z == b.z
}

///|
fn PolygonNavMesh::project(
  self : PolygonNavMesh,
  point : Vec3,
  max_distance : Double,
  budget : VoxelBudget,
  limit : Int32,
) -> PolygonPoint? raise NavError {
  guard valid_point(point) &&
    finite(max_distance) &&
    max_distance >= 0 &&
    max_distance <= 1000000000 else {
    raise InvalidQuery("Invalid polygon projection point or radius")
  }
  let mut best : PolygonPoint? = None
  let mut squared = max_distance * max_distance
  for i = 0; i < self.details.length(); i = i + 1 {
    for t in self.details[i] {
      voxel_charge(budget, limit)
      let candidate = closest_point(t, point)
      let d = squared_distance(candidate, point)
      if d <= squared && (best is None || d < squared) {
        best = Some({ point: candidate, polygon_index: i, distance: d.sqrt(), })
        squared = d
      }
    }
  }
  best
}

///|
pub fn PolygonNavMesh::nearest_point(
  self : PolygonNavMesh,
  point : Vec3,
  max_distance : Double,
) -> PolygonPoint? raise NavError {
  self.project(point, max_distance, { work: 0, spans: 0, }, 100000000)
}

///|
pub fn PolygonNavMesh::is_reachable(
  self : PolygonNavMesh,
  start : Int32,
  goal : Int32,
) -> Bool raise NavError {
  guard start >= 0 &&
    start < self.polygons.length() &&
    goal >= 0 &&
    goal < self.polygons.length() else {
    raise InvalidQuery("Polygon index is out of range")
  }
  let seen = Array::make(self.polygons.length(), false)
  let queue = [start]
  seen[start] = true
  let mut cursor = 0
  while cursor < queue.length() {
    let i = queue[cursor]
    cursor = cursor + 1
    if i == goal {
      return true
    }
    for portal in self.links[i] {
      if !seen[portal.to] {
        seen[portal.to] = true
        queue.push(portal.to)
      }
    }
  }
  false
}

///|
pub fn PolygonNavMesh::with_connections(
  self : PolygonNavMesh,
  connections : Array[OffMeshConnection],
) -> PolygonNavMesh raise NavError {
  let links = self.links.map(row => row.copy())
  let budget : VoxelBudget = { work: 0, spans: 0, }
  for connection in connections {
    let first = match
      self.project(
        connection.start,
        connection.max_snap_distance,
        budget,
        self.config.max_work,
      ) {
      Some(p) => p
      None =>
        raise InvalidQuery("Off-mesh entry does not project onto the mesh")
    }
    let last = match
      self.project(
        connection.end,
        connection.max_snap_distance,
        budget,
        self.config.max_work,
      ) {
      Some(p) => p
      None => raise InvalidQuery("Off-mesh exit does not project onto the mesh")
    }
    guard first.polygon_index != last.polygon_index else {
      raise InvalidQuery("Off-mesh endpoints must belong to different polygons")
    }
    links[first.polygon_index].push({
      to: last.polygon_index,
      a: first.point,
      b: first.point,
      landing_a: last.point,
      landing_b: last.point,
      off_mesh: true,
    })
    if connection.bidirectional {
      links[last.polygon_index].push({
        to: first.polygon_index,
        a: last.point,
        b: last.point,
        landing_a: first.point,
        landing_b: first.point,
        off_mesh: true,
      })
    }
  }
  { ..self, links, }
}
