// Altered MoonBit distance/erosion implementation inspired by Recast v1.6.0.
// Original copyright and zlib notice: licenses/recast-source.txt.

///|
fn CompactHeightfield::direction(
  self : CompactHeightfield,
  a : Int32,
  b : Int32,
) -> Int32 {
  let p = self.spans[a]
  let q = self.spans[b]
  if q.x < p.x {
    0
  } else if q.z > p.z {
    1
  } else if q.x > p.x {
    2
  } else {
    3
  }
}

///|
fn CompactHeightfield::chamfer(
  self : CompactHeightfield,
  active : Array[Bool],
  areas : Array[Int32],
  area_boundaries : Bool,
  budget : VoxelBudget,
  max_work : Int32,
) -> Array[Int32] raise NavError {
  let distances = Array::make(self.spans.length(), 100000000)
  let queue : Array[OpenNode] = []
  for i = 0; i < self.spans.length(); i = i + 1 {
    voxel_charge(budget, max_work)
    if !active[i] {
      distances[i] = 0
      continue
    }
    let present = Array::make(4, false)
    for j in self.links[i] {
      voxel_charge(budget, max_work)
      if active[j] && (!area_boundaries || areas[i] == areas[j]) {
        present[self.direction(i, j)] = true
      }
    }
    if present.iter().any(v => !v) {
      distances[i] = 0
      heap_push(queue, { node: i, cost: 0, score: 0, })
    }
  }
  while heap_pop(queue) is Some(entry) {
    voxel_charge(budget, max_work)
    let i = entry.node
    if entry.cost != distances[i].to_double() {
      continue
    }
    for j in self.links[i] {
      voxel_charge(budget, max_work)
      if !active[j] || (area_boundaries && areas[i] != areas[j]) {
        continue
      }
      let candidate = distances[i] + 2
      if candidate < distances[j] {
        distances[j] = candidate
        heap_push(queue, {
          node: j,
          cost: candidate.to_double(),
          score: candidate.to_double(),
        })
      }
      let direction = self.direction(i, j)
      for k in self.links[j] {
        voxel_charge(budget, max_work)
        if !active[k] || (area_boundaries && areas[i] != areas[k]) {
          continue
        }
        let next = self.direction(j, k)
        if direction % 2 == next % 2 {
          continue
        }
        let diagonal = distances[i] + 3
        if diagonal < distances[k] {
          distances[k] = diagonal
          heap_push(queue, {
            node: k,
            cost: diagonal.to_double(),
            score: diagonal.to_double(),
          })
        }
      }
    }
  }
  distances
}
