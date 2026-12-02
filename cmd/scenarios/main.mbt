///|
fn scenarios() -> Unit raise {
  let config = @scenes.default_config()
  for name in ["game", "editor", "simulation"] {
    let scene = @scenes.scene(name)
    let mesh = @scenes.build(scene, config)
    let path = mesh.find_path(scene.start, scene.goal, 0.5)
    let report = mesh.diagnostics()
    assert_true(report.polygons > 0)
    assert_true(path.points.length() >= 2)
    let loaded = @nav.decode_navmesh(mesh.encode())
    let restored = loaded.find_path(scene.start, scene.goal, 0.5)
    assert_eq(restored.points, path.points)
    match name {
      "game" => {
        assert_true(mesh.nearest_point(@nav.vec3(6, 0, 6), 0.1) is None)
        let base = @nav.default_polygon_query_options()
        let filtered = mesh.find_path_with_options(
          scene.start,
          scene.goal,
          0.5,
          { ..base, blocked_areas: [2], },
        )
        let polygons = mesh.polygons()
        for index in filtered.polygon_indices {
          assert_true(polygons[index].area != 2)
        }
        println(
          "Game: baked hole/ramp scene, filtered route and data roundtrip passed",
        )
      }
      "editor" => {
        let short = @scenes.build(scene, {
          ..config,
          voxel: { ..config.voxel, agent_height: 1.0, },
        })
        assert_true(short.diagnostics().surface_area > report.surface_area)
        println(
          "Editor: raw OBJ ceiling geometry changes clearance after rebaking",
        )
      }
      _ => {
        assert_eq(path.off_mesh_segments.length(), 1)
        let reverse_rejected = try {
          ignore(mesh.find_path(scene.goal, scene.start, 0.5))
          false
        } catch {
          @nav.NavError::NoPath => true
          _ => false
        }
        assert_true(reverse_rejected)
        println(
          "Simulation: baked platforms preserve one-way off-mesh transfer",
        )
      }
    }
    println("  polygons=\{report.polygons}, path=\{path.length}")
  }
}

///|
fn main {
  scenarios() catch {
    error => abort("Application scenario failed: \{error}")
  }
}
