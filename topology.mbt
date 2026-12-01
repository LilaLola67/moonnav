///|
fn component_labels(links : Array[Array[Portal]]) -> Array[Int32] {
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
      for edge in links[current] {
        if labels[edge.to] < 0 {
          labels[edge.to] = next_label
          queue.push(edge.to)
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
  self.component_id(from) == self.component_id(to)
}
