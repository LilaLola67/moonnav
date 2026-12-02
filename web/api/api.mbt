///|
let current : Ref[@nav.PolygonNavMesh?] = Ref(None)

///|
fn request_object(value : Json) -> Map[String, Json] raise @nav.NavError {
  guard value is Object(fields) else {
    raise @nav.NavError::InvalidQuery("Expected a request object")
  }
  fields
}

///|
fn string_field(
  fields : Map[String, Json],
  name : String,
  fallback : String,
) -> String {
  match fields.get(name) {
    Some(String(value)) => value
    _ => fallback
  }
}

///|
fn number_field(
  fields : Map[String, Json],
  name : String,
  fallback : Double,
) -> Double {
  match fields.get(name) {
    Some(Number(value, ..)) => value
    _ => fallback
  }
}

///|
fn success(
  mesh : @nav.PolygonNavMesh,
  geometry : Array[@nav.Triangle],
  obj : String?,
  start : @nav.Vec3,
  goal : @nav.Vec3,
) -> Json raise @nav.NavError {
  let result : Json = {
    "ok": true,
    "mesh": mesh.encode(),
    "geometry": @json.to_json(geometry),
    "diagnostics": @json.to_json(mesh.diagnostics()),
    "start": @json.to_json(start),
    "goal": @json.to_json(goal),
  }
  if obj is Some(source) && result is Object(fields) {
    fields.set("obj", Json::string(source))
  }
  result
}

///|
fn process(fields : Map[String, Json]) -> Json raise @nav.NavError {
  match string_field(fields, "action", "scene") {
    "scene" => {
      let scene = @scenes.scene(string_field(fields, "scene", "game"))
      let base = @scenes.default_config()
      let config = {
        ..base,
        voxel: {
          ..base.voxel,
          agent_height: number_field(fields, "height", base.voxel.agent_height),
          max_climb: number_field(fields, "climb", base.voxel.max_climb),
        },
        regions: {
          ..base.regions,
          agent_radius: number_field(
            fields,
            "radius",
            base.regions.agent_radius,
          ),
        },
      }
      let mesh = @scenes.build(scene, config)
      let result = success(
        mesh,
        scene.triangles,
        scene.obj,
        scene.start,
        scene.goal,
      )
      current.val = Some(mesh)
      result
    }
    "obj" => {
      let source = string_field(fields, "source", "")
      let base = @scenes.default_config()
      let config = {
        ..base,
        voxel: {
          ..base.voxel,
          agent_height: number_field(fields, "height", base.voxel.agent_height),
          max_climb: number_field(fields, "climb", base.voxel.max_climb),
        },
        regions: {
          ..base.regions,
          agent_radius: number_field(
            fields,
            "radius",
            base.regions.agent_radius,
          ),
        },
      }
      let geometry = @scenes.obj_triangles(source)
      let mesh = @nav.bake_obj(source, config, [])
      let points = mesh.polygons()
      let start = if points.is_empty() {
        @nav.vec3(0, 0, 0)
      } else {
        points[0].vertices[0]
      }
      let goal = if points.is_empty() {
        start
      } else {
        points[points.length() - 1].vertices[2]
      }
      let result = success(mesh, geometry, Some(source), start, goal)
      current.val = Some(mesh)
      result
    }
    "load" => {
      let mesh = @nav.decode_navmesh(string_field(fields, "source", ""))
      let polygons = mesh.polygons()
      let start = if polygons.is_empty() {
        @nav.vec3(0, 0, 0)
      } else {
        polygons[0].vertices[0]
      }
      let goal = if polygons.is_empty() {
        start
      } else {
        polygons[polygons.length() - 1].vertices[2]
      }
      let result = success(mesh, [], None, start, goal)
      current.val = Some(mesh)
      result
    }
    "query" => {
      let mesh = match current.val {
        Some(mesh) => mesh
        None => raise @nav.NavError::InvalidQuery("Load or bake a scene first")
      }
      let start : @nav.Vec3 = @json.from_json(
        fields.get("start").unwrap_or(Json::null()),
      ) catch {
        _ => raise @nav.NavError::InvalidQuery("Invalid start point")
      }
      let goal : @nav.Vec3 = @json.from_json(
        fields.get("goal").unwrap_or(Json::null()),
      ) catch {
        _ => raise @nav.NavError::InvalidQuery("Invalid goal point")
      }
      let costs = Array::make(64, 1.0)
      costs[2] = number_field(fields, "area_cost", 1)
      let blocked = if fields.get("block_area") is Some(True) {
        [2]
      } else {
        []
      }
      let path = mesh.find_path_with_options(
        start,
        goal,
        number_field(fields, "projection", 2),
        {
          ..@nav.default_polygon_query_options(),
          blocked_areas: blocked,
          area_costs: costs,
        },
      )
      { "ok": true, "path": @json.to_json(path) }
    }
    "export" => {
      let mesh = match current.val {
        Some(mesh) => mesh
        None => raise @nav.NavError::InvalidQuery("Load or bake a scene first")
      }
      { "ok": true, "mesh": mesh.encode() }
    }
    _ => raise @nav.NavError::InvalidQuery("Unknown viewer action")
  }
}

///|
#export_name("request")
pub fn request(source : String) -> String {
  let result = try {
    guard source.length() <= 128000000 else {
      raise @nav.NavError::InvalidQuery("Request is too large")
    }
    let json = @json.parse(source, reject_duplicate_keys=true) catch {
      _ => raise @nav.NavError::InvalidQuery("Malformed request JSON")
    }
    process(request_object(json))
  } catch {
    @nav.NavError::NoPath =>
      { "ok": false, "error": "起点与终点之间没有可通行路线。" }
    @nav.NavError::BudgetExceeded =>
      {
        "ok": false,
        "error": "超出计算预算，请降低场景或采样规模。",
      }
    @nav.NavError::InvalidConfig(message)
    | @nav.NavError::InvalidMesh(message)
    | @nav.NavError::InvalidQuery(message) =>
      { "ok": false, "error": Json::string(message) }
  }
  result.stringify()
}
