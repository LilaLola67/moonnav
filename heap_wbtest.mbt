///|
test "priority queue orders independent scores and resolves ties by triangle" {
  let queue : Array[OpenNode] = []
  for i = 30; i >= 0; i = i - 1 {
    heap_push(queue, { node: i, cost: 0, score: (i / 3).to_double(), })
  }
  for expected = 0; expected <= 30; expected = expected + 1 {
    match heap_pop(queue) {
      Some(item) => assert_eq(item.node, expected)
      None => fail("Queue ended early")
    }
  }
  assert_true(heap_pop(queue) is None)
}
