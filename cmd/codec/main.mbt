///|
fn floor(x : Double, y : Double) -> Array[@nav.Triangle] {
  [
    @nav.triangle(
      @nav.vec3(x, y, 0),
      @nav.vec3(x, y, 4),
      @nav.vec3(x + 4, y, 4),
    ),
    @nav.triangle(
      @nav.vec3(x, y, 0),
      @nav.vec3(x + 4, y, 4),
      @nav.vec3(x + 4, y, 0),
    ),
  ]
}

///|
fn example() -> Unit raise {
  let a = @nav.vec3(1.5, 0.02, 2)
  let b = @nav.vec3(9.5, 3, 2)
  let mesh = match @env.get_env_var("MOONNAV_DATA") {
    Some(source) => @nav.decode_navmesh(source)
    None => {
      let geometry = [
        @nav.triangle(
          @nav.vec3(0, 0, 0),
          @nav.vec3(0, 0, 4),
          @nav.vec3(1.3, 0, 4),
        ),
        @nav.triangle(
          @nav.vec3(0, 0, 0),
          @nav.vec3(1.3, 0, 4),
          @nav.vec3(1.3, 0, 0),
        ),
        @nav.triangle(
          @nav.vec3(1.3, 0, 0),
          @nav.vec3(1.3, 0, 4),
          @nav.vec3(4, 0.27, 4),
        ),
        @nav.triangle(
          @nav.vec3(1.3, 0, 0),
          @nav.vec3(4, 0.27, 4),
          @nav.vec3(4, 0.27, 0),
        ),
      ]
      for t in floor(8, 3) {
        geometry.push(t)
      }
      let base = @nav.default_bake_config()
      @nav.bake_triangles(
        geometry,
        {
          ..base,
          voxel: { ..base.voxel, cell_size: 1, cell_height: 0.1, },
          regions: { ..base.regions, agent_radius: 0, min_region_area: 0, },
          detail: { ..base.detail, sample_distance: 0.4, max_error: 0.02, },
        },
        [{ min: @nav.vec3(8, 2, 0), max: @nav.vec3(12, 4, 4), area: 2, }],
      ).with_connections([
        { start: a, end: b, max_snap_distance: 0.01, bidirectional: false, },
      ])
    }
  }
  assert_eq(mesh.find_path(a, b, 0.01).off_mesh_segments, [0])
  let reverse_rejected = try {
    ignore(mesh.find_path(b, a, 0.01))
    false
  } catch {
    @nav.NavError::NoPath => true
    _ => false
  }
  assert_true(reverse_rejected)
  let filtered = try {
    ignore(
      mesh.find_path_with_options(a, b, 0.01, {
        ..@nav.default_polygon_query_options(),
        blocked_areas: [2],
      }),
    )
    false
  } catch {
    @nav.NavError::NoPath => true
    _ => false
  }
  assert_true(filtered)
  println(mesh.encode())
}

///|
fn main {
  example() catch {
    _ => abort("Navigation codec verification failed")
  }
}
