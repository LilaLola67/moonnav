///|
fn weld_vertex(
  vertices : Array[Vec3],
  point : Vec3,
  epsilon_squared : Double,
) -> Int32 {
  for i = 0; i < vertices.length(); i = i + 1 {
    if squared_distance(vertices[i], point) <= epsilon_squared {
      return i
    }
  }
  vertices.push(point)
  vertices.length() - 1
}

///|
/// Import indexed triangles, weld nearby vertices and connect complete shared
/// edges. This surface importer does not perform voxelization or radius erosion.
/// Triangle winding is ignored when testing slope.
pub fn build_navmesh(
  vertices : Array[Vec3],
  indices : Array[Int32],
  config : BuildConfig,
) -> NavMesh raise NavError {
  guard finite(config.max_slope_degrees) &&
    config.max_slope_degrees >= 0.0 &&
    config.max_slope_degrees < 90.0 &&
    finite(config.weld_epsilon) &&
    config.weld_epsilon > 0.0 &&
    config.weld_epsilon <= 1000.0 else {
    raise InvalidConfig(
      "Slope must be in [0, 90); welding epsilon must be in (0, 1000]",
    )
  }
  guard indices.length() % 3 == 0 else {
    raise InvalidMesh("The index count must be a multiple of three")
  }
  for p in vertices {
    guard valid_point(p) else {
      raise InvalidMesh(
        "Vertex coordinates must be finite and within [-1e9, 1e9]",
      )
    }
  }
  for index in indices {
    guard index >= 0 && index < vertices.length() else {
      raise InvalidMesh("A vertex index is out of range")
    }
  }
  let canonical : Array[Vec3] = []
  let epsilon_squared = config.weld_epsilon * config.weld_epsilon
  let remap = vertices.map(p => weld_vertex(canonical, p, epsilon_squared))
  let cells : Array[Triangle] = []
  let cell_ids : Array[Array[Int32]] = []
  let links : Array[Array[Portal]] = []
  let mut degenerate = 0
  let mut steep = 0
  let slope_cos = @math.cos(
    config.max_slope_degrees * 3.141592653589793 / 180.0,
  )
  for offset = 0; offset < indices.length(); offset = offset + 3 {
    let a = remap[indices[offset]]
    let b = remap[indices[offset + 1]]
    let c = remap[indices[offset + 2]]
    let t = triangle(canonical[a], canonical[b], canonical[c])
    let normal = cross(sub(t.b, t.a), sub(t.c, t.a))
    let area_squared = dot(normal, normal)
    if a == b ||
      b == c ||
      a == c ||
      area_squared <= epsilon_squared * epsilon_squared {
      degenerate = degenerate + 1
    } else if normal.y.abs() / area_squared.sqrt() + 0.000000000001 < slope_cos {
      steep = steep + 1
    } else {
      cells.push(t)
      cell_ids.push([a, b, c])
      links.push([])
    }
  }
  let owners : Map[(Int32, Int32), (Int32, Bool)] = Map([])
  for cell = 0; cell < cells.length(); cell = cell + 1 {
    let ids = cell_ids[cell]
    for edge = 0; edge < 3; edge = edge + 1 {
      let a = ids[edge]
      let b = ids[(edge + 1) % 3]
      let key = if a < b { (a, b) } else { (b, a) }
      match owners.get(key) {
        None => owners.set(key, (cell, false))
        Some((other, paired)) => {
          guard !paired else {
            raise InvalidMesh(
              "A non-manifold edge belongs to more than two walkable triangles",
            )
          }
          guard !links[other].iter().any(p => p.to == cell) else {
            raise InvalidMesh("Duplicate triangles share more than one edge")
          }
          links[cell].push({
            to: other,
            a: canonical[a],
            b: canonical[b],
            off_mesh: false,
          })
          links[other].push({
            to: cell,
            a: canonical[a],
            b: canonical[b],
            off_mesh: false,
          })
          owners.set(key, (other, true))
        }
      }
    }
  }
  {
    cells,
    links,
    components: component_labels(links),
    stats: {
      input_triangles: indices.length() / 3,
      walkable_triangles: cells.length(),
      degenerate_triangles: degenerate,
      steep_triangles: steep,
    },
  }
}

///|
/// Import an unindexed triangle soup with the same checks and welding policy.
pub fn NavMesh::from_triangles(
  triangles : Array[Triangle],
  config : BuildConfig,
) -> NavMesh raise NavError {
  let vertices : Array[Vec3] = []
  let indices : Array[Int32] = []
  for t in triangles {
    let base = vertices.length()
    vertices.push(t.a)
    vertices.push(t.b)
    vertices.push(t.c)
    indices.push(base)
    indices.push(base + 1)
    indices.push(base + 2)
  }
  build_navmesh(vertices, indices, config)
}
