///|
fn obj_words(line : StringView) -> Array[String] {
  let words : Array[String] = []
  let mut word = StringBuilder()
  for ch in line.iter() {
    if ch == '#' {
      break
    }
    if ch == ' ' || ch == '\t' || ch == '\r' {
      let text = word.to_string()
      if !text.is_empty() {
        words.push(text)
        word = StringBuilder()
      }
    } else {
      word.write_char(ch)
    }
  }
  let text = word.to_string()
  if !text.is_empty() {
    words.push(text)
  }
  words
}

///|
fn parse_obj_geometry(
  source : String,
  max_triangles : Int32,
) -> (Array[Vec3], Array[Int32]) raise NavError {
  guard source.length() <= 16000000 else {
    raise InvalidMesh("OBJ input exceeds 16 million code units")
  }
  let vertices : Array[Vec3] = []
  let indices : Array[Int32] = []
  let mut line_number = 0
  for line in source.split("\n") {
    line_number = line_number + 1
    let words = obj_words(line)
    if words.is_empty() {
      continue
    }
    match words[0] {
      "v" => {
        guard vertices.length() < max_triangles * 3 else {
          raise BudgetExceeded
        }
        guard words.length() == 4 else {
          raise InvalidMesh(
            "OBJ line \{line_number}: expected three vertex coordinates",
          )
        }
        let x = @string.parse_double(words[1]) catch {
          _ => raise InvalidMesh("OBJ line \{line_number}: invalid coordinate")
        }
        let y = @string.parse_double(words[2]) catch {
          _ => raise InvalidMesh("OBJ line \{line_number}: invalid coordinate")
        }
        let z = @string.parse_double(words[3]) catch {
          _ => raise InvalidMesh("OBJ line \{line_number}: invalid coordinate")
        }
        vertices.push(vec3(x, y, z))
      }
      "f" => {
        guard indices.length() / 3 < max_triangles else { raise BudgetExceeded }
        guard words.length() == 4 else {
          raise InvalidMesh(
            "OBJ line \{line_number}: triangulate faces before importing",
          )
        }
        for i = 1; i < 4; i = i + 1 {
          let parts = words[i].split("/").collect()
          guard !parts.is_empty() && parts.length() <= 3 else {
            raise InvalidMesh("OBJ line \{line_number}: invalid face reference")
          }
          let index = @string.parse_int(parts[0], radix=10) catch {
            _ =>
              raise InvalidMesh(
                "OBJ line \{line_number}: invalid vertex reference",
              )
          }
          guard index != 0 else {
            raise InvalidMesh("OBJ vertex indices cannot be zero")
          }
          let resolved = if index > 0 {
            index - 1
          } else {
            vertices.length() + index
          }
          guard resolved >= 0 && resolved < vertices.length() else {
            raise InvalidMesh(
              "OBJ line \{line_number}: vertex reference is out of range",
            )
          }
          indices.push(resolved)
        }
      }
      "vt" | "vn" | "o" | "g" | "s" | "usemtl" | "mtllib" => ()
      _ =>
        raise InvalidMesh(
          "OBJ line \{line_number}: unsupported record \{words[0]}",
        )
    }
  }
  (vertices, indices)
}

///|
/// Import a triangle surface from OBJ, with double-sided slope classification.
/// For scene baking, voxelize_obj retains walls and roofs as solid geometry.
pub fn import_obj(
  source : String,
  config : BuildConfig,
) -> NavMesh raise NavError {
  let (vertices, indices) = parse_obj_geometry(source, 16000000)
  build_navmesh(vertices, indices, config)
}
