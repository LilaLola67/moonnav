// Altered distance-driven watershed with plateau flooding and constrained
// merging. Reference: RecastRegion.cpp, notice in licenses/recast-source.txt.

///|
fn region_root(parents : Array[Int32], value : Int32) -> Int32 {
  let mut root = value
  while parents[root] != root {
    root = parents[root]
  }
  let mut i = value
  while parents[i] != i {
    let next = parents[i]
    parents[i] = root
    i = next
  }
  root
}

///|
/// Erode for radius, discard small disconnected islands, flood descending
/// distance plateaus and merge adjacent small basins without crossing areas
/// or placing overlapping floors into the same projected region.
pub fn CompactHeightfield::build_regions(
  self : CompactHeightfield,
  config : RegionConfig,
  area_ids : Array[Int32],
) -> RegionField raise NavError {
  let radius = validate_region_config(config, self.grid)
  let count = self.spans.length()
  guard area_ids.is_empty() || area_ids.length() == count else {
    raise InvalidQuery("Area array must be empty or match compact span count")
  }
  guard count <= config.max_work else { raise BudgetExceeded }
  let budget : VoxelBudget = { work: count, spans: 0, }
  let areas = if area_ids.is_empty() {
    Array::make(count, 1)
  } else {
    area_ids.copy()
  }
  for area in areas {
    guard area >= 0 && area <= 63 else {
      raise InvalidQuery("Area IDs must be in [0, 63]")
    }
  }
  let active = areas.map(a => a != 0)
  let erosion = self.chamfer(active, areas, false, budget, config.max_work)
  let mut eroded = 0
  for i = 0; i < count; i = i + 1 {
    if active[i] && erosion[i] < radius * 2 {
      active[i] = false
      eroded = eroded + 1
    }
  }
  let visited = Array::make(count, false)
  let mut removed = 0
  for seed = 0; seed < count; seed = seed + 1 {
    if !active[seed] || visited[seed] {
      continue
    }
    let island = [seed]
    visited[seed] = true
    let mut cursor = 0
    while cursor < island.length() {
      let i = island[cursor]
      cursor = cursor + 1
      voxel_charge(budget, config.max_work)
      for j in self.links[i] {
        voxel_charge(budget, config.max_work)
        if active[j] && !visited[j] {
          visited[j] = true
          island.push(j)
        }
      }
    }
    if island.length() < config.min_region_area {
      for i in island {
        active[i] = false
        removed = removed + 1
      }
    }
  }
  let distances = self.chamfer(active, areas, true, budget, config.max_work)
  let labels = Array::make(count, 0)
  let processed = Array::make(count, false)
  let parents = [0]
  let sizes = [0]
  let region_areas = [0]
  let footprints : Array[Map[Int32, Bool]] = [Map([])]
  let queue : Array[OpenNode] = []
  for i = 0; i < count; i = i + 1 {
    voxel_charge(budget, config.max_work)
    if active[i] {
      heap_push(queue, { node: i, cost: 0, score: -distances[i].to_double(), })
    }
  }
  while heap_pop(queue) is Some(entry) {
    voxel_charge(budget, config.max_work)
    let seed = entry.node
    if processed[seed] {
      continue
    }
    let group = [seed]
    let columns : Map[Int32, Bool] = Map([])
    columns.set(self.spans[seed].x + self.spans[seed].z * self.grid.width, true)
    processed[seed] = true
    let candidates : Map[Int32, Int32] = Map([])
    let mut cursor = 0
    while cursor < group.length() {
      let i = group[cursor]
      cursor = cursor + 1
      for j in self.links[i] {
        voxel_charge(budget, config.max_work)
        if !active[j] || areas[j] != areas[seed] {
          continue
        }
        if labels[j] > 0 {
          let old = candidates.get(labels[j]).unwrap_or(0)
          candidates.set(labels[j], old + 1)
        } else if !processed[j] && distances[j] == distances[seed] {
          let key = self.spans[j].x + self.spans[j].z * self.grid.width
          if columns.get(key) is None {
            columns.set(key, true)
            processed[j] = true
            group.push(j)
          }
        }
      }
    }
    let mut selected = 0
    let mut best = -1
    for region, shared in candidates {
      let mut overlap = false
      for key, _ in columns {
        voxel_charge(budget, config.max_work)
        if footprints[region].get(key) is Some(_) {
          overlap = true
          break
        }
      }
      if !overlap && (shared > best || (shared == best && region < selected)) {
        selected = region
        best = shared
      }
    }
    if selected == 0 {
      guard parents.length() <= config.max_regions else { raise BudgetExceeded }
      selected = parents.length()
      parents.push(selected)
      sizes.push(0)
      region_areas.push(areas[seed])
      footprints.push(Map([]))
    }
    for i in group {
      labels[i] = selected
      sizes[selected] = sizes[selected] + 1
      footprints[selected].set(
        self.spans[i].x + self.spans[i].z * self.grid.width,
        true,
      )
    }
  }
  let adjacency : Array[Array[Int32]] = Array::makei(parents.length(), _ => [])
  let seen_edges : Map[(Int32, Int32), Bool] = Map([])
  for i = 0; i < count; i = i + 1 {
    if labels[i] == 0 {
      continue
    }
    for j in self.links[i] {
      voxel_charge(budget, config.max_work)
      let a = labels[i]
      let b = labels[j]
      if b == 0 || a == b || seen_edges.get((a, b)) is Some(_) {
        continue
      }
      seen_edges.set((a, b), true)
      adjacency[a].push(b)
    }
  }
  for original = 1; original < parents.length(); original = original + 1 {
    let source = region_root(parents, original)
    if source != original || sizes[source] > config.merge_region_area {
      continue
    }
    let mut target = 0
    for old in adjacency[source] {
      voxel_charge(budget, config.max_work)
      let candidate = region_root(parents, old)
      if candidate == source || region_areas[candidate] != region_areas[source] {
        continue
      }
      let mut overlap = false
      for key, _ in footprints[source] {
        voxel_charge(budget, config.max_work)
        if footprints[candidate].get(key) is Some(_) {
          overlap = true
          break
        }
      }
      if !overlap &&
        (
          target == 0 ||
          sizes[candidate] > sizes[target] ||
          (sizes[candidate] == sizes[target] && candidate < target)
        ) {
        target = candidate
      }
    }
    if target > 0 {
      parents[source] = target
      sizes[target] = sizes[target] + sizes[source]
      for key, _ in footprints[source] {
        voxel_charge(budget, config.max_work)
        footprints[target].set(key, true)
      }
      for neighbor in adjacency[source] {
        voxel_charge(budget, config.max_work)
        adjacency[target].push(neighbor)
      }
      footprints[source].clear()
      adjacency[source].clear()
    }
  }
  let remap : Map[Int32, Int32] = Map([])
  let mut regions = 0
  for i = 0; i < count; i = i + 1 {
    voxel_charge(budget, config.max_work)
    if labels[i] == 0 {
      continue
    }
    let root = region_root(parents, labels[i])
    let id = match remap.get(root) {
      Some(id) => id
      None => {
        regions = regions + 1
        remap.set(root, regions)
        regions
      }
    }
    labels[i] = id
  }
  {
    compact: self,
    config,
    labels,
    areas,
    distances,
    build_stats: {
      input_spans: count,
      eroded_spans: eroded,
      removed_island_spans: removed,
      regions,
    },
  }
}
