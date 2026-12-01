///|
test "OBJ import resolves relative indices slash references whitespace and comments" {
  let mesh = @moonnav.import_obj(
    "# floor\nv\t0 0 0\nv 2 0 0\nv 2 0 2\nv 0 0 2\no Floor\nf 1/1/1 2/2/1 3/3/1 # first\nf -4//1 -2//1 -1//1\n",
    @moonnav.default_config(),
  )
  assert_eq(mesh.triangle_count(), 2)
  assert_eq(mesh.neighbor_indices(0), [1])
  assert_true(mesh.find_path(v(1.5, 0, 0.2), v(0.2, 0, 1.5), 0.1).length > 0)
}

///|
test "OBJ malformed geometry is rejected with no partial mesh" {
  for
    source in [
      "v nope 0 0", "v 0 0", "f 0 1 2", "v 0 0 0\nf -2 -1 -1", "v 0 0 0\nf 1 1 1 1",
      "l 1 2",
    ] {
    assert_true(
      fails(() => @moonnav.import_obj(source, @moonnav.default_config())),
    )
  }
}
