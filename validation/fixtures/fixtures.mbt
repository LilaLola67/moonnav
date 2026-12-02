///|
#derive(Debug)
pub(all) struct Fixture {
  id : String
  geometry : Array[@nav.Triangle]
  config : @nav.BakeConfig
  areas : Array[@nav.AreaBox]
  connections : Array[@nav.OffMeshConnection]
  queries : Array[Query]
}

///|
#derive(Debug, @json.ToJson)
pub(all) struct Query {
  start : @nav.Vec3
  goal : @nav.Vec3
  projection : Double
  blocked_area : Int32
  area_cost : Double
  expected : Bool
}

///|
pub fn floor(
  x0 : Double,
  z0 : Double,
  x1 : Double,
  z1 : Double,
  y : Double,
) -> Array[@nav.Triangle] {
  [
    @nav.triangle(
      @nav.vec3(x0, y, z0),
      @nav.vec3(x0, y, z1),
      @nav.vec3(x1, y, z1),
    ),
    @nav.triangle(
      @nav.vec3(x0, y, z0),
      @nav.vec3(x1, y, z1),
      @nav.vec3(x1, y, z0),
    ),
  ]
}

///|
fn append(target : Array[@nav.Triangle], source : Array[@nav.Triangle]) -> Unit {
  for t in source {
    target.push(t)
  }
}

///|
fn query(a : @nav.Vec3, b : @nav.Vec3, expected : Bool) -> Query {
  {
    start: a,
    goal: b,
    projection: 0.15,
    blocked_area: 0,
    area_cost: 1,
    expected,
  }
}

///|
fn base(
  id : String,
  geometry : Array[@nav.Triangle],
  queries : Array[Query],
) -> Fixture {
  {
    id,
    geometry,
    config: @nav.default_bake_config(),
    areas: [],
    connections: [],
    queries,
  }
}

///|
pub fn all() -> Array[Fixture] {
  let output : Array[Fixture] = []
  output.push(
    base("G01-flat", floor(0, 0, 8, 8, 0), [
      query(@nav.vec3(1, 0, 1), @nav.vec3(7, 0, 7), true),
    ]),
  )
  let ring = floor(0, 0, 10, 3, 0)
  append(ring, floor(0, 7, 10, 10, 0))
  append(ring, floor(0, 3, 3, 7, 0))
  append(ring, floor(7, 3, 10, 7, 0))
  output.push(
    base("G01-hole", ring, [
      query(@nav.vec3(1.5, 0, 5), @nav.vec3(8.5, 0, 5), true),
    ]),
  )
  for angle in [30, 60] {
    let h = 4.0 * @math.tan(angle.to_double() * 3.141592653589793 / 180)
    let geometry = floor(0, 0, 4, 6, 0)
    geometry.push(
      @nav.triangle(@nav.vec3(4, 0, 0), @nav.vec3(4, 0, 6), @nav.vec3(8, h, 6)),
    )
    geometry.push(
      @nav.triangle(@nav.vec3(4, 0, 0), @nav.vec3(8, h, 6), @nav.vec3(8, h, 0)),
    )
    append(geometry, floor(8, 0, 12, 6, h))
    output.push(
      base("G02-slope-\{angle}", geometry, [
        query(@nav.vec3(2, 0, 3), @nav.vec3(10, h, 3), angle == 30),
      ]),
    )
  }
  for step in [0.2, 0.6] {
    let geometry : Array[@nav.Triangle] = []
    for i = 0; i < 5; i = i + 1 {
      append(
        geometry,
        floor(
          i.to_double() * 2,
          0,
          i.to_double() * 2 + 2,
          6,
          i.to_double() * step,
        ),
      )
    }
    output.push(
      base(if step == 0.2 { "G03-stairs" } else { "G03-high-step" }, geometry, [
        query(@nav.vec3(1, 0, 3), @nav.vec3(9, 4 * step, 3), step == 0.2),
      ]),
    )
  }
  for ceiling in [1.4, 2.4] {
    let geometry = floor(0, 0, 10, 6, 0)
    for t in floor(4, 0, 6, 6, ceiling) {
      geometry.push(@nav.triangle(t.a, t.c, t.b))
    }
    let original = base(
      if ceiling == 1.4 {
        "G04-low-ceiling"
      } else {
        "G04-high-ceiling"
      },
      geometry,
      [query(@nav.vec3(2, 0, 3), @nav.vec3(8, 0, 3), ceiling == 2.4)],
    )
    output.push(original)
    if ceiling == 1.4 {
      output.push({
        ..original,
        id: "G04-short-agent",
        config: {
          ..original.config,
          voxel: { ..original.config.voxel, agent_height: 1.0, },
        },
        queries: [query(@nav.vec3(2, 0, 3), @nav.vec3(8, 0, 3), true)],
      })
    }
  }
  for width in [0.4, 1.2] {
    let geometry = floor(0, 0, 4, 6, 0)
    append(geometry, floor(4, 3 - width / 2, 6, 3 + width / 2, 0))
    append(geometry, floor(6, 0, 10, 6, 0))
    let original = base(
      if width == 0.4 {
        "G05-narrow-gate"
      } else {
        "G05-wide-gate"
      },
      geometry,
      [query(@nav.vec3(2, 0, 3), @nav.vec3(8, 0, 3), width == 1.2)],
    )
    output.push(original)
    if width == 0.4 {
      output.push({
        ..original,
        id: "G05-subcell-agent",
        config: {
          ..original.config,
          regions: { ..original.config.regions, agent_radius: 0.05, },
        },
        queries: [query(@nav.vec3(2, 0, 3), @nav.vec3(8, 0, 3), false)],
      })
      let fine = {
        ..original.config,
        voxel: { ..original.config.voxel, cell_size: 0.05, },
        detail: { ..original.config.detail, sample_distance: 0.05, },
      }
      output.push({ ..original, id: "G05-fine-large-agent", config: fine, })
      output.push({
        ..original,
        id: "G05-small-agent",
        config: { ..fine, regions: { ..fine.regions, agent_radius: 0.05, }, },
        queries: [query(@nav.vec3(2, 0, 3), @nav.vec3(8, 0, 3), true)],
      })
    }
  }
  let floors = floor(0, 0, 8, 8, 0)
  append(floors, floor(0, 0, 8, 8, 3))
  output.push(
    base("G06-two-floors", floors, [
      query(@nav.vec3(1, 0, 1), @nav.vec3(7, 0, 7), true),
      query(@nav.vec3(1, 3, 1), @nav.vec3(7, 3, 7), true),
      query(@nav.vec3(1, 0, 1), @nav.vec3(7, 3, 7), false),
    ]),
  )
  let islands = floor(0, 0, 6, 6, 0)
  append(islands, floor(10, 0, 16, 6, 2))
  let forward = query(@nav.vec3(2, 0, 3), @nav.vec3(14, 2, 3), true)
  let reverse = query(forward.goal, forward.start, false)
  let unconnected = base("G07-islands", islands, [
    { ..forward, expected: false, },
    reverse,
  ])
  output.push(unconnected)
  let connection : @nav.OffMeshConnection = {
    start: @nav.vec3(4, 0, 3),
    end: @nav.vec3(12, 2, 3),
    max_snap_distance: 0.15,
    bidirectional: false,
  }
  output.push({
    ..unconnected,
    id: "G07-one-way",
    connections: [connection],
    queries: [forward, reverse],
  })
  output.push({
    ..unconnected,
    id: "G07-two-way",
    connections: [{ ..connection, bidirectional: true, }],
    queries: [forward, { ..reverse, expected: true, }],
  })
  let weighted = base("G08-costs", ring, [
    query(@nav.vec3(1.5, 0, 5), @nav.vec3(8.5, 0, 5), true),
    {
      ..query(@nav.vec3(1.5, 0, 5), @nav.vec3(8.5, 0, 5), true),
      blocked_area: 2,
    },
    {
      ..query(@nav.vec3(1.5, 0, 5), @nav.vec3(8.5, 0, 5), true),
      area_cost: 20,
    },
  ])
  output.push({
    ..weighted,
    areas: [{ min: @nav.vec3(3, -1, 0), max: @nav.vec3(7, 1, 3), area: 2, }],
  })
  let wall = floor(0, 0, 10, 8, 0)
  // A vertical solid wall has no walkable upward face.
  wall.push(
    @nav.triangle(
      @nav.vec3(5, 0, 0),
      @nav.vec3(5, 2.5, 0),
      @nav.vec3(5, 2.5, 5),
    ),
  )
  wall.push(
    @nav.triangle(@nav.vec3(5, 0, 0), @nav.vec3(5, 2.5, 5), @nav.vec3(5, 0, 5)),
  )
  output.push(
    base("G09-wall-cliff", wall, [
      query(@nav.vec3(2, 0, 2), @nav.vec3(8, 0, 2), true),
    ]),
  )
  output
}
