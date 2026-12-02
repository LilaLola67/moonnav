///|
pub fn PolygonNavMesh::find_path(
  self : PolygonNavMesh,
  start : Vec3,
  goal : Vec3,
  projection_distance : Double,
) -> NavPath raise NavError {
  self.find_path_with_options(
    start,
    goal,
    projection_distance,
    default_polygon_query_options(),
  )
}

///|
pub fn PolygonNavMesh::find_path_with_options(
  self : PolygonNavMesh,
  start : Vec3,
  goal : Vec3,
  projection_distance : Double,
  options : PolygonQueryOptions,
) -> NavPath raise NavError {
  let blocked = self.validate_query(options)
  let budget : VoxelBudget = { work: 0, spans: 0, }
  let first = match
    self.project(start, projection_distance, budget, options.max_work) {
    Some(p) => p
    None => raise NoPath
  }
  let last = match
    self.project(goal, projection_distance, budget, options.max_work) {
    Some(p) => p
    None => raise NoPath
  }
  guard !blocked[first.polygon_index] && !blocked[last.polygon_index] else {
    raise NoPath
  }
  let count = self.polygons.length()
  let centers = self.polygons.map(poly_center)
  let g = Array::make(count, 1.0e300)
  let parents = Array::make(count, -1)
  let parent_portals : Array[PolyPortal?] = Array::make(count, None)
  let closed = Array::make(count, false)
  let queue : Array[OpenNode] = []
  g[first.polygon_index] = 0
  heap_push(queue, {
    node: first.polygon_index,
    cost: 0,
    score: distance(centers[first.polygon_index], centers[last.polygon_index]),
  })
  let mut expanded = 0
  let mut found = false
  while heap_pop(queue) is Some(entry) {
    voxel_charge(budget, options.max_work)
    let i = entry.node
    if closed[i] || entry.cost != g[i] {
      continue
    }
    guard expanded < options.max_expansions else { raise BudgetExceeded }
    expanded = expanded + 1
    if i == last.polygon_index {
      found = true
      break
    }
    closed[i] = true
    for portal in self.links[i] {
      voxel_charge(budget, options.max_work)
      let j = portal.to
      if blocked[j] || closed[j] {
        continue
      }
      let multiplier = if options.area_costs.is_empty() {
        1.0
      } else {
        (
          options.area_costs[self.polygons[i].area] +
          options.area_costs[self.polygons[j].area]
        ) /
        2
      }
      let cost = if portal.off_mesh {
        distance(centers[i], portal.a) +
        distance(portal.a, portal.landing_a) +
        distance(portal.landing_a, centers[j])
      } else {
        distance(centers[i], centers[j])
      }
      let candidate = g[i] + cost * multiplier
      if candidate < g[j] {
        g[j] = candidate
        parents[j] = i
        parent_portals[j] = Some(portal)
        heap_push(queue, {
          node: j,
          cost: candidate,
          score: candidate + distance(centers[j], centers[last.polygon_index]),
        })
      }
    }
  }
  guard found else { raise NoPath }
  let corridor : Array[Int32] = []
  let mut cursor = last.polygon_index
  while cursor >= 0 {
    corridor.push(cursor)
    cursor = parents[cursor]
  }
  corridor.rev_in_place()
  let points : Array[Vec3] = []
  let steps : Array[Int32] = []
  let off_mesh : Array[Int32] = []
  let mut block_start = first.point
  let block_polygons = [corridor[0]]
  let block_portals : Array[PolyPortal] = []
  for i = 1; i < corridor.length(); i = i + 1 {
    let portal = match parent_portals[corridor[i]] {
      Some(portal) => portal
      None => raise InvalidMesh("Missing polygon parent portal")
    }
    if portal.off_mesh {
      self.ground_block(
        block_start,
        portal.a,
        block_polygons,
        block_portals,
        points,
        steps,
        budget,
        options.max_work,
      )
      let index = points.length() - 1
      append_distinct(points, portal.landing_a)
      if points.length() - 1 > index {
        off_mesh.push(index)
      }
      block_start = portal.landing_a
      block_polygons.clear()
      block_portals.clear()
      block_polygons.push(corridor[i])
    } else {
      block_polygons.push(corridor[i])
      block_portals.push(portal)
    }
  }
  self.ground_block(
    block_start,
    last.point,
    block_polygons,
    block_portals,
    points,
    steps,
    budget,
    options.max_work,
  )
  let mut length = 0.0
  for i = 1; i < points.length(); i = i + 1 {
    length = length + distance(points[i - 1], points[i])
  }
  {
    polygon_indices: corridor,
    points,
    off_mesh_segments: off_mesh,
    step_segments: steps,
    length,
    search_cost: g[last.polygon_index],
  }
}
