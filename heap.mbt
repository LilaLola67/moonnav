///|
priv struct OpenNode {
  node : Int32
  cost : Double
  score : Double
}

///|
fn before(a : OpenNode, b : OpenNode) -> Bool {
  a.score < b.score || (a.score == b.score && a.node < b.node)
}

///|
fn heap_push(heap : Array[OpenNode], item : OpenNode) -> Unit {
  heap.push(item)
  let mut i = heap.length() - 1
  while i > 0 {
    let parent = (i - 1) / 2
    if !before(item, heap[parent]) {
      break
    }
    heap[i] = heap[parent]
    i = parent
  }
  heap[i] = item
}

///|
fn heap_pop(heap : Array[OpenNode]) -> OpenNode? {
  if heap.is_empty() {
    return None
  }
  let root = heap[0]
  let last = match heap.pop() {
    Some(last) => last
    None => return None
  }
  if !heap.is_empty() {
    let mut i = 0
    while i * 2 + 1 < heap.length() {
      let mut child = i * 2 + 1
      if child + 1 < heap.length() && before(heap[child + 1], heap[child]) {
        child = child + 1
      }
      if !before(heap[child], last) {
        break
      }
      heap[i] = heap[child]
      i = child
    }
    heap[i] = last
  }
  Some(root)
}
