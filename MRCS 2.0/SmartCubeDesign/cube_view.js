// Smart cube tab of viewer.html (100 mm DIY smart cube).
import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { STLLoader } from "three/addons/loaders/STLLoader.js";

document.title = "MRCS smart cube – 3D viewer";
document.getElementById("panel").innerHTML = `<details open>
  <summary><b>MRCS smart cube (100 mm)</b> – click to hide</summary>
  <label>Explode <input id="explode" type="range" min="0" max="60" value="0"></label>
  <label>Cut-away (slice off the front, 51 = through the middle) <input id="cut" type="range" min="0" max="100" value="0"></label>
  <label><input id="showCore" type="checkbox" checked> Core (hollow, sensors, inserts)</label>
  <label><input id="showCentres" type="checkbox" checked> Centres ×6 (magnets, screw bore)</label>
  <label><input id="showEdges" type="checkbox" checked> Edges ×12</label>
  <label><input id="showCorners" type="checkbox" checked> Corners ×8</label>
  <label>Turn the U face <input id="turnU" type="range" min="0" max="90" value="0"></label>
  <label><input id="showMarkers" type="checkbox" checked> Markers (seen through the plastic)</label>
  <div style="margin-left:20px">
    <span style="color:#33ff55">&#9632;</span> U: Hall sensors A, B (in the core, never turn)<br>
    <span style="color:#ff4040">&#9679;</span> N / <span style="color:#4080ff">&#9679;</span> S magnets (in the U centre, turn with U)<br>
    <span style="color:#ffd400">&#9645;</span> D: heat-set insert (stays in core), M3&times;20 screw,<br>
    &nbsp;&nbsp;&nbsp;washer, spring, cap (come out with the centre)
  </div>
  <table>
    <tr><td><b>Print file</b></td><td><b>Qty</b></td></tr>
    <tr><td><a href="stl/print/core_half_a.stl">core_half_a.stl</a></td><td>1</td></tr>
    <tr><td><a href="stl/print/core_half_b.stl">core_half_b.stl</a></td><td>1</td></tr>
    <tr><td><a href="stl/print/centre.stl">centre.stl</a></td><td>6</td></tr>
    <tr><td><a href="stl/print/centre_cap.stl">centre_cap.stl</a></td><td>6</td></tr>
    <tr><td><a href="stl/print/edge.stl">edge.stl</a></td><td>12</td></tr>
    <tr><td><a href="stl/print/corner.stl">corner.stl</a></td><td>8</td></tr>
    <tr><td><a href="stl/print/tile.stl">tile.stl</a> (optional colour tiles)</td><td>54</td></tr>
  </table>
</details>`;

const msg = document.getElementById("msg");
if (location.protocol === "file:") {
  msg.style.display = "block";
  msg.innerHTML = "Browsers block loading the STL files from a file:// page. In this folder run " +
    "<code>python -m http.server 8000</code>, then open <code>http://localhost:8000/viewer.html</code>.";
}

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(devicePixelRatio);
renderer.localClippingEnabled = true;
document.getElementById("view").appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x1d232a);
const camera = new THREE.PerspectiveCamera(40, 1, 1, 2000);
camera.up.set(0, 0, 1);                       // OpenSCAD is Z-up
camera.position.set(170, -210, 150);
const controls = new OrbitControls(camera, renderer.domElement);
controls.target.set(0, 0, 0);
scene.add(new THREE.HemisphereLight(0xffffff, 0x445566, 1.1));
const sun = new THREE.DirectionalLight(0xffffff, 1.4);
sun.position.set(150, -100, 250);
scene.add(sun);

const clip = new THREE.Plane(new THREE.Vector3(0, 1, 0), 51);    // keeps y >= -constant (camera looks from -y)
function material(color, opacity = 1) {
  return new THREE.MeshStandardMaterial({ color, metalness: 0.05, roughness: 0.6, side: THREE.DoubleSide,
    clippingPlanes: [clip], transparent: opacity < 1, opacity });
}

// all 24 rotations of a cube as 3x3 signed permutation matrices
function cubeRotations() {
  const perms = [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]];
  const out = [];
  for (const p of perms) for (let s = 0; s < 8; s++) {
    const m = [[0,0,0],[0,0,0],[0,0,0]];
    for (let i = 0; i < 3; i++) m[i][p[i]] = (s >> i) & 1 ? -1 : 1;
    const det = m[0][0]*(m[1][1]*m[2][2]-m[1][2]*m[2][1]) - m[0][1]*(m[1][0]*m[2][2]-m[1][2]*m[2][0])
              + m[0][2]*(m[1][0]*m[2][1]-m[1][1]*m[2][0]);
    if (det === 1) out.push(m);
  }
  return out;
}
const ROTS = cubeRotations();
const apply = (m, v) => [0,1,2].map(i => m[i][0]*v[0] + m[i][1]*v[1] + m[i][2]*v[2]);
function rotationTo(src, dst) {
  const m = ROTS.find(r => apply(r, src).every((x, i) => x === dst[i]));
  return new THREE.Matrix4().set(m[0][0],m[0][1],m[0][2],0, m[1][0],m[1][1],m[1][2],0, m[2][0],m[2][1],m[2][2],0, 0,0,0,1);
}

const groups = { core: new THREE.Group(), centres: new THREE.Group(), edges: new THREE.Group(), corners: new THREE.Group() };
Object.values(groups).forEach(g => scene.add(g));
const pieces = [];                            // {mesh, dir: Vector3, inU}

const loader = new STLLoader();
const load = url => new Promise((ok, bad) => loader.load(url, ok, undefined, bad));

function place(geom, color, group, src, dst, opacity = 1) {
  const mesh = new THREE.Mesh(geom, material(color, opacity));
  mesh.matrixAutoUpdate = false;
  const base = rotationTo(src, dst);
  const p = { mesh, base, dst, dir: new THREE.Vector3(...dst).normalize(), inU: dst[2] === 1 };
  pieces.push(p);
  group.add(mesh);
  return p;
}

// ---------- markers (numbers match smart_cube.scad / check_geometry.py) ----------
const R0 = 29, G = 0.35, LIFT = 1, MAG_R = 5.8, SENSOR_R = 5.8, R_OUT = R0 - G / 2;
const Z_MAG = Math.sqrt((R0 + G / 2 + LIFT) ** 2 - MAG_R ** 2) + 1.2;        // middle of the 2 mm magnet in its pocket
const Z_SENSOR = Math.sqrt(R_OUT ** 2 - SENSOR_R ** 2) - 1.65 - 0.76;        // sensor body under the 1.65 mm core wall
const markers = new THREE.Group();
scene.add(markers);

const glowTex = (() => {
  const c = document.createElement("canvas"); c.width = c.height = 64;
  const x = c.getContext("2d"), gr = x.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, "rgba(255,255,255,1)"); gr.addColorStop(0.35, "rgba(255,255,255,0.5)"); gr.addColorStop(1, "rgba(255,255,255,0)");
  x.fillStyle = gr; x.fillRect(0, 0, 64, 64);
  return new THREE.CanvasTexture(c);
})();

// solid marker + glow halo, drawn on top of everything so it shows through the pieces
function spot(geom, color, angleDeg, r, z) {
  const a = THREE.MathUtils.degToRad(angleDeg), g = new THREE.Group();
  const body = new THREE.Mesh(geom, new THREE.MeshBasicMaterial({ color, depthTest: false, transparent: true }));
  const halo = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color, blending: THREE.AdditiveBlending,
    depthTest: false, depthWrite: false }));
  halo.scale.set(10, 10, 1);
  body.renderOrder = 10; halo.renderOrder = 11;
  g.add(body, halo);
  g.position.set(r * Math.cos(a), r * Math.sin(a), z);
  g.rotation.z = a;
  return g;
}

function lines(points) {
  const geo = new THREE.BufferGeometry();
  geo.setAttribute("position", new THREE.Float32BufferAttribute(points, 3));
  const l = new THREE.LineSegments(geo, new THREE.LineBasicMaterial({ color: 0xffd400, depthTest: false, transparent: true }));
  l.renderOrder = 12;
  return l;
}
function cylinderOutline(r, z0, z1, sides = 8) {
  const p = [], N = 48;
  for (const z of [z0, z1]) for (let i = 0; i < N; i++) {
    const a0 = i / N * 2 * Math.PI, a1 = (i + 1) / N * 2 * Math.PI;
    p.push(r * Math.cos(a0), r * Math.sin(a0), z, r * Math.cos(a1), r * Math.sin(a1), z);
  }
  for (let i = 0; i < sides; i++) {
    const a = i / sides * 2 * Math.PI;
    p.push(r * Math.cos(a), r * Math.sin(a), z0, r * Math.cos(a), r * Math.sin(a), z1);
  }
  return p;
}
function helix(r, z0, z1, turns) {
  const p = [], N = turns * 32;
  for (let i = 0; i < N; i++) {
    const t0 = i / N, t1 = (i + 1) / N, a0 = t0 * turns * 2 * Math.PI, a1 = t1 * turns * 2 * Math.PI;
    p.push(r * Math.cos(a0), r * Math.sin(a0), z0 + (z1 - z0) * t0, r * Math.cos(a1), r * Math.sin(a1), z0 + (z1 - z0) * t1);
  }
  return p;
}

function followGroup() { const g = new THREE.Group(); g.matrixAutoUpdate = false; markers.add(g); return g; }
const uSensors = new THREE.Group(), uMagnets = followGroup(), dInsert = followGroup(), dHardware = followGroup();
markers.add(uSensors);
const sensorGeom = new THREE.BoxGeometry(3.0, 4.06, 1.52);                    // TO-92S body, lying flat
for (const s of [-22.5, 112.5]) uSensors.add(spot(sensorGeom, 0x33ff55, s, SENSOR_R, Z_SENSOR));
const magnetGeom = new THREE.CylinderGeometry(2, 2, 2, 24).rotateX(Math.PI / 2);
[0, 90, 180, 270].forEach((ang, k) => uMagnets.add(spot(magnetGeom, k % 2 ? 0x4080ff : 0xff4040, ang, MAG_R, Z_MAG)));

// D hardware, drawn on +Z then carried to -Z by the D centre's transform; spring shown mid-adjustment (8.75 mm)
const BORE_FLOOR = 33, WASHER_T = 0.5, SPRING_L = 8.75, SCREW_LEN = 20, HEAD_H = 3;
const headUnder = BORE_FLOOR + SPRING_L + WASHER_T, tip = headUnder - SCREW_LEN;
dInsert.add(lines(cylinderOutline(2.3, R_OUT - 5.7, R_OUT, 12)));               // M3 heat-set insert, 4.6 x 5.7 mm
dHardware.add(lines([
  ...cylinderOutline(1.5, tip, headUnder, 4),                                  // M3 shaft
  ...cylinderOutline(2.75, headUnder, headUnder + HEAD_H, 6),                  // socket head
  ...cylinderOutline(3.5, headUnder - WASHER_T, headUnder, 8),                 // washer
  ...helix(3.25, BORE_FLOOR, headUnder - WASHER_T, 6),                          // spring on the bore floor
  ...cylinderOutline(7, 50 - 2.5, 50, 8),                                      // centre cap
]));

Promise.all(["core_full", "centre_raw", "edge_raw", "corner_raw"].map(n => load(`stl/view/${n}.stl`)))
  .then(([core, centre, edge, corner]) => {
    for (const g of [core, centre, edge, corner]) g.computeVertexNormals();
    groups.core.add(new THREE.Mesh(core, material(0x5c6670)));
    const cells = [];
    for (const x of [-1,0,1]) for (const y of [-1,0,1]) for (const z of [-1,0,1]) cells.push([x,y,z]);
    for (const t of cells) {
      const n = Math.abs(t[0]) + Math.abs(t[1]) + Math.abs(t[2]);
      if (n === 1) place(centre, 0xf2f2f2, groups.centres, [0,0,1], t);
      if (n === 2) place(edge, 0xb8c4cf, groups.edges, [1,1,0], t);
      if (n === 3) place(corner, 0x8ea3b5, groups.corners, [1,1,1], t);
    }
    update();
  })
  .catch(e => { msg.style.display = "block"; msg.textContent = "Could not load the STL files: " + e; });

const $ = id => document.getElementById(id);
function update() {
  const ex = +$("explode").value, turn = THREE.MathUtils.degToRad(+$("turnU").value);
  clip.constant = 51 - +$("cut").value;
  for (const p of pieces) {
    const m = new THREE.Matrix4().makeTranslation(p.dir.x * ex, p.dir.y * ex, p.dir.z * ex).multiply(p.base);
    if (p.inU) m.premultiply(new THREE.Matrix4().makeRotationZ(turn));
    p.mesh.matrix.copy(m);
  }
  groups.core.visible = $("showCore").checked;
  groups.centres.visible = $("showCentres").checked;
  groups.edges.visible = $("showEdges").checked;
  groups.corners.visible = $("showCorners").checked;
  markers.visible = $("showMarkers").checked;
  const uCentre = pieces.find(p => p.dst.join() === "0,0,1"), dCentre = pieces.find(p => p.dst.join() === "0,0,-1");
  if (uCentre) {
    uMagnets.matrix.copy(uCentre.mesh.matrix);
    dHardware.matrix.copy(dCentre.mesh.matrix);
    dInsert.matrix.copy(dCentre.base);
  }
}
for (const id of ["explode", "cut", "turnU", "showCore", "showCentres", "showEdges", "showCorners", "showMarkers"])
  $(id).addEventListener("input", update);

function resize() {
  renderer.setSize(innerWidth, innerHeight);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
}
addEventListener("resize", resize);
resize();
renderer.setAnimationLoop(() => { controls.update(); renderer.render(scene, camera); });
