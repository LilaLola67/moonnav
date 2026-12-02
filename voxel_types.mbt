///|
/// Static-scene voxel settings. Sizes use world units; limits apply per call.
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct VoxelConfig {
  cell_size : Double
  cell_height : Double
  agent_height : Double
  max_climb : Double
  max_slope_degrees : Double
  max_cells : Int32
  max_spans : Int32
  max_triangles : Int32
  max_work : Int32
}

///|
pub fn default_voxel_config() -> VoxelConfig {
  {
    cell_size: 0.1,
    cell_height: 0.05,
    agent_height: 1.8,
    max_climb: 0.3,
    max_slope_degrees: 45,
    max_cells: 1000000,
    max_spans: 2000000,
    max_triangles: 1000000,
    max_work: 20000000,
  }
}

///|
/// Integer heights are relative to origin.y, in cell_height units.
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct VoxelGridInfo {
  origin : Vec3
  width : Int32
  depth : Int32
  cell_size : Double
  cell_height : Double
  walkable_height : Int32
  climb_voxels : Int32
}

///|
/// Solid interval [min, max]. Touching intervals are merged.
#derive(Eq, Debug)
pub(all) struct VoxelSpan {
  min : Int32
  max : Int32
  walkable : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct VoxelStats {
  input_triangles : Int32
  degenerate_triangles : Int32
  solid_spans : Int32
  raster_tests : Int32
}

///|
// Preserve the highest eligible top during union, independently of insertion
// order. Walkability is evaluated against the final union's top.
#derive(Debug)
priv struct SolidSpan {
  bottom : Int32
  top : Int32
  walkable_top : Int32
}

///|
#derive(Debug)
pub struct VoxelHeightfield {
  priv grid : VoxelGridInfo
  priv config : VoxelConfig
  priv columns : Array[Array[SolidSpan]]
  priv build_stats : VoxelStats
}

///|
/// An open interval above a surviving solid top. ceiling=65535 means open sky.
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct CompactSpan {
  x : Int32
  z : Int32
  floor : Int32
  ceiling : Int32
}

///|
#derive(Debug)
pub struct CompactHeightfield {
  priv grid : VoxelGridInfo
  priv spans : Array[CompactSpan]
  priv links : Array[Array[Int32]]
}

///|
pub fn VoxelHeightfield::info(self : VoxelHeightfield) -> VoxelGridInfo {
  self.grid
}

///|
pub fn VoxelHeightfield::stats(self : VoxelHeightfield) -> VoxelStats {
  self.build_stats
}

///|
pub fn VoxelHeightfield::column(
  self : VoxelHeightfield,
  x : Int32,
  z : Int32,
) -> Array[VoxelSpan] raise NavError {
  guard x >= 0 && x < self.grid.width && z >= 0 && z < self.grid.depth else {
    raise InvalidQuery("Voxel column is outside the grid")
  }
  self.columns[x + z * self.grid.width].map(s => {
    min: s.bottom,
    max: s.top,
    walkable: s.walkable_top >= 0 &&
    s.top - s.walkable_top <= self.grid.climb_voxels,
  })
}

///|
pub fn CompactHeightfield::info(self : CompactHeightfield) -> VoxelGridInfo {
  self.grid
}

///|
pub fn CompactHeightfield::spans(
  self : CompactHeightfield,
) -> Array[CompactSpan] {
  self.spans.copy()
}

///|
pub fn CompactHeightfield::span_count(self : CompactHeightfield) -> Int32 {
  self.spans.length()
}

///|
pub fn CompactHeightfield::neighbor_indices(
  self : CompactHeightfield,
  index : Int32,
) -> Array[Int32] raise NavError {
  guard index >= 0 && index < self.spans.length() else {
    raise InvalidQuery("Compact span index is out of range")
  }
  self.links[index].copy()
}

///|
priv struct VoxelBudget {
  mut work : Int32
  mut spans : Int32
}

///|
fn voxel_charge(budget : VoxelBudget, limit : Int32) -> Unit raise NavError {
  guard budget.work < limit else { raise BudgetExceeded }
  budget.work = budget.work + 1
}

///|
fn validate_voxel_config(config : VoxelConfig) -> (Int32, Int32) raise NavError {
  guard finite(config.cell_size) &&
    config.cell_size >= 0.000001 &&
    config.cell_size <= 1000000 &&
    finite(config.cell_height) &&
    config.cell_height >= 0.000001 &&
    config.cell_height <= 1000000 &&
    finite(config.agent_height) &&
    config.agent_height > 0 &&
    finite(config.max_climb) &&
    config.max_climb >= 0 &&
    finite(config.max_slope_degrees) &&
    config.max_slope_degrees >= 0 &&
    config.max_slope_degrees < 90 else {
    raise InvalidConfig("Invalid voxel resolution, agent dimensions or slope")
  }
  guard config.max_cells > 0 &&
    config.max_cells <= 4000000 &&
    config.max_spans > 0 &&
    config.max_spans <= 4000000 &&
    config.max_triangles > 0 &&
    config.max_triangles <= 1000000 &&
    config.max_work > 0 &&
    config.max_work <= 1000000000 else {
    raise InvalidConfig("Voxel resource limits are outside supported ranges")
  }
  let height = @cmp.maximum(
    1.0,
    voxel_ratio(config.agent_height / config.cell_height).ceil(),
  )
  let climb = voxel_ratio(config.max_climb / config.cell_height).floor()
  guard height <= 65534 && climb <= 65534 else {
    raise InvalidConfig("Agent dimensions exceed the voxel height range")
  }
  (height.to_int(), climb.to_int())
}

///|
// Snap only near integer voxel ratios to remove binary decimal roundoff.
fn voxel_ratio(value : Double) -> Double {
  let nearest = value.round()
  if (value - nearest).abs() <= 0.000000001 {
    nearest
  } else {
    value
  }
}
