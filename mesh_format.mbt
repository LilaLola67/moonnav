///|
#derive(Eq, Debug)
pub(all) struct DataLimits {
  max_code_units : Int32
  max_spans : Int32
  max_polygons : Int32
  max_detail_triangles : Int32
  max_contours : Int32
  max_links : Int32
  max_work : Int32
}

///|
pub fn default_data_limits() -> DataLimits {
  {
    max_code_units: 64000000,
    max_spans: 2000000,
    max_polygons: 1000000,
    max_detail_triangles: 2000000,
    max_contours: 1000000,
    max_links: 8000000,
    max_work: 100000000,
  }
}

///|
#derive(@json.ToJson, @json.FromJson)
priv struct MeshFile {
  format : String
  schema_version : Int32
  coordinates : String
  bake_config : BakeConfig?
  area_boxes : Array[AreaBox]
  grid : VoxelGridInfo
  region_config : RegionConfig
  region_stats : RegionStats
  poly_config : PolyConfig
  spans : Array[CompactSpan]
  span_links : Array[Array[Int32]]
  region_ids : Array[Int32]
  area_ids : Array[Int32]
  distances : Array[Int32]
  polygons : Array[NavPolygon]
  portals : Array[Array[PolyPortal]]
  contours : Array[NavContour]
  details : Array[Array[Triangle]]
}

///|
fn PolygonNavMesh::mesh_file(self : PolygonNavMesh) -> MeshFile {
  {
    format: "MoonNav",
    schema_version: 1,
    coordinates: "right-handed-y-up/world-units",
    bake_config: self.bake_config,
    area_boxes: self.area_boxes,
    grid: self.info(),
    region_config: self.field.config,
    region_stats: self.field.build_stats,
    poly_config: self.config,
    spans: self.field.compact.spans,
    span_links: self.field.compact.links,
    region_ids: self.field.labels,
    area_ids: self.field.areas,
    distances: self.field.distances,
    polygons: self.polygons,
    portals: self.links,
    contours: self.contours,
    details: self.details,
  }
}

///|
fn validate_data_limits(limits : DataLimits) -> Unit raise NavError {
  guard limits.max_code_units > 0 &&
    limits.max_code_units <= 128000000 &&
    limits.max_spans > 0 &&
    limits.max_spans <= 4000000 &&
    limits.max_polygons > 0 &&
    limits.max_polygons <= 1000000 &&
    limits.max_detail_triangles > 0 &&
    limits.max_detail_triangles <= 8000000 &&
    limits.max_contours > 0 &&
    limits.max_contours <= 4000000 &&
    limits.max_links > 0 &&
    limits.max_links <= 16000000 &&
    limits.max_work > 0 &&
    limits.max_work <= 1000000000 else {
    raise InvalidConfig("Invalid navigation data resource limits")
  }
}

///|
fn data_array(value : Json, limit : Int32) -> Array[Json] raise NavError {
  guard value is Array(values) else {
    raise InvalidMesh("Expected a navigation data array")
  }
  guard values.length() <= limit else { raise BudgetExceeded }
  values
}

///|
fn data_json_check(
  value : Json,
  budget : VoxelBudget,
  limit : Int32,
) -> Unit raise NavError {
  voxel_charge(budget, limit)
  match value {
    Number(n, ..) => {
      guard finite(n) else {
        raise InvalidMesh("Nonfinite navigation data number")
      }
    }
    Array(values) =>
      for v in values {
        data_json_check(v, budget, limit)
      }
    Object(fields) =>
      for _, v in fields {
        data_json_check(v, budget, limit)
      }
    _ => ()
  }
}

///|
fn data_preflight(
  value : Json,
  limits : DataLimits,
  budget : VoxelBudget,
) -> Unit raise NavError {
  guard value is Object(fields) else {
    raise InvalidMesh("Navigation data root must be an object")
  }
  let names = [
    "format", "schema_version", "coordinates", "bake_config", "area_boxes", "grid",
    "region_config", "region_stats", "poly_config", "spans", "span_links", "region_ids",
    "area_ids", "distances", "polygons", "portals", "contours", "details",
  ]
  guard fields.length() == names.length() &&
    names.iter().all(name => fields.get(name) is Some(_)) else {
    raise InvalidMesh("Navigation data fields do not match schema v1")
  }
  guard fields.get("format") is Some(String("MoonNav")) &&
    fields.get("schema_version") is Some(Number(1, ..)) &&
    fields.get("coordinates") is Some(String("right-handed-y-up/world-units")) else {
    raise InvalidMesh(
      "Unsupported navigation data format, version or coordinates",
    )
  }
  ignore(data_array(fields.get("area_boxes").unwrap(), 4096))
  for name in ["spans", "span_links", "region_ids", "area_ids", "distances"] {
    ignore(data_array(fields.get(name).unwrap(), limits.max_spans))
  }
  for name in ["polygons", "portals", "details"] {
    ignore(data_array(fields.get(name).unwrap(), limits.max_polygons))
  }
  ignore(data_array(fields.get("contours").unwrap(), limits.max_contours))
  let span_count = data_array(fields.get("spans").unwrap(), limits.max_spans).length()
  let mut ownership = 0
  for
    polygon in data_array(fields.get("polygons").unwrap(), limits.max_polygons) {
    guard polygon is Object(p) else {
      raise InvalidMesh("Polygon must be an object")
    }
    guard p.get("vertices") is Some(vertices) &&
      p.get("span_indices") is Some(indices) else {
      raise InvalidMesh("Missing polygon geometry")
    }
    ignore(data_array(vertices, 12))
    let members = data_array(indices, span_count)
    guard members.length() <= span_count - ownership else {
      raise InvalidMesh("Repeated polygon ownership count")
    }
    ownership = ownership + members.length()
  }
  let mut contour_vertices = 0
  for
    contour in data_array(fields.get("contours").unwrap(), limits.max_contours) {
    guard contour is Object(c) && c.get("vertices") is Some(vertices) else {
      raise InvalidMesh("Missing contour vertices")
    }
    let points = data_array(vertices, span_count * 4)
    guard points.length() <= span_count * 4 - contour_vertices else {
      raise InvalidMesh("Contour vertex count exceeds boundary capacity")
    }
    contour_vertices = contour_vertices + points.length()
  }
  for
    (name, cap) in [
      ("span_links", limits.max_links),
      ("portals", limits.max_links),
      ("details", limits.max_detail_triangles),
    ] {
    let mut total = 0
    for row in data_array(fields.get(name).unwrap(), limits.max_spans) {
      let values = data_array(row, cap)
      guard values.length() <= cap - total else { raise BudgetExceeded }
      total = total + values.length()
    }
  }
  data_json_check(value, budget, limits.max_work)
}

///|
pub fn PolygonNavMesh::encode(self : PolygonNavMesh) -> String raise NavError {
  self.encode_with_limits(default_data_limits())
}

///|
pub fn PolygonNavMesh::encode_with_limits(
  self : PolygonNavMesh,
  limits : DataLimits,
) -> String raise NavError {
  validate_data_limits(limits)
  guard self.field.labels.length() <= limits.max_spans &&
    self.polygons.length() <= limits.max_polygons &&
    self.contours.length() <= limits.max_contours else {
    raise BudgetExceeded
  }
  let mut detail_count = 0
  for row in self.details {
    guard row.length() <= limits.max_detail_triangles - detail_count else {
      raise BudgetExceeded
    }
    detail_count = detail_count + row.length()
  }
  for
    rows in [
      self.field.compact.links.map(row => row.length()),
      self.links.map(row => row.length()),
    ] {
    let mut total = 0
    for size in rows {
      guard size <= limits.max_links - total else { raise BudgetExceeded }
      total = total + size
    }
  }
  let file = self.mesh_file()
  let json = @json.to_json(file)
  if file.bake_config is None && json is Object(fields) {
    fields.set("bake_config", Json::null())
  }
  data_preflight(json, limits, { work: 0, spans: 0, })
  let text = json.stringify()
  guard text.length() <= limits.max_code_units else { raise BudgetExceeded }
  text
}

///|
pub fn decode_navmesh(source : String) -> PolygonNavMesh raise NavError {
  decode_navmesh_with_limits(source, default_data_limits())
}

///|
pub fn decode_navmesh_with_limits(
  source : String,
  limits : DataLimits,
) -> PolygonNavMesh raise NavError {
  validate_data_limits(limits)
  guard source.length() <= limits.max_code_units else { raise BudgetExceeded }
  let budget : VoxelBudget = { work: 0, spans: 0, }
  data_depth_check(source, budget, limits.max_work)
  let json = @json.parse(source, reject_duplicate_keys=true) catch {
    _ =>
      raise InvalidMesh(
        "Invalid, truncated, duplicate-key or excessively nested navigation JSON",
      )
  }
  data_preflight(json, limits, budget)
  // The derived struct decoder represents absent optional fields as None.
  // Schema v1 uses an explicit null, so normalize only after preflight.
  if json is Object(fields) && fields.get("bake_config") is Some(Null) {
    ignore(fields.remove("bake_config"))
  }
  let file : MeshFile = @json.from_json(json) catch {
    _ => raise InvalidMesh("Navigation data does not match schema v1 types")
  }
  validate_mesh_file(file, limits, budget)
}
