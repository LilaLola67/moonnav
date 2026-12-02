"""Reproduce pinned Recast comparisons and independent path/graph checks."""
import argparse
import hashlib
import heapq
import json
import math
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PIN = "6dc1667f580357e8a2154c28b7867bea7e8ad3a7"


def execute(command, timeout=600):
    result = subprocess.run([str(v) for v in command], cwd=ROOT, capture_output=True,
                            text=True, encoding="utf-8", errors="replace", timeout=timeout)
    if result.returncode:
        raise RuntimeError(f"Command failed: {command[0]}\n{result.stderr[-3000:]}")
    return result.stdout


def xyz(p):
    return (p["x"], p["y"], p["z"])


def distance(a, b):
    return math.dist(a, b)


def height_at(p, tri):
    a, b, c = tri
    denominator = (b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
    if abs(denominator) < 1e-12:
        return None
    u = ((b[2]-c[2])*(p[0]-c[0])+(c[0]-b[0])*(p[2]-c[2]))/denominator
    v = ((c[2]-a[2])*(p[0]-c[0])+(a[0]-c[0])*(p[2]-c[2]))/denominator
    w = 1-u-v
    return u*a[1]+v*b[1]+w*c[1] if min(u, v, w) >= -1e-7 else None


def triangles(mesh):
    return [[tuple(xyz(t[k]) for k in ("a", "b", "c")) for t in row] for row in mesh["details"]]


def dijkstra(mesh, path, spec):
    polys = mesh["polygons"]
    centers = [tuple(sum(v[axis] for v in p["vertices"])/len(p["vertices"]) for axis in ("x", "y", "z")) for p in polys]
    start, goal = path["polygon_indices"][0], path["polygon_indices"][-1]
    costs = {start: 0.0}
    queue = [(0.0, start)]
    while queue:
        cost, i = heapq.heappop(queue)
        if cost != costs[i]:
            continue
        if i == goal:
            assert math.isclose(cost, path["search_cost"], rel_tol=1e-7, abs_tol=1e-7)
            return
        for portal in mesh["portals"][i]:
            j = portal["to"]
            if spec["blocked_area"] and polys[j]["area"] == spec["blocked_area"]:
                continue
            edge = distance(centers[i], centers[j])
            if portal["off_mesh"]:
                a, b = xyz(portal["a"]), xyz(portal["landing_a"])
                edge = distance(centers[i], a)+distance(a, b)+distance(b, centers[j])
            weight = sum(spec["area_cost"] if polys[k]["area"] == 2 else 1.0 for k in (i, j))/2
            candidate = cost + edge*weight
            if candidate < costs.get(j, math.inf):
                costs[j] = candidate
                heapq.heappush(queue, (candidate, j))
    raise AssertionError("Returned corridor has no graph path")


def check_moon_path(fixture, query):
    spec, actual = query["spec"], query["actual"]
    assert actual["ok"] == spec["expected"], (fixture["id"], spec, actual)
    if not actual["ok"]:
        return 0
    mesh, path = fixture["mesh"], actual["path"]
    polys = mesh["polygons"]
    indices = path["polygon_indices"]
    assert all(polys[i]["area"] != spec["blocked_area"] for i in indices)
    assert all(any(p["to"] == b for p in mesh["portals"][a]) for a, b in zip(indices, indices[1:]))
    points = [xyz(p) for p in path["points"]]
    assert all(math.isfinite(n) for p in points for n in p)
    assert distance(points[0], xyz(spec["start"])) <= spec["projection"]+1e-7
    assert distance(points[-1], xyz(spec["goal"])) <= spec["projection"]+1e-7
    assert math.isclose(sum(distance(a, b) for a, b in zip(points, points[1:])), path["length"], rel_tol=1e-7, abs_tol=1e-7)
    dijkstra(mesh, path, spec)
    faces = triangles(mesh)
    corridor_faces = [t for i in indices for t in faces[i]]
    samples = 0
    for index, (a, b) in enumerate(zip(points, points[1:])):
        if index in path["off_mesh_segments"]:
            assert any(p["off_mesh"] and distance(xyz(p["a"]), a)<1e-6 and distance(xyz(p["landing_a"]), b)<1e-6 for i in indices for p in mesh["portals"][i])
            continue
        if index in path["step_segments"]:
            assert math.hypot(a[0]-b[0], a[2]-b[2]) < 1e-6
            assert abs(a[1]-b[1]) <= mesh["grid"]["climb_voxels"]*mesh["grid"]["cell_height"]+mesh["grid"]["cell_height"]+1e-7
            continue
        count = max(1, math.ceil(distance(a, b)/0.05))
        for j in range(count+1):
            p = tuple(a[k]+(b[k]-a[k])*j/count for k in range(3))
            heights = [height_at(p, t) for t in corridor_faces]
            assert any(h is not None and abs(h-p[1])<1e-6 for h in heights), (fixture["id"], "off corridor", p)
            # An independent source-surface check catches self-consistent bad detail meshes.
            source = [tuple(xyz(t[k]) for k in ("a", "b", "c")) for t in fixture["geometry"]]
            source_heights = [height_at(p, t) for t in source]
            assert any(h is not None and abs(h-p[1])<=mesh["grid"]["cell_height"]+1e-6 for h in source_heights), (fixture["id"], "off source", p)
            if fixture["id"] in ("G01-hole", "G08-costs"):
                dx, dz = max(3-p[0], 0, p[0]-7), max(3-p[2], 0, p[2]-7)
                assert math.hypot(dx, dz) >= fixture["config"]["regions"]["agent_radius"]-mesh["grid"]["cell_size"]-1e-6
            if fixture["id"] == "G09-wall-cliff":
                assert math.hypot(p[0]-5, max(0, p[2]-5)) >= fixture["config"]["regions"]["agent_radius"]-1e-6
            samples += 1
    return samples


def reference_input(fixture):
    cfg = fixture["config"]
    v, r, p, d = (cfg[k] for k in ("voxel", "regions", "polygons", "detail"))
    rows = [[v["cell_size"], v["cell_height"], v["agent_height"], v["max_climb"], v["max_slope_degrees"], r["agent_radius"], r["min_region_area"], r["merge_region_area"], p["max_vertices_per_polygon"], p["contour_max_error"], d["sample_distance"], d["max_error"]], [len(fixture["geometry"])]]
    rows.extend([n for k in ("a", "b", "c") for n in xyz(t[k])] for t in fixture["geometry"])
    rows.append([len(fixture["areas"])])
    rows.extend([*xyz(b["min"]), *xyz(b["max"]), b["area"]] for b in fixture["areas"])
    rows.append([len(fixture["connections"])])
    rows.extend([*xyz(c["start"]), *xyz(c["end"]), c["radius"], int(c["bidirectional"])] for c in fixture["connections"])
    rows.append([len(fixture["queries"])])
    rows.extend([*xyz(q["spec"]["start"]), *xyz(q["spec"]["goal"]), q["spec"]["projection"], q["spec"]["blocked_area"], q["spec"]["area_cost"]] for q in fixture["queries"])
    return "\n".join(" ".join(str(v) for v in row) for row in rows)+"\n"


def compare_values(a, b, path=""):
    if isinstance(a, bool) or isinstance(a, str) or a is None:
        assert a == b, path
    elif isinstance(a, (int, float)):
        assert math.isclose(a, b, rel_tol=1e-6, abs_tol=1e-6), path
    elif isinstance(a, list):
        assert len(a) == len(b), path
        for i, (x, y) in enumerate(zip(a, b)):
            compare_values(x, y, f"{path}/{i}")
    else:
        assert a.keys() == b.keys(), path
        for key in a:
            compare_values(a[key], b[key], f"{path}/{key}")


def compare_compact(fixture, ref):
    moon = fixture["compact"]
    mkeys = [(s["x"], s["z"], s["floor"]) for s in moon]
    rkeys = [tuple(s[:3]) for s in ref["compact"]]
    columns = {}
    for key in mkeys:
        columns.setdefault(key[:2], []).append(key)
    mapping, heights, unmatched = {}, [], []
    used = set()
    for key in rkeys:
        candidates = [v for v in columns.get(key[:2], []) if v not in used and abs(v[2]-key[2]) <= 1]
        if candidates:
            match = min(candidates, key=lambda v: abs(v[2]-key[2]))
            mapping[key] = match
            used.add(match)
            heights.append(abs(match[2]-key[2]))
        else:
            mapping[key] = key
            unmatched.append(key)
    medges = {(mkeys[i], mkeys[j]) for i, links in enumerate(fixture["compact_links"]) for j in links}
    redges = {(mapping[rkeys[i]], mapping[rkeys[j]]) for i, span in enumerate(ref["compact"]) for j in span[4]}
    mesh = fixture["mesh"]
    mactive = {mkeys[i] for i, region in enumerate(mesh["region_ids"]) if region}
    ractive = {mapping[rkeys[i]] for i, region in enumerate(ref["regions"]) if region[0] and region[1]}
    def nearest(key, target):
        for radius in range(21):
            candidates = []
            for dx in range(-radius, radius+1):
                for dz in range(-radius, radius+1):
                    if max(abs(dx), abs(dz)) != radius:
                        continue
                    if any((key[0]+dx, key[1]+dz, key[2]+dy) in target for dy in (-1, 0, 1)):
                        candidates.append(math.hypot(dx, dz))
            if candidates:
                return min(candidates)
        return math.inf
    boundary_delta = max([nearest(k, ractive) for k in mactive-ractive]+[nearest(k, mactive) for k in ractive-mactive]+[0])
    assert boundary_delta <= 1+1e-7, (fixture["id"], "boundary difference exceeds one cell", boundary_delta)
    return {"compact_moon": len(mkeys), "compact_reference": len(rkeys), "matched_within_one_vertical_voxel": len(used), "compact_moon_unmatched": len(set(mkeys)-used), "compact_reference_unmatched": len(unmatched), "max_matched_height_delta_voxels": max(heights, default=0), "compact_directed_edge_difference": len(medges^redges), "active_moon": len(mactive), "active_reference": len(ractive), "active_difference": len(mactive^ractive), "max_active_boundary_delta_cells": boundary_delta}


def check_reference_points(fixture, ref):
    count, max_error, endpoint_delta = 0, 0.0, 0.0
    for q, other in zip(fixture["queries"], ref["queries"]):
        if not other["ok"]:
            continue
        for point in other["points"]:
            heights = [height_at(point, tri) for tri in ref["details"]]
            error = min((abs(h-point[1]) for h in heights if h is not None), default=math.inf)
            assert error <= fixture["config"]["voxel"]["cell_height"]+1e-5, (fixture["id"], "reference height", error)
            max_error = max(max_error, error)
            count += 1
        moon_points = q["actual"]["path"]["points"]
        for i in (0, -1):
            delta = abs(other["points"][i][1]-moon_points[i]["y"])
            endpoint_delta = max(endpoint_delta, delta)
    return {"reference_points_checked": count, "reference_max_surface_height_error": max_error, "max_query_endpoint_height_delta": endpoint_delta}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference", type=Path, required=True)
    parser.add_argument("--upstream", type=Path, required=True)
    parser.add_argument("--reference-build", default="CMake Release, C++17, default 32-bit Detour references")
    parser.add_argument("--targets", nargs="+", default=["wasm-gc", "js", "native"])
    parser.add_argument("--report", type=Path, default=Path("docs/validation/recast-comparison.json"))
    args = parser.parse_args()
    assert execute(["git", "-C", args.upstream.resolve(), "rev-parse", "HEAD"]).strip() == PIN
    folder = ROOT/"_build/validation"
    folder.mkdir(parents=True, exist_ok=True)
    baseline = None
    for target in args.targets:
        fixtures = json.loads(execute(["moon", "run", "cmd/verify", "--release", "--target", target, "--deny-warn"]))
        (folder/f"{target}.json").write_text(json.dumps(fixtures), encoding="utf-8", newline="\n")
        if baseline is None:
            baseline = fixtures
        else:
            compare_values(baseline, fixtures, target)
        print(f"Generated {len(fixtures)} fixtures on {target}", flush=True)
    reports = []
    for fixture in baseline:
        samples = sum(check_moon_path(fixture, q) for q in fixture["queries"])
        input_path = folder/(fixture["id"]+".scene")
        source = reference_input(fixture)
        input_path.write_text(source, encoding="utf-8", newline="\n")
        ref = json.loads(execute([args.reference.resolve(), input_path]))
        (folder/(fixture["id"]+".reference.json")).write_text(json.dumps(ref), encoding="utf-8", newline="\n")
        for expected, actual in zip(fixture["queries"], ref["queries"]):
            assert expected["spec"]["expected"] == actual["ok"], (fixture["id"], "upstream reachability mismatch", expected["spec"], actual)
        assert len(ref["queries"]) == len(fixture["queries"])
        mesh = fixture["mesh"]
        raw_moon, raw_ref = set(map(tuple,fixture["solid"])), set(map(tuple,ref["solid"]))
        reports.append({"fixture": fixture["id"], "input_sha256": hashlib.sha256(source.encode()).hexdigest(), "queries": len(fixture["queries"]), "reachability_agrees": True, "independent_samples": samples, "moon_polygons": len(mesh["polygons"]), "reference_polygons": ref["polygons"], "solid_moon": len(raw_moon), "solid_reference": len(raw_ref), "solid_exact_record_difference": len(raw_moon^raw_ref), **compare_compact(fixture, ref), **check_reference_points(fixture, ref)})
        print(f"Passed {fixture['id']}: {len(fixture['queries'])} queries, {samples} independent samples", flush=True)
    report = {"schema_version": 1, "reference": {"repository": "https://github.com/recastnavigation/recastnavigation", "commit": PIN, "region_algorithm": "watershed", "build": args.reference_build, "normalization": "one vertical voxel lower padding; integer agent dimensions computed from double ratios; default walkable area=1"}, "targets": args.targets, "fixtures": reports, "unexplained_reachability_differences": 0, "generated_artifacts": "_build/validation (regenerate locally)"}
    destination = ROOT/args.report
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
