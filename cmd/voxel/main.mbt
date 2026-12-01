///|
fn room(ceiling : Double) -> Array[@nav.Triangle] {
  [
    @nav.triangle(@nav.vec3(0, 0, 0), @nav.vec3(0, 0, 4), @nav.vec3(4, 0, 4)),
    @nav.triangle(@nav.vec3(0, 0, 0), @nav.vec3(4, 0, 4), @nav.vec3(4, 0, 0)),
    @nav.triangle(
      @nav.vec3(0, ceiling, 0),
      @nav.vec3(4, ceiling, 4),
      @nav.vec3(0, ceiling, 4),
    ),
    @nav.triangle(
      @nav.vec3(0, ceiling, 0),
      @nav.vec3(4, ceiling, 0),
      @nav.vec3(4, ceiling, 4),
    ),
  ]
}

///|
fn example() -> Unit raise {
  let config = { ..@nav.default_voxel_config(), cell_size: 0.25, }
  let blocked = @nav.VoxelHeightfield::from_triangles(room(1.4), config)
  let open = @nav.VoxelHeightfield::from_triangles(room(2.4), config)
  assert_eq(blocked.compact().span_count(), 0)
  let compact = open.compact()
  assert_true(compact.span_count() > 0)
  let shorter = @nav.VoxelHeightfield::from_triangles(room(1.4), {
    ..config,
    agent_height: 1.0,
  })
  assert_true(shorter.compact().span_count() > 0)
  println(
    "MoonNav voxel pipeline: agent height=1.8, grid=\{open.info().width}x\{open.info().depth}",
  )
  println("Low ceiling (1.4): 0 surviving spans")
  println("High ceiling (2.4): \{compact.span_count()} surviving spans")
  println(
    "Short agent (1.0), low ceiling: \{shorter.compact().span_count()} surviving spans",
  )
  let regions = compact.build_regions(@nav.default_region_config(), [])
  assert_true(regions.stats().regions > 0)
  assert_true(regions.stats().eroded_spans > 0)
  println(
    "Radius erosion: \{regions.stats().eroded_spans} removed; watershed regions: \{regions.stats().regions}",
  )
  let mesh = regions.build_mesh(@nav.default_poly_config())
  assert_eq(mesh.polygon_count(), 1)
  assert_eq(mesh.contours().length(), 1)
  println(
    "Convex polygons: \{mesh.polygon_count()}; contours: \{mesh.contours().length()}",
  )
  println(
    "Grid polygon mesh; source detail sampling and polygon queries are pending.",
  )
}

///|
fn main {
  example() catch {
    _ => abort("Voxel example failed")
  }
}
