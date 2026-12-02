const $ = id => document.getElementById(id);
const canvas = $('scene');
const ctx = canvas.getContext('2d');
const worker = new Worker('./worker.js', { type: 'module' });
const pending = new Map();
let requestId = 0;
let workerFailure = null;
worker.onmessage = ({ data }) => {
  const resolve = pending.get(data.id);
  if (resolve) { pending.delete(data.id); resolve(data.result); }
};
worker.onerror = event => {
  workerFailure = `无法加载导航核心：${event.message || '请检查模块 MIME 类型及浏览器支持'}。请先运行查看器构建脚本。`;
  console.error(workerFailure);
  status(workerFailure, true);
  busy(false);
  for (const resolve of pending.values()) resolve({ ok: false, error: workerFailure });
  pending.clear();
};
function call(payload) {
  if (workerFailure) return Promise.resolve({ ok: false, error: workerFailure });
  return new Promise(resolve => {
    const id = ++requestId;
    pending.set(id, resolve);
    worker.postMessage({ id, payload });
  });
}

const descriptions = {
  game: ['关卡寻路', '绕过中央缺口，再沿坡道抵达高处。关闭区域 2，观察路线如何重新规划。'],
  editor: ['OBJ 编辑', '从三角化 OBJ 构建导航数据。低屋顶限制可通行范围，降低身高后重新烘焙可查看变化。'],
  simulation: ['平台转移', '两座不同高度的平台通过单向离网连接相通。交换起终点，可检查反向通行限制。'],
};
const state = {
  scene: 'game', custom: false, loadedData: false, mesh: null, geometry: [], path: null, diagnostics: null,
  picking: 'start', yaw: -0.55, pitch: 0.83, zoom: 1, scale: 20,
  center: { x: 0, y: 0, z: 0 }, bounds: null, dirty: true, playing: false,
  animationStart: 0, width: 1, height: 1, querySequence: 0,
};
function status(message, error = false) {
  $('status').textContent = message;
  $('status').classList.toggle('error', error);
}
function busy(value, message = '正在烘焙场景…') {
  $('busy').hidden = !value;
  $('busy').querySelector('strong').textContent = message;
  document.querySelectorAll('button').forEach(button => { button.disabled = value; });
  $('bake').disabled = value || state.loadedData;
}
function number(id) {
  const value = Number($(id).value);
  if (!$(id).value.trim() || !Number.isFinite(value)) throw new Error('请填写有效的参数和坐标。');
  return value;
}
function point(prefix) { return { x: number(`${prefix}-x`), y: number(`${prefix}-y`), z: number(`${prefix}-z`) }; }
function setPoint(prefix, value) {
  for (const axis of ['x', 'y', 'z']) $(`${prefix}-${axis}`).value = Number(value[axis].toFixed(4));
}
function parameters() { return { radius: number('radius'), height: number('height'), climb: number('climb') }; }
function updateStats() {
  const report = state.diagnostics;
  $('stat-polygons').textContent = report?.polygons ?? '—';
  $('stat-regions').textContent = report ? `${report.regions} / ${report.holes}` : '—';
  $('stat-area').textContent = report ? `${report.surface_area.toFixed(1)} m²` : '—';
  $('mesh-detail').textContent = report ? `地面连通块 ${report.components} · 边界投影周长 ${report.boundary_length.toFixed(1)} m` : '静态场景';
  $('stat-length').textContent = state.path ? `${state.path.length.toFixed(2)} m` : '—';
  $('stat-points').textContent = state.path ? `${state.path.polygon_indices.length} / ${state.path.points.length}` : '—';
  $('path-detail').textContent = state.path
    ? `台阶 ${state.path.step_segments.length} · 离网转移 ${state.path.off_mesh_segments.length}`
    : '静态场景 · 三维路径';
}
async function query() {
  if (!state.mesh) return;
  const sequence = ++state.querySequence;
  try {
    const result = await call({ action: 'query', start: point('start'), goal: point('goal'),
      projection: number('projection'), block_area: $('block-area').checked, area_cost: number('area-cost') });
    if (sequence !== state.querySequence) return;
    state.path = result.ok ? result.path : null;
    state.playing = false;
    $('play').setAttribute('aria-pressed', 'false');
    $('play').textContent = '▶ 播放路径';
    status(result.ok ? `路径已生成 · ${result.path.polygon_indices.length} 个凸面 · 图搜索代价 ${result.path.search_cost.toFixed(2)}` : result.error, !result.ok);
    updateStats(); state.dirty = true;
  } catch (error) { status(error.message, true); }
}
function applyScene(result, reset = true) {
  ++state.querySequence;
  state.playing = false;
  $('play').setAttribute('aria-pressed', 'false');
  $('play').textContent = '▶ 播放路径';
  state.mesh = JSON.parse(result.mesh);
  state.geometry = result.geometry || [];
  state.diagnostics = result.diagnostics;
  state.path = null;
  setPoint('start', result.start); setPoint('goal', result.goal);
  if (result.obj !== undefined) $('obj-source').value = result.obj;
  const config = state.mesh.bake_config;
  if (config) {
    $('radius').value = config.regions.agent_radius;
    $('height').value = config.voxel.agent_height;
    $('climb').value = config.voxel.max_climb;
  }
  const vertices = [];
  for (const t of state.geometry) vertices.push(t.a, t.b, t.c);
  for (const p of state.mesh.polygons) vertices.push(...p.vertices);
  if (!vertices.length) vertices.push({ x: 0, y: 0, z: 0 }, { x: 8, y: 2, z: 8 });
  const low = { x: Infinity, y: Infinity, z: Infinity };
  const high = { x: -Infinity, y: -Infinity, z: -Infinity };
  for (const p of vertices) for (const axis of ['x', 'y', 'z']) { low[axis] = Math.min(low[axis], p[axis]); high[axis] = Math.max(high[axis], p[axis]); }
  state.bounds = { low, high };
  state.center = { x: (low.x + high.x) / 2, y: (low.y + high.y) / 2, z: (low.z + high.z) / 2 };
  if (reset) { state.yaw = -0.55; state.pitch = 0.83; state.zoom = 1; }
  updateStats(); fit(); state.dirty = true;
}
async function bake(scene = state.scene, useObj = state.custom) {
  try {
    const payload = { action: useObj ? 'obj' : 'scene', scene, ...parameters() };
    if (useObj) payload.source = $('obj-source').value;
    busy(true);
    const result = await call(payload);
    if (!result.ok) { status(`烘焙失败，保留上一个场景。${result.error}`, true); return; }
    state.scene = scene; state.custom = useObj; state.loadedData = false;
    const info = descriptions[scene];
    $('scene-title').textContent = useObj ? '自定义 OBJ' : info[0];
    $('description').textContent = useObj ? '从本地三角化 OBJ 烘焙导航数据，选择路径端点并检查结果。' : info[1];
    document.querySelectorAll('[data-scene]').forEach(button => button.setAttribute('aria-pressed', String(!useObj && button.dataset.scene === scene)));
    applyScene(result);
    await query();
  } catch (error) { status(error.message, true); }
  finally { busy(false); }
}

function baseProject(p) {
  const x = p.x - state.center.x, y = p.y - state.center.y, z = p.z - state.center.z;
  const rx = x * Math.cos(state.yaw) - z * Math.sin(state.yaw);
  const rz = x * Math.sin(state.yaw) + z * Math.cos(state.yaw);
  return { x: rx, y: rz * Math.sin(state.pitch) - y * Math.cos(state.pitch), depth: rz * Math.cos(state.pitch) + y * Math.sin(state.pitch) };
}
function project(p) {
  const q = baseProject(p);
  return { x: state.width / 2 + q.x * state.scale, y: state.height / 2 + q.y * state.scale, depth: q.depth };
}
function fit() {
  if (!state.bounds) return;
  const { low, high } = state.bounds;
  const corners = [];
  for (const x of [low.x, high.x]) for (const y of [low.y, high.y + 1]) for (const z of [low.z, high.z]) corners.push(baseProject({ x, y, z }));
  const xs = corners.map(p => p.x), ys = corners.map(p => p.y);
  const width = Math.max(1, Math.max(...xs) - Math.min(...xs));
  const height = Math.max(1, Math.max(...ys) - Math.min(...ys));
  state.scale = Math.min(state.width / (width + 2), state.height / (height + 2)) * 0.83 * state.zoom;
}
function polygon(points, fill, stroke, lineWidth = 1) {
  if (!points.length) return;
  const screen = points.map(project);
  ctx.beginPath(); ctx.moveTo(screen[0].x, screen[0].y);
  for (const p of screen.slice(1)) ctx.lineTo(p.x, p.y);
  ctx.closePath();
  if (fill) { ctx.fillStyle = fill; ctx.fill(); }
  if (stroke) { ctx.strokeStyle = stroke; ctx.lineWidth = lineWidth; ctx.stroke(); }
}
function line(a, b, color, width = 1, dash = []) {
  const p = project(a), q = project(b);
  ctx.beginPath(); ctx.moveTo(p.x, p.y); ctx.lineTo(q.x, q.y);
  ctx.strokeStyle = color; ctx.lineWidth = width; ctx.setLineDash(dash); ctx.stroke(); ctx.setLineDash([]);
}
function marker(p, color, label, radius = 5) {
  const q = project(p);
  ctx.beginPath(); ctx.arc(q.x, q.y, radius + 3, 0, Math.PI * 2); ctx.fillStyle = '#fff'; ctx.fill();
  ctx.beginPath(); ctx.arc(q.x, q.y, radius, 0, Math.PI * 2); ctx.fillStyle = color; ctx.fill();
  if (label) { ctx.font = '11px "Segoe UI", "Microsoft YaHei", sans-serif'; ctx.fillStyle = '#455d7d'; ctx.fillText(label, q.x + 11, q.y - 7); }
}
function drawGrid() {
  if (!state.bounds) return;
  const { low, high } = state.bounds;
  const extent = Math.max(high.x - low.x, high.z - low.z, 1);
  const step = Math.pow(10, Math.floor(Math.log10(extent / 12)));
  const spacing = Math.max(step, extent / 60);
  const x0 = Math.floor((low.x - spacing * 2) / spacing) * spacing;
  const z0 = Math.floor((low.z - spacing * 2) / spacing) * spacing;
  const y = low.y - 0.05;
  for (let i = 0; i < 65 && x0 + i * spacing <= high.x + spacing * 2; i++) line({ x: x0 + i * spacing, y, z: z0 }, { x: x0 + i * spacing, y, z: high.z + spacing * 2 }, '#e6ecf4');
  for (let i = 0; i < 65 && z0 + i * spacing <= high.z + spacing * 2; i++) line({ x: x0, y, z: z0 + i * spacing }, { x: high.x + spacing * 2, y, z: z0 + i * spacing }, '#e6ecf4');
}
function drawAgent(p) {
  const config = state.mesh.bake_config;
  const radius = Math.max(0.07, config?.regions.agent_radius ?? state.mesh.region_config.agent_radius);
  const height = config?.voxel.agent_height ?? state.mesh.grid.walkable_height * state.mesh.grid.cell_height;
  const bottom = [], top = [];
  for (let i = 0; i < 20; i++) {
    const angle = i * Math.PI * 2 / 20;
    bottom.push({ x: p.x + Math.cos(angle) * radius, y: p.y, z: p.z + Math.sin(angle) * radius });
    top.push({ x: bottom[i].x, y: p.y + height, z: bottom[i].z });
  }
  polygon(bottom, '#4269e81b', '#4269e859'); polygon(top, '#4269e812', '#4269e877');
  for (const i of [0, 5, 10, 15]) line(bottom[i], top[i], '#4269e85e');
}
function animatedPoint(time) {
  const path = state.path;
  if (!path || path.points.length < 2 || !state.playing) return path?.points[0] || point('start');
  let remaining = ((time - state.animationStart) / 1000 * 2) % Math.max(path.length, 0.001);
  for (let i = 1; i < path.points.length; i++) {
    const a = path.points[i - 1], b = path.points[i];
    const length = Math.hypot(b.x - a.x, b.y - a.y, b.z - a.z);
    if (remaining <= length) {
      const t = length ? remaining / length : 0;
      const p = { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t };
      if (path.off_mesh_segments.includes(i - 1)) p.y += 4 * t * (1 - t);
      return p;
    }
    remaining -= length;
  }
  return path.points[path.points.length - 1];
}
function draw(time = 0) {
  ctx.clearRect(0, 0, state.width, state.height);
  const gradient = ctx.createLinearGradient(0, 0, state.width, state.height);
  gradient.addColorStop(0, '#fcfdff'); gradient.addColorStop(1, '#f2f6fb');
  ctx.fillStyle = gradient; ctx.fillRect(0, 0, state.width, state.height);
  drawGrid();
  if (!state.mesh) return;
  const faces = [], corridor = new Set(state.path?.polygon_indices || []);
  if ($('layer-raw').checked) for (const t of state.geometry.slice(0, 100000)) faces.push({ points: [t.a, t.b, t.c], fill: '#8796ac22', stroke: '#8292a635' });
  let rendered = 0;
  if ($('layer-nav').checked) {
    for (let i = 0; i < state.mesh.details.length && rendered < 100000; i++) {
      const p = state.mesh.polygons[i];
      const highlighted = $('layer-corridor').checked && corridor.has(i);
      const fill = highlighted ? '#6586e68c' : p.area === 2 ? '#efc37599' : ['#65bfb2a0', '#7cc9bca0', '#52b6a9a0'][p.region % 3];
      for (const t of state.mesh.details[i]) {
        if (rendered++ >= 100000) break;
        faces.push({ points: [t.a, t.b, t.c], fill, stroke: $('layer-details').checked ? '#487e8166' : null });
      }
    }
  }
  for (const face of faces) face.depth = face.points.reduce((sum, p) => sum + project(p).depth, 0) / face.points.length;
  faces.sort((a, b) => a.depth - b.depth);
  for (const face of faces) polygon(face.points, face.fill, face.stroke, 0.6);
  if ($('layer-nav').checked) {
    for (let i = 0; i < Math.min(state.mesh.polygons.length, 50000); i++) {
      const highlight = $('layer-corridor').checked && corridor.has(i);
      polygon(state.mesh.polygons[i].vertices, null, highlight ? '#3f65d9b0' : '#2a918064', highlight ? 1.6 : 0.8);
    }
  }
  if ($('layer-contours').checked) {
    let vertices = 0;
    for (const contour of state.mesh.contours) {
      vertices += contour.vertices.length;
      if (vertices > 100000) break;
      polygon(contour.vertices, null, contour.hole ? '#c2776acc' : '#69849acc', 1.4);
    }
  }
  if ($('layer-links').checked) for (const row of state.mesh.portals.slice(0, 50000)) for (const portal of row.slice(0, 64)) {
    if (!portal.off_mesh) continue;
    line(portal.a, portal.landing_a, '#e79350', 2, [6, 5]);
    const a = project(portal.a), b = project(portal.landing_a);
    const x = a.x + (b.x - a.x) * 0.65, y = a.y + (b.y - a.y) * 0.65, angle = Math.atan2(b.y - a.y, b.x - a.x);
    ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x - 9 * Math.cos(angle - 0.45), y - 9 * Math.sin(angle - 0.45)); ctx.moveTo(x, y); ctx.lineTo(x - 9 * Math.cos(angle + 0.45), y - 9 * Math.sin(angle + 0.45)); ctx.strokeStyle = '#e79350'; ctx.lineWidth = 2; ctx.stroke();
  }
  if (state.path && $('layer-path').checked) {
    for (let i = 1; i < state.path.points.length; i++) {
      const off = state.path.off_mesh_segments.includes(i - 1), step = state.path.step_segments.includes(i - 1);
      const a = state.path.points[i - 1], b = state.path.points[i];
      line(a, b, '#ffffffdc', 6);
      line(a, b, off ? '#df8b47' : step ? '#9a79d6' : '#4269e8', 3, off ? [6, 4] : []);
    }
    for (const p of state.path.points) marker(p, '#5577df', '', 1.7);
  }
  try {
    if ($('layer-agent').checked) drawAgent(animatedPoint(time));
    marker(state.path?.points[0] || point('start'), '#19aa8e', '起点');
    marker(state.path?.points.at(-1) || point('goal'), '#e8a052', '终点');
  } catch { /* Keep the last valid scene visible while a coordinate is being edited. */ }
}
function frame(time) {
  if (state.dirty || state.playing) { draw(time); state.dirty = false; }
  requestAnimationFrame(frame);
}
new ResizeObserver(() => {
  const rect = canvas.getBoundingClientRect(), ratio = window.devicePixelRatio || 1;
  state.width = rect.width; state.height = rect.height;
  canvas.width = Math.round(rect.width * ratio); canvas.height = Math.round(rect.height * ratio);
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0); fit(); state.dirty = true;
}).observe(canvas);

let drag = null;
canvas.addEventListener('pointerdown', event => { drag = { x: event.clientX, y: event.clientY, yaw: state.yaw, pitch: state.pitch, moved: false }; canvas.setPointerCapture(event.pointerId); });
canvas.addEventListener('pointermove', event => {
  if (!drag) return;
  const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
  if (Math.hypot(dx, dy) > 4) drag.moved = true;
  if (drag.moved) { state.yaw = drag.yaw + dx * 0.008; state.pitch = Math.max(0.2, Math.min(1.5, drag.pitch + dy * 0.006)); fit(); state.dirty = true; }
});
canvas.addEventListener('pointerup', event => {
  const wasDragged = drag?.moved; drag = null;
  if (wasDragged || !state.mesh || !$('busy').hidden) return;
  const rect = canvas.getBoundingClientRect(), x = event.clientX - rect.left, y = event.clientY - rect.top;
  let selected = null, closest = -Infinity;
  let inspected = 0;
  picking: for (const faces of state.mesh.details) for (const triangle of faces) {
    if (inspected++ >= 100000) break picking;
    const vertices = [triangle.a, triangle.b, triangle.c], p = vertices.map(project);
    const denominator = (p[1].y - p[2].y) * (p[0].x - p[2].x) + (p[2].x - p[1].x) * (p[0].y - p[2].y);
    if (!denominator) continue;
    const a = ((p[1].y - p[2].y) * (x - p[2].x) + (p[2].x - p[1].x) * (y - p[2].y)) / denominator;
    const b = ((p[2].y - p[0].y) * (x - p[2].x) + (p[0].x - p[2].x) * (y - p[2].y)) / denominator;
    const c = 1 - a - b;
    if (Math.min(a, b, c) < -1e-7) continue;
    const depth = a * p[0].depth + b * p[1].depth + c * p[2].depth;
    if (depth > closest) {
      closest = depth;
      selected = Object.fromEntries(['x', 'y', 'z'].map(axis => [axis, a * vertices[0][axis] + b * vertices[1][axis] + c * vertices[2][axis]]));
    }
  }
  if (selected) { setPoint(state.picking, selected); query(); }
});
canvas.addEventListener('pointercancel', () => { drag = null; });
canvas.addEventListener('wheel', event => { event.preventDefault(); state.zoom = Math.max(0.3, Math.min(5, state.zoom * Math.exp(-event.deltaY * 0.001))); fit(); state.dirty = true; }, { passive: false });
canvas.addEventListener('keydown', event => {
  if (event.key === 'ArrowLeft') state.yaw -= 0.1;
  else if (event.key === 'ArrowRight') state.yaw += 0.1;
  else if (event.key === 'ArrowUp') state.pitch = Math.min(1.5, state.pitch + 0.05);
  else if (event.key === 'ArrowDown') state.pitch = Math.max(0.2, state.pitch - 0.05);
  else return;
  event.preventDefault(); fit(); state.dirty = true;
});

document.querySelectorAll('[data-scene]').forEach(button => button.addEventListener('click', () => { $('block-area').checked = false; bake(button.dataset.scene, false); }));
$('bake').addEventListener('click', () => bake());
$('bake-obj').addEventListener('click', () => bake('editor', true));
$('query').addEventListener('click', query);
$('block-area').addEventListener('change', query);
$('area-cost').addEventListener('change', query);
$('swap').addEventListener('click', () => { try { const a = point('start'), b = point('goal'); setPoint('start', b); setPoint('goal', a); query(); } catch (error) { status(error.message, true); } });
for (const mode of ['start', 'goal']) $(`pick-${mode}`).addEventListener('click', () => {
  state.picking = mode;
  for (const other of ['start', 'goal']) $(`pick-${other}`).setAttribute('aria-pressed', String(other === mode));
});
document.querySelectorAll('.layer-grid input').forEach(input => input.addEventListener('change', () => { state.dirty = true; }));
$('reset-view').addEventListener('click', () => { state.yaw = -0.55; state.pitch = 0.83; state.zoom = 1; fit(); state.dirty = true; });
$('play').addEventListener('click', () => {
  if (!state.path) return;
  state.playing = !state.playing; state.animationStart = performance.now(); state.dirty = true;
  $('play').setAttribute('aria-pressed', String(state.playing)); $('play').textContent = state.playing ? 'Ⅱ 暂停播放' : '▶ 播放路径';
});
$('save-data').addEventListener('click', async () => {
  const result = await call({ action: 'export' });
  if (!result.ok) { status(result.error, true); return; }
  const url = URL.createObjectURL(new Blob([result.mesh], { type: 'application/json' }));
  const anchor = document.createElement('a'); anchor.href = url; anchor.download = 'moonnav-scene.nav.json'; anchor.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000); status('导航数据已导出。');
});
$('load-data').addEventListener('click', () => $('data-file').click());
$('open-obj').addEventListener('click', () => $('obj-file').click());
$('data-file').addEventListener('change', async event => {
  const file = event.target.files[0]; if (!file) return;
  try {
    if (file.size > 64000000) throw new Error('查看器支持导入不超过 64 MB 的导航文件。');
    busy(true, '正在校验导航数据…');
    const result = await call({ action: 'load', source: await file.text() });
    if (!result.ok) { status(`导入失败，保留上一个场景。${result.error}`, true); return; }
    state.custom = false; state.loadedData = true; applyScene(result);
    document.querySelectorAll('[data-scene]').forEach(button => button.setAttribute('aria-pressed', 'false'));
    $('scene-title').textContent = '导航数据'; $('description').textContent = '已加载并校验保存的数据。可继续查询路径，或切换示例重新烘焙。';
    await query();
  } catch (error) { status(error.message, true); }
  finally { busy(false); event.target.value = ''; }
});
$('obj-file').addEventListener('change', async event => {
  const file = event.target.files[0]; if (!file) return;
  if (file.size > 16000000) { status('OBJ 文件不能超过 16 MB。', true); return; }
  $('obj-source').value = await file.text();
  document.querySelector('.obj-panel').open = true;
  await bake('editor', true); event.target.value = '';
});
requestAnimationFrame(frame);
bake('game', false);
