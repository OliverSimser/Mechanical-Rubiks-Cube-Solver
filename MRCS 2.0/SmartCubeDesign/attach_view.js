// "Motor attachment" tab of viewer.html: how servo_drive goes on the servo shaft, step by step.
// Drawn shaft-up like the bench photo. Sizes come from stl/machine/machine.json; the part itself is the exported STL.
import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { STLLoader } from "three/addons/loaders/STLLoader.js";
import { CSS2DRenderer, CSS2DObject } from "three/addons/renderers/CSS2DRenderer.js";

document.title = "Motor attachment – 3D viewer";
const $ = id => document.getElementById(id);
const P = "stl/machine/";

const STEPS = [
  ["Motor", "Power off and unplugged. Wipe the oil off the shaft. Leave the square key in its slot."],
  ["Slide on", "Line the part's square slot up with the key and push it down by hand until it stops on the shaft tip. Don't hammer it."],
  ["M5 screw", "Drop an M5 × 20 socket screw down the hole in the cube end and tighten it into the shaft with a 4 mm hex key. No washer: it doesn't fit. Snug only, PLA cracks."],
  ["Clamp", "Push an M3 nut into the six-sided pocket, put an M3 × 12 screw in from the other side, and tighten until the slit just starts to close (2.5 mm hex key)."],
  ["Cube", "The square end goes into the hollow centre of the normal 55.5 mm cube (centre cap off)."],
];

$("panel").innerHTML = `<details open>
  <summary><b>Motor attachment (servo_drive)</b> – click to hide</summary>
  <div id="steps" style="display:flex;flex-wrap:wrap;gap:4px">${STEPS.map((s, i) => `<button data-step="${i}">${i + 1}. ${s[0]}</button>`).join("")}</div>
  <p id="stepText" style="min-height:78px;margin:8px 0"></p>
  <label><input id="cut" type="checkbox" checked> Cut the part open to see inside</label>
  <label><input id="old" type="checkbox"> <span style="color:#ff5d8f">&#9632;</span> Your old attachment laid over it (cube ends lined up)</label>
  <label><input id="dims" type="checkbox" checked> Labels</label>
  <h4 style="margin:10px 0 2px">Which file to print</h4>
  Print <a href="${P}print/fit_test.stl">fit_test.stl</a> first: three small rings marked with dots. Use the tightest one that slides on over the key by hand.
  Your shaft: 13.95 mm, 15.9 over the key, key 4.98 wide.
  <table id="fits"></table>
  <h4 style="margin:10px 0 2px">How deep it goes</h4>
  <div id="depth"></div>
  <h4 style="margin:10px 0 2px">PLA print settings (0.4 mm nozzle)</h4>
  <table>
    <tr><td>Way up</td><td>As exported: motor end down</td></tr>
    <tr><td>Layer height</td><td>0.2 mm, first layer 0.2</td></tr>
    <tr><td>Walls</td><td>6</td></tr>
    <tr><td>Infill</td><td>100%</td></tr>
    <tr><td>Nozzle / bed</td><td>220 °C / 60 °C</td></tr>
    <tr><td>Speed</td><td>40 mm/s outer wall, 60 the rest</td></tr>
    <tr><td>Fan</td><td>Off for layer 1, then 60%; bridges 100%</td></tr>
    <tr><td>Supports</td><td>None</td></tr>
    <tr><td>Brim</td><td>5 mm for servo_drive, none for the rings</td></tr>
    <tr><td>Scaling</td><td>100%, never resize to fix the fit</td></tr>
  </table>
  <p>After printing, push out the thin 0.4 mm skin in the screw hole with a screwdriver. It is there so the ceiling above the shaft prints cleanly.</p>
  <p><b>PLA is for slow tests.</b> It softens near 55 °C and servos get warm. Start at torque 30%, accel 100. Stop if it feels loose or shows white marks.</p>
</details>`;

// ---------- renderer ----------
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(devicePixelRatio);
$("view").appendChild(renderer.domElement);
const labels = new CSS2DRenderer();
labels.domElement.style.cssText = "position:absolute;top:0;left:0;pointer-events:none";
$("view").appendChild(labels.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x1d232a);
const camera = new THREE.PerspectiveCamera(35, 1, 1, 2000);
camera.up.set(0, 0, 1);
const controls = new OrbitControls(camera, renderer.domElement);
scene.add(new THREE.HemisphereLight(0xffffff, 0x556677, 1.5));
const sun = new THREE.DirectionalLight(0xffffff, 1.8);
sun.position.set(150, -120, 250);
scene.add(sun);

const mat = (color, metalness = 0.1, roughness = 0.6, opacity = 1) => new THREE.MeshStandardMaterial({
  color, metalness, roughness, transparent: opacity < 1, opacity, side: THREE.DoubleSide });
const M = { flange: mat(0xd5d8da, 0.35, 0.4), dark: mat(0x3a4048), seal: mat(0x15171a), steel: mat(0xb4bac0, 0.45, 0.35),
  key: mat(0x7b828a, 0.4, 0.45), part: mat(0x37a8e0, 0, 0.6), screw: mat(0xffc43d, 0.35, 0.4), cube: mat(0xffffff, 0, 0.5, 0.22), old: mat(0xff5d8f, 0, 0.5, 0.55) };

function add(parent, geo, material, z = 0) {
  const m = new THREE.Mesh(geo, material);
  m.position.z = z;
  parent.add(m);
  return m;
}
const cyl = (r, h, n = 48) => new THREE.CylinderGeometry(r, r, h, n).rotateX(Math.PI / 2).translate(0, 0, h / 2);   // stands on z = 0
// disc or square with round holes [x, y, r], standing on z = 0
function plate(shape, holes, h) {
  for (const [x, y, r] of holes) shape.holes.push(new THREE.Path().absarc(x, y, r, 0, 2 * Math.PI, true));
  return new THREE.ExtrudeGeometry(shape, { depth: h, bevelEnabled: false, curveSegments: 40 });
}
const disc = r => new THREE.Shape().absarc(0, 0, r, 0, 2 * Math.PI);

function label(text, pos, parent) {
  const d = document.createElement("div");
  d.className = "lbl";
  d.textContent = text;
  const o = new CSS2DObject(d);
  o.position.set(...pos);
  o.center.set(0, 0.5);
  parent.add(o);
  return o;
}

const loadStl = name => new Promise((ok, bad) => new STLLoader().load(`${P}view/${name}.stl`, ok, undefined, bad));
Promise.all([fetch(`${P}machine.json`).then(r => r.json()), loadStl("v_drive"), loadStl("v_drive_cut"), loadStl("v_attachment")])
  .then(([J, ...g]) => build(J, ...g))
  .catch(e => { $("msg").style.display = "block"; $("msg").textContent = "Could not load the attachment files: " + e; });

// World: z = 0 is the motor's silver mounting face, the shaft points up. The part's own frame has the cube centre at 0 and
// the motor at +z, so it is turned over: world z = servo_face - part z, world y = -part y.
function build(J, full, cut, oldPart) {
  const up = z => J.servo_face - z;
  const motor = new THREE.Group();
  scene.add(motor);
  const sq = J.servo_sq / 2, c = 5;
  const square = new THREE.Shape([[-sq + c, -sq], [sq - c, -sq], [sq, -sq + c], [sq, sq - c], [sq - c, sq], [-sq + c, sq], [-sq, sq - c], [-sq, -sq + c]]
    .map(p => new THREE.Vector2(...p)));
  const b = 35 * Math.SQRT1_2;
  add(motor, plate(square, [[b, b, 2.75], [-b, b, 2.75], [b, -b, 2.75], [-b, -b, 2.75]], 6.5), M.flange, -6.5);
  add(motor, new THREE.BoxGeometry(52, 52, 40), M.dark, -26.5);
  add(motor, plate(disc(J.spigot_d / 2), [[0, 0, 13]], J.spigot_h), M.dark);
  add(motor, plate(disc(13), [[0, 0, J.shaft_d / 2]], J.spigot_h - 0.6), M.seal);
  add(motor, plate(disc(J.shaft_d / 2), [[0, 0, 2.5]], J.shaft_l - 0.6), M.steel);
  add(motor, plate(disc(J.shaft_d / 2 - 0.6), [[0, 0, 2.5]], 0.6), M.steel, J.shaft_l - 0.6);
  add(motor, cyl(2.5, J.shaft_l - J.shaft_tap), M.seal);                     // bottom of the thread
  const keyLen = 22, keyH = 5;                                               // key drawn 22 mm long, as in the CAD model
  const key = add(motor, new THREE.BoxGeometry(J.key_w, keyH, keyLen), M.key, J.shaft_l - 1 - keyLen / 2);
  key.position.y = -(J.key_top - J.shaft_d / 2 - keyH / 2);

  const part = new THREE.Group();
  scene.add(part);
  const meshes = [full, cut].map(g => {
    const m = add(part, g, M.part, J.servo_face);
    m.rotation.x = Math.PI;
    return m;
  });

  const old = add(part, oldPart, M.old, J.servo_face);
  old.rotation.x = Math.PI;
  old.scale.set(1.004, 1.004, 1);   // a hair bigger so the matching faces show

  // M5 x 20 socket screw: head 8.5 x 5, underside at wall_end
  const socket = (r, h, hex, len, shank) => {
    const g = new THREE.Group();
    const s = disc(r);
    s.holes.push(new THREE.Path([0, 1, 2, 3, 4, 5].map(i => new THREE.Vector2(hex * Math.cos(i * Math.PI / 3), hex * Math.sin(i * Math.PI / 3)))));
    add(g, new THREE.ExtrudeGeometry(s, { depth: h, bevelEnabled: false, curveSegments: 32 }), M.screw);
    add(g, cyl(r, h * 0.45), M.screw);
    add(g, cyl(shank, len), M.screw, -len);
    return g;
  };
  const m5 = socket(4.25, 5, 2.3, 20, 2.45);
  scene.add(m5);
  // M3 x 12 clamp screw through the slit: head seat at x = +4, nut seat at x = -4, 7 mm from the motor end
  const cz = up(J.drive_end - 7), cy = 11;
  const m3 = socket(2.75, 3, 1.44, 12, 1.47);
  m3.rotation.y = Math.PI / 2;
  scene.add(m3);
  const nut = new THREE.Group();
  const hexagon = new THREE.Shape([0, 1, 2, 3, 4, 5].map(i => new THREE.Vector2(3.17 * Math.cos((i + 0.5) * Math.PI / 3), 3.17 * Math.sin((i + 0.5) * Math.PI / 3))));
  add(nut, plate(hexagon, [[0, 0, 1.5]], 2.4), M.screw);
  nut.rotation.y = Math.PI / 2;
  scene.add(nut);

  const cube = new THREE.Group();
  scene.add(cube);
  const s = J.cube / 3;
  for (const x of [-1, 0, 1]) for (const y of [-1, 0, 1]) {
    if (!x && !y) continue;
    const m = add(cube, new THREE.BoxGeometry(s - 0.6, s - 0.6, s - 0.6), M.cube, up(J.half) + s / 2);
    m.position.x = x * s;
    m.position.y = y * s;
  }

  const L = new THREE.Group();
  scene.add(L);
  const tags = [
    [label(`Shaft Ø${J.shaft_d}, ${J.shaft_l} mm from the silver face`, [9, 0, 12], L), s => s === 0],
    [label(`Square key ${J.key_w} mm wide, ${J.key_top} mm over shaft + key`, [3, -10, 22], L), s => s === 0],
    [label("M5 thread in the shaft end", [2, 0, J.shaft_l + 1], L), s => s === 0],
    [label("Slot for the key, open the whole way", [2, -16, 15], part), s => s === 1],
    [label("Slit: lets the clamp squeeze", [1, 16, 12], part), s => s === 1 || s === 3],
    [label("Shaft tip stops here", [9, 0, up(J.shaft_end)], part), s => s === 1 || s === 2],
    [label("Solid square neck, 16.18 mm", [8, 6, up(37)], part), s => s === 1 || s === 4],
    [label("Cube end: same as your old part", [8, 6, up(23)], part), s => s === 1],
    [label("M5 × 20", [5, 0, 2], m5), s => s === 2],
    [label("M3 × 12", [0, 0, 5], m3), s => s === 3],
    [label("M3 nut", [0, 0, -4], nut), s => s === 3],
    [label("Normal 55.5 mm cube (one layer shown)", [J.half, 0, up(J.half) + 9], cube), s => s === 4],
    [label(`${J.drive_bite} mm of shaft inside the part`, [16, -4, up(J.drive_end) + 5], part), s => s === 2 || s === 4],
  ];

  $("fits").innerHTML = "<tr><td><b>Dots</b></td><td><b>Fit</b></td><td><b>File</b></td></tr>" + [
    [1, "tight", "servo_drive_fit1"], [2, "normal: start here", "servo_drive"], [3, "loose", "servo_drive_fit3"],
  ].map(([n, t, f]) => `<tr><td>${"●".repeat(n)}</td><td>${t}<br>hole Ø${J.drive_fits[n - 1][0]}, slot ${J.drive_fits[n - 1][1]}</td><td><a href="${P}print/${f}.stl">${f}</a></td></tr>`).join("");
  $("depth").innerHTML = `The part covers <b>${J.drive_bite} mm</b> of the shaft and stops ${J.servo_face - J.spigot_h - J.drive_end} mm above the dark motor face, ` +
    `so it uses all the length there is. This assumes the drawing's ${J.shaft_l} mm shaft: measure from the shaft tip down to the dark face, it should be about ${J.shaft_l - J.spigot_h} mm.`;

  // ---------- steps: how far each thing is from its final place ----------
  const POSE = [ // part, m5, clamp, cube
    [70, 95, 60, 60], [0, 60, 40, 60], [0, 0, 40, 60], [0, 0, 0, 60], [0, 0, 0, 0]];
  const now = [...POSE[0]];
  let step = 0;
  const refresh = () => {
    $("stepText").innerHTML = `<b>${step + 1}. ${STEPS[step][0]}.</b> ${STEPS[step][1]}`;
    document.querySelectorAll("[data-step]").forEach(b => { b.style.fontWeight = +b.dataset.step === step ? "700" : "400"; b.style.background = +b.dataset.step === step ? "#ff8c1a" : ""; });
    meshes[0].visible = !$("cut").checked;
    meshes[1].visible = $("cut").checked;
    old.visible = $("old").checked;
    part.visible = step >= 1;
    m5.visible = step >= 2;
    m3.visible = nut.visible = step >= 3;
    cube.visible = step >= 4;
    for (const [o, on] of tags) o.visible = $("dims").checked && on(step);
  };
  const go = i => { step = i; if (i) POSE[i - 1].forEach((v, k) => { now[k] = v; }); else POSE[0].forEach((v, k) => { now[k] = v; }); refresh(); };
  document.querySelectorAll("[data-step]").forEach(b => b.addEventListener("click", () => go(+b.dataset.step)));
  $("cut").addEventListener("change", refresh);
  $("dims").addEventListener("change", refresh);
  $("old").addEventListener("change", refresh);
  camera.position.set(165, -100, 125);
  controls.target.set(0, 0, 32);
  go(1);

  const clock = new THREE.Clock();
  renderer.setAnimationLoop(() => {
    const k = 1 - Math.exp(-3 * Math.min(clock.getDelta(), 0.1));
    POSE[step].forEach((v, i) => { now[i] += (v - now[i]) * k; });
    part.position.z = now[0];
    m5.position.z = up(J.wall_end) + now[1];
    m3.position.set(4 + now[2], cy, cz);
    nut.position.set(-6.4 - now[2], cy, cz);
    cube.position.z = now[3];
    controls.update();
    renderer.render(scene, camera);
    labels.render(scene, camera);
  });
}

function resize() {
  renderer.setSize(innerWidth, innerHeight);
  labels.setSize(innerWidth, innerHeight);
  camera.aspect = innerWidth / innerHeight;
  camera.setViewOffset(innerWidth, innerHeight, innerWidth > 800 ? -150 : 0, 0, innerWidth, innerHeight);   // keep clear of the panel
  camera.updateProjectionMatrix();
}
addEventListener("resize", resize);
resize();
