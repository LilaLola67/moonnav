///|
fn rectangle(
  x0 : Double,
  z0 : Double,
  x1 : Double,
  z1 : Double,
) -> Array[@nav.Triangle] {
  [
    @nav.triangle(
      @nav.vec3(x0, 0, z0),
      @nav.vec3(x0, 0, z1),
      @nav.vec3(x1, 0, z1),
    ),
    @nav.triangle(
      @nav.vec3(x0, 0, z0),
      @nav.vec3(x1, 0, z1),
      @nav.vec3(x1, 0, z0),
    ),
  ]
}

///|
fn example() -> Unit raise {
  let geometry = rectangle(0, 0, 12, 4)
  for t in rectangle(0, 8, 12, 12) {
    geometry.push(t)
  }
  for t in rectangle(0, 4, 4, 8) {
    geometry.push(t)
  }
  for t in rectangle(8, 4, 12, 8) {
    geometry.push(t)
  }
  let base = @nav.default_bake_config()
  let mesh = @nav.bake_triangles(
    geometry,
    {
      ..base,
      voxel: { ..base.voxel, cell_size: 0.25, },
      detail: { ..base.detail, sample_distance: 0.25, },
    },
    [],
  )
  let path = mesh.find_path(@nav.vec3(2, 0, 6), @nav.vec3(10, 0, 6), 0.1)
  assert_true(path.length > 8)
  assert_true(path.polygon_indices.length() > 1)
  assert_eq(path.off_mesh_segments, [])
  for point in path.points {
    assert_true(point.y.abs() < 0.000001)
  }
  println(
    "MoonNav complete static bake: \{mesh.polygon_count()} polygons, \{mesh.contours().length()} contours",
  )
  println(
    "Funnel corridor: \{path.polygon_indices.length()} polygons, length: \{path.length}",
  )
  for p in path.points {
    println("(\{p.x}, \{p.y}, \{p.z})")
  }
}

///|
fn main {
  example() catch {
    _ => abort("Baked navigation example failed")
  }
}
