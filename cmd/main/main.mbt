///|
// A 3 x 3 walkable floor with the center square removed.
fn run_demo() -> Unit raise @nav.NavError {
  let triangles : Array[@nav.Triangle] = []
  for x = 0; x < 3; x = x + 1 {
    for z = 0; z < 3; z = z + 1 {
      if x != 1 || z != 1 {
        let a = @nav.vec3(x.to_double(), 0.0, z.to_double())
        let b = @nav.vec3((x + 1).to_double(), 0.0, z.to_double())
        let c = @nav.vec3((x + 1).to_double(), 0.0, (z + 1).to_double())
        let d = @nav.vec3(x.to_double(), 0.0, (z + 1).to_double())
        triangles.push(@nav.triangle(a, b, c))
        triangles.push(@nav.triangle(a, c, d))
      }
    }
  }
  let mesh = @nav.NavMesh::from_triangles(triangles, @nav.default_config())
  let path = mesh.find_path(
    @nav.vec3(0.2, 0.0, 0.2),
    @nav.vec3(2.8, 0.0, 2.8),
    0.1,
  )
  println("MoonNav: floor navigation around a missing center tile")
  println("Walkable triangles: \{mesh.triangle_count()}")
  println("Corridor triangles: \{path.triangle_indices.length()}")
  println("Surface path length: \{path.length}")
  for i = 0; i < path.points.length(); i = i + 1 {
    let p = path.points[i]
    println("  \{i}: (\{p.x}, \{p.y}, \{p.z})")
  }
}

///|
fn main {
  run_demo() catch {
    _ => abort("The example must produce a connected path")
  }
}
