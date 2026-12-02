///|
fn validate_mesh_file(
  file : MeshFile,
  limits : DataLimits,
  budget : VoxelBudget,
) -> PolygonNavMesh raise NavError {
  let n = file.spans.length()
  let p = file.polygons.length()
  let grid = file.grid
  guard file.span_links.length() == n &&
    file.region_ids.length() == n &&
    file.area_ids.length() == n &&
    file.distances.length() == n &&
    file.portals.length() == p &&
    file.details.length() == p else {
    raise InvalidMesh("Navigation data array lengths disagree")
  }
  guard grid.width >= 0 &&
    grid.depth >= 0 &&
    grid.width <= 4000000 &&
    grid.depth <= 4000000 &&
    grid.width.to_double() * grid.depth.to_double() <= 4000000 &&
    (grid.width == 0) == (grid.depth == 0) &&
    grid.walkable_height > 0 &&
    grid.walkable_height <= 65534 &&
    grid.climb_voxels >= 0 &&
    grid.climb_voxels <= 65534 &&
    data_point(grid.origin, grid) &&
    finite(grid.cell_size) &&
    finite(grid.cell_height) &&
    grid.cell_size >= 0.000001 &&
    grid.cell_size <= 1000000 &&
    grid.cell_height >= 0.000001 &&
    grid.cell_height <= 1000000 else {
    raise InvalidMesh("Invalid navigation grid metadata")
  }
  validate_poly_config(file.poly_config) catch {
    _ => raise InvalidMesh("Invalid stored polygon configuration")
  }
  ignore(validate_region_config(file.region_config, grid)) catch {
    _ => raise InvalidMesh("Invalid stored region configuration")
  }
  guard p <= file.poly_config.max_polygons else {
    raise InvalidMesh("Stored polygon budget is inconsistent")
  }
  if file.bake_config is Some(config) {
    let (height, climb) = validate_voxel_config(config.voxel) catch {
      _ => raise InvalidMesh("Invalid stored voxel configuration")
    }
    ignore(validate_detail_config(config.detail, grid)) catch {
      _ => raise InvalidMesh("Invalid stored detail configuration")
    }
    guard config.voxel.cell_size == grid.cell_size &&
      config.voxel.cell_height == grid.cell_height &&
      height == grid.walkable_height &&
      climb == grid.climb_voxels &&
      config.regions == file.region_config &&
      config.polygons == file.poly_config &&
      grid.width.to_double() * grid.depth.to_double() <=
      config.voxel.max_cells.to_double() else {
      raise InvalidMesh("Stored bake settings disagree with the grid")
    }
  }
  for box in file.area_boxes {
    guard valid_point(box.min) &&
      valid_point(box.max) &&
      box.min.x <= box.max.x &&
      box.min.y <= box.max.y &&
      box.min.z <= box.max.z &&
      box.area >= 0 &&
      box.area <= 63 else {
      raise InvalidMesh("Invalid stored area box")
    }
  }
  let stats = file.region_stats
  guard stats.input_spans == n &&
    stats.eroded_spans >= 0 &&
    stats.removed_island_spans >= 0 &&
    stats.eroded_spans <= n &&
    stats.removed_island_spans <= n - stats.eroded_spans &&
    stats.regions >= 0 &&
    stats.regions <= file.region_config.max_regions else {
    raise InvalidMesh("Invalid stored region statistics")
  }
  let region_areas : Map[Int32, Int32] = Map([])
  let projected : Map[(Int32, Int32, Int32), Bool] = Map([])
  let locations : Map[(Int32, Int32, Int32), Bool] = Map([])
  let edges : Map[(Int32, Int32), Bool] = Map([])
  for i = 0; i < n; i = i + 1 {
    voxel_charge(budget, limits.max_work)
    let span = file.spans[i]
    guard span.x >= 0 &&
      span.x < grid.width &&
      span.z >= 0 &&
      span.z < grid.depth &&
      span.floor >= 0 &&
      span.floor < span.ceiling &&
      span.ceiling <= 65535 &&
      span.ceiling - span.floor >= grid.walkable_height else {
      raise InvalidMesh("Invalid stored compact span")
    }
    let location = (span.x, span.z, span.floor)
    guard locations.get(location) is None else {
      raise InvalidMesh("Duplicate compact span")
    }
    locations.set(location, true)
    let label = file.region_ids[i]
    let area = file.area_ids[i]
    guard label >= 0 &&
      label <= stats.regions &&
      area >= 0 &&
      area <= 63 &&
      file.distances[i] >= 0 &&
      file.distances[i] <= 100000000 else {
      raise InvalidMesh("Invalid stored region label or distance")
    }
    if label > 0 {
      guard area != 0 else {
        raise InvalidMesh("Disabled area has a walkable region")
      }
      let key = (label, span.x, span.z)
      guard projected.get(key) is None else {
        raise InvalidMesh("A region overlaps itself across floors")
      }
      projected.set(key, true)
      match region_areas.get(label) {
        Some(a) => {
          guard a == area else { raise InvalidMesh("Region mixes area types") }
        }
        None => region_areas.set(label, area)
      }
    } else {
      guard file.distances[i] == 0 else {
        raise InvalidMesh("Excluded span has a nonzero distance")
      }
    }
    for j in file.span_links[i] {
      voxel_charge(budget, limits.max_work)
      guard j >= 0 && j < n && j != i && edges.get((i, j)) is None else {
        raise InvalidMesh("Invalid or repeated compact reference")
      }
      let other = file.spans[j]
      guard (span.x - other.x).abs() + (span.z - other.z).abs() == 1 &&
        (span.floor - other.floor).abs() <= grid.climb_voxels &&
        @cmp.minimum(span.ceiling, other.ceiling) -
        @cmp.maximum(span.floor, other.floor) >=
        grid.walkable_height else {
        raise InvalidMesh(
          "Compact reference violates cell or clearance constraints",
        )
      }
      edges.set((i, j), true)
    }
  }
  guard region_areas.length() == stats.regions else {
    raise InvalidMesh("Region count does not match labels")
  }
  for edge, _ in edges {
    voxel_charge(budget, limits.max_work)
    guard edges.get((edge.1, edge.0)) is Some(_) else {
      raise InvalidMesh("Asymmetric compact adjacency")
    }
  }
  let compact : CompactHeightfield = {
    grid,
    spans: file.spans,
    links: file.span_links,
  }
  let field : RegionField = {
    compact,
    config: file.region_config,
    labels: file.region_ids,
    areas: file.area_ids,
    distances: file.distances,
    build_stats: stats,
  }
  let rebuilt = field.build_mesh({
    ..file.poly_config,
    max_work: @cmp.minimum(file.poly_config.max_work, limits.max_work),
  })
  guard rebuilt.polygons == file.polygons && rebuilt.contours == file.contours else {
    raise InvalidMesh("Polygons or contours do not match their source regions")
  }
  for i = 0; i < p; i = i + 1 {
    data_detail_layout(file, i, budget, limits.max_work)
  }
  for i = 0; i < p; i = i + 1 {
    guard file.portals[i].filter(portal => !portal.off_mesh) == rebuilt.links[i] else {
      raise InvalidMesh("Polygon portals do not match compact connectivity")
    }
    for portal in file.portals[i] {
      voxel_charge(budget, limits.max_work)
      guard portal.to >= 0 &&
        portal.to < p &&
        portal.to != i &&
        data_point(portal.a, grid) &&
        data_point(portal.b, grid) &&
        data_point(portal.landing_a, grid) &&
        data_point(portal.landing_b, grid) else {
        raise InvalidMesh("Invalid polygon portal reference or coordinates")
      }
      if portal.off_mesh {
        guard portal.a == portal.b && portal.landing_a == portal.landing_b else {
          raise InvalidMesh("Invalid off-mesh portal shape")
        }
        let tolerance = @cmp.maximum(
            1.0,
            @cmp.maximum(grid.cell_size, grid.cell_height),
          ) *
          1.0e-7
        guard data_surface_contains(
            file.details[i],
            portal.a,
            tolerance,
            budget,
            limits.max_work,
          ) &&
          data_surface_contains(
            file.details[portal.to],
            portal.landing_a,
            tolerance,
            budget,
            limits.max_work,
          ) else {
          raise InvalidMesh(
            "Off-mesh endpoints do not lie on their detail surfaces",
          )
        }
      } else {
        for point in [portal.a, portal.b, lerp(portal.a, portal.b, 0.5)] {
          let entry = data_surface_height(
            file.details[i],
            point,
            budget,
            limits.max_work,
          )
          let exit = data_surface_height(
            file.details[portal.to],
            point,
            budget,
            limits.max_work,
          )
          guard (entry.y - exit.y).abs() <=
            (grid.climb_voxels + 1).to_double() * grid.cell_height + 1.0e-7 else {
            raise InvalidMesh(
              "Normal portal detail heights exceed the allowed step",
            )
          }
        }
      }
    }
  }
  {
    ..rebuilt,
    bake_config: file.bake_config,
    area_boxes: file.area_boxes,
    config: file.poly_config,
    links: file.portals,
    details: file.details,
  }
}
