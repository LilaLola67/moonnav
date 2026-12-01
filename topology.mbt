///|
fn component_labels(links : Array[Array[Portal]]) -> Array[Int32] {
  let adjacency = links.map(edges => edges.map(edge => edge.to))
  for from = 0; from < links.length(); from = from + 1 {
    for edge in links[from] {
      adjacency[edge.to].push(from)
    }
  }
  let labels = Array::make(links.length(), -1)
  let mut next_label = 0
  for root = 0; root < links.length(); root = root + 1 {
    if labels[root] >= 0 {
      continue
    }
    let queue = [root]
    labels[root] = next_label
    let mut head = 0
    while head < queue.length() {
      let current = queue[head]
      head = head + 1
      for next in adjacency[current] {
        if labels[next] < 0 {
          labels[next] = next_label
          queue.push(next)
        }
      }
    }
    next_label = next_label + 1
  }
  labels
}

///|
pub fn NavMesh::component_count(self : NavMesh) -> Int32 {
  let mut count = 0
  for label in self.components {
    if label + 1 > count {
      count = label + 1
    }
  }
  count
}

///|
pub fn NavMesh::component_id(
  self : NavMesh,
  triangle_index : Int32,
) -> Int32 raise NavError {
  guard triangle_index >= 0 && triangle_index < self.cells.length() else {
    raise InvalidQuery("Triangle index is out of range")
  }
  self.components[triangle_index]
}

///|
pub fn NavMesh::is_reachable(
  self : NavMesh,
  from : Int32,
  to : Int32,
) -> Bool raise NavError {
  if self.component_id(from) != self.component_id(to) {
    return false
  }
  let seen = Array::make(self.cells.length(), false)
  let queue = [from]
  seen[from] = true
  let mut head = 0
  while head < queue.length() {
    let current = queue[head]
    head = head + 1
    if current == to {
      return true
    }
    for edge in self.links[current] {
      if !seen[edge.to] {
        seen[edge.to] = true
        queue.push(edge.to)
      }
    }
  }
  false
}
