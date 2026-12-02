///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct RegionConfig {
  agent_radius : Double
  min_region_area : Int32
  merge_region_area : Int32
  max_regions : Int32
  max_work : Int32
}

///|
pub fn default_region_config() -> RegionConfig {
  {
    agent_radius: 0.3,
    min_region_area: 8,
    merge_region_area: 20,
    max_regions: 65534,
    max_work: 100000000,
  }
}

///|
#derive(Eq, Debug, @json.ToJson, @json.FromJson)
pub(all) struct RegionStats {
  input_spans : Int32
  eroded_spans : Int32
  removed_island_spans : Int32
  regions : Int32
}

///|
/// Watershed labels refer to compact spans; zero marks excluded spans.
#derive(Debug)
pub struct RegionField {
  priv compact : CompactHeightfield
  priv config : RegionConfig
  priv labels : Array[Int32]
  priv areas : Array[Int32]
  priv distances : Array[Int32]
  priv build_stats : RegionStats
}

///|
pub fn RegionField::info(self : RegionField) -> VoxelGridInfo {
  self.compact.grid
}

///|
pub fn RegionField::config(self : RegionField) -> RegionConfig {
  self.config
}

///|
pub fn RegionField::stats(self : RegionField) -> RegionStats {
  self.build_stats
}

///|
pub fn RegionField::spans(self : RegionField) -> Array[CompactSpan] {
  self.compact.spans.copy()
}

///|
pub fn RegionField::region_ids(self : RegionField) -> Array[Int32] {
  self.labels.copy()
}

///|
pub fn RegionField::area_ids(self : RegionField) -> Array[Int32] {
  self.areas.copy()
}

///|
/// Chamfer distance: cardinal step=2, diagonal step=3; excluded spans=0.
pub fn RegionField::distance_field(self : RegionField) -> Array[Int32] {
  self.distances.copy()
}

///|
pub fn RegionField::neighbor_indices(
  self : RegionField,
  index : Int32,
) -> Array[Int32] raise NavError {
  guard index >= 0 && index < self.labels.length() else {
    raise InvalidQuery("Region span index is out of range")
  }
  if self.labels[index] == 0 {
    return []
  }
  self.compact.links[index].filter(j => self.labels[j] != 0)
}

///|
fn validate_region_config(
  config : RegionConfig,
  grid : VoxelGridInfo,
) -> Int32 raise NavError {
  guard finite(config.agent_radius) &&
    config.agent_radius >= 0 &&
    config.min_region_area >= 0 &&
    config.min_region_area <= 4000000 &&
    config.merge_region_area >= 0 &&
    config.merge_region_area <= 4000000 &&
    config.max_regions > 0 &&
    config.max_regions <= 65534 &&
    config.max_work > 0 &&
    config.max_work <= 1000000000 else {
    raise InvalidConfig("Invalid radius, region size or resource budget")
  }
  let radius = if config.agent_radius == 0 {
    0.0
  } else {
    @cmp.maximum(1.0, voxel_ratio(config.agent_radius / grid.cell_size).ceil())
  }
  guard radius <= 65534 else {
    raise InvalidConfig("Agent radius exceeds 65534 cells")
  }
  radius.to_int()
}
