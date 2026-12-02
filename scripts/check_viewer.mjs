import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const kernelPath = resolve(process.argv[2] || 'viewer/generated/moonnav.mjs');
const { request } = await import(pathToFileURL(kernelPath).href);
const call = data => JSON.parse(request(JSON.stringify(data)));
for (const scene of ['game', 'editor', 'simulation']) {
  const loaded = call({ action: 'scene', scene });
  assert.equal(loaded.ok, true, loaded.error);
  assert.ok(loaded.diagnostics.polygons > 0);
  assert.ok(loaded.diagnostics.components > 0);
  assert.ok(loaded.diagnostics.boundary_length > 0);
  const query = { action: 'query', start: loaded.start, goal: loaded.goal };
  const path = call(query);
  assert.equal(path.ok, true, path.error);
  assert.ok(path.path.length > 0);
  if (scene === 'game') {
    const reroute = call({ ...query, block_area: true });
    assert.equal(reroute.ok, true, reroute.error);
    const mesh = JSON.parse(loaded.mesh);
    assert.ok(reroute.path.polygon_indices.every(i => mesh.polygons[i].area !== 2));
  }
  if (scene === 'simulation') {
    assert.equal(loaded.diagnostics.components, 2);
    assert.equal(path.path.off_mesh_segments.length, 1);
    assert.equal(call({ ...query, start: loaded.goal, goal: loaded.start }).ok, false);
  }
  assert.equal(call({ action: 'load', source: '{bad' }).ok, false);
  assert.equal(call(query).ok, true, 'failed load must preserve the previous mesh');
  const saved = call({ action: 'export' });
  assert.equal(saved.ok, true);
  assert.equal(call({ action: 'load', source: saved.mesh }).ok, true);
  assert.equal(call(query).ok, true);
}
assert.equal(call({ action: 'scene', scene: 'game', height: 0 }).ok, false);
assert.equal(call({ action: 'unknown' }).ok, false);
assert.equal(JSON.parse(request('{')).ok, false);
console.log('Viewer kernel passed all three scenes, rerouting, transfers and data round trips.');
