// MRCS 2.0 machine tab of viewer.html: motors, 3D-printed mounts, platforms, electronics and wiring.
// Positions of the mechanical parts come from stl/machine/machine.json (written by tools/export_machine_stl.ps1).
import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { STLLoader } from "three/addons/loaders/STLLoader.js";
import { CSS2DRenderer, CSS2DObject } from "three/addons/renderers/CSS2DRenderer.js";

document.title = "MRCS 2.0 machine – 3D viewer";
const $ = id => document.getElementById(id);
const msg = $("msg");
const P = "stl/machine/";

$("panel").innerHTML = `<details open>
  <summary><b>MRCS 2.0 machine</b> – click to hide</summary>
  <div style="margin-bottom:6px">View: <button data-cam="machine">Machine</button> <button data-cam="elec">Electronics</button>
    <button data-cam="all">All</button></div>
  <label>Explode <input id="explode" type="range" min="0" max="80" value="0"></label>
  <label>Lift the top bridge off (to load the cube) <input id="lift" type="range" min="0" max="60" value="0"></label>
  <label><input id="gCube" type="checkbox" checked> Cube (55.5 mm)</label>
  <label><input id="gSweep" type="checkbox"> Cube turning radius (39.2 mm)</label>
  <label><input id="gDrive" type="checkbox" checked> Drive parts: servo_drive ×5, D attachment</label>
  <label><input id="gMotors" type="checkbox" checked> Motors: 5 A6 servos + NEMA 17 on D</label>
  <label><input id="gPrinted" type="checkbox" checked> <span style="color:#ff8c1a">&#9632;</span> 3D-printed mounts</label>
  <label><input id="gSides" type="checkbox" checked> Side motors + brackets (untick to see the bottom servo)</label>
  <label><input id="gPlatform" type="checkbox" checked> Platform (660 × 390)</label>
  <label><input id="gElec" type="checkbox" checked> Electronics</label>
  <label><input id="gWires" type="checkbox" checked> Wiring</label>
  <label><input id="gLabels" type="checkbox" checked> Labels</label>
  <div style="margin:4px 0 0 4px; font-size:12px">
    <span style="color:#e03131">&#9644;</span> 240 V (L1 / L2) &nbsp; <span style="color:#2fb344">&#9644;</span> ground (PE) &nbsp;
    <span style="color:#ff6b6b">&#9644;</span> 12 V &nbsp; <span style="color:#ddd">&#9644;</span> 5 V USB<br>
    <span style="color:#111;background:#ccc">&#9644;</span> servo power &nbsp; <span style="color:#9aa">&#9644;</span> encoder &nbsp;
    <span style="color:#b07cff">&#9644;</span> RS485 &nbsp; <span style="color:#ffd60a">&#9644;</span> step/dir<br>
    <span style="color:#f77f00">&#9644;</span> NEMA coils &nbsp; <span style="color:#52b788">&#9644;</span> LCD / joystick
  </div>
  <table>
    <tr><td><b>Print file</b></td><td><b>Qty</b></td></tr>
    <tr><td><a href="${P}print/servo_drive.stl">servo_drive.stl</a> (on the servo shaft + key)</td><td>5</td></tr>
    <tr><td><a href="${P}print/cube_attachment.stl">cube_attachment.stl</a> (your part, on the NEMA)</td><td>1</td></tr>
    <tr><td><a href="${P}print/servo_bracket.stl">servo_bracket.stl</a> (front + back: F B)</td><td>2</td></tr>
    <tr><td><a href="${P}print/servo_bracket_top.stl">servo_bracket_top.stl</a> (left + right: they carry the bridge)</td><td>2</td></tr>
    <tr><td><a href="${P}print/bracket_stop.stl">bracket_stop.stl</a></td><td>4</td></tr>
    <tr><td><a href="${P}print/lock_wedge.stl">lock_wedge.stl</a></td><td>4</td></tr>
    <tr><td><a href="${P}print/motor_cradle.stl">motor_cradle.stl</a> (holds the bottom servo)</td><td>1</td></tr>
    <tr><td><a href="${P}print/base_ring.stl">base_ring.stl</a> (end stops on the wood)</td><td>1</td></tr>
    <tr><td><a href="${P}print/top_bridge.stl">top_bridge.stl</a> (H shape, holds the NEMA)</td><td>1</td></tr>
    <tr><td><a href="${P}print/control_console.stl">control_console.stl</a> (LCD + joystick)</td><td>1</td></tr>
    <tr><td><a href="${P}print/drive_spacer.stl">drive_spacer.stl</a></td><td>6</td></tr>
  </table>
  <details><summary><b>Notes</b>: power, printing, hardware</summary><div id="notes"></div></details>
  <details><summary>Measurements used</summary><table id="dims"></table></details>
</details>`;

$("notes").innerHTML = `
<h4>Power: the LVYUAN 800 W is enough</h4>
<ul>
<li><b>Load:</b> about 50 W idle. A solve averages about 310 W, which is about 570 VA because the drives' rectifiers draw current
  in short peaks (power factor about 0.55). The worst single AC cycle is about 870 VA, and that lasts 1/60 s.</li>
<li><b>Why the peaks don't matter:</b> each drive's 330 µF / 400 V capacitor holds about 19 J at 340 V. A quarter turn takes about 2–4 J,
  refilled from the next mains peak 8 ms later. The transformer only sees the average, and a transformer can carry 2–3× its rating
  for seconds anyway. Averaged over a minute it runs under 10%. 1500 VA isn't needed.</li>
<li><b>It's an autotransformer (not isolated):</b> neither 240 V wire is a "neutral". Treat both as live.</li>
<li><b>Cord:</b> use a 3-prong desktop PC cord (SJT, 300 V insulation), not the 2-wire laptop cord. The drives need ground (PE).
  Check with a multimeter that the converter's 240 V outlet ground hole connects to its plug's ground pin.</li>
<li><b>Splitting:</b> inside a 4 × 4 in PVC electrical box with a cable clamp on every cable: cord wire 1 + 5 × 14 AWG to every L1,
  cord wire 2 + 5 × 14 AWG to every L2, green + 5 green to every PE. Six wires is over the nut's rating of 5, so pigtail
  (nut 1: cord + jumper + 3, nut 2: jumper + 2) or use Wago 221-415 lever nuts.</li>
<li><b>Fuses / NTC dropped:</b> fine. The converter's breaker protects the cord and the 14 AWG wires, and each drive soft-starts its own
  capacitor. Keep the ground and the closed box.</li>
<li>The thin red/green spool wire is for signals only, never 240 V.</li>
<li><b>TB6600:</b> needs 9–42 V DC. 5 V won't run it; the Uno only sent it step/dir signals. Use a 12 V 2 A adapter.
  <b>ESP32:</b> a 5 V USB charger. Both plug into the converter (its 120 V US outlet and second 240 V outlet work at the same time), so the
  whole machine has one wall plug.</li>
<li><b>RS485:</b> your 120 Ω resistor goes across A and B at the last drive on the chain.</li>
</ul>
<h4>LCD + joystick</h4>
<ul>
<li>Your LCD has no I²C backpack in the photo. Either add a PCF8574 backpack (2 wires, level-shift SDA/SCL to 3.3 V) or wire it 4-bit:
  RS, E, D4–D7 (6 GPIO), RW to GND, 10 kΩ pot on contrast.</li>
<li>Power the joystick from <b>3.3 V</b> so X/Y stay in the ESP32's ADC range. VRx → GPIO 4, VRy → GPIO 5, SW → GPIO 6 (hold = solve).</li>
</ul>
<h4>servo_drive: printed straight onto the shaft + key</h4>
<ul>
<li><b>Good idea here:</b> the shaft is 14 mm with a 5 mm key. At the 4.45 N·m peak the key (14 mm long) presses the plastic at about 20 MPa (9 MPa at a
  2 N·m limit) and the neck twists at about 6 MPa. PAHT-CF takes 60+ MPa. The NEMA part failed because it was a thin boss on a 5 mm shaft.
  Here the wall is 8 mm thick, and the neck is a solid 16.18 mm square (the most that clears the turning layers) except for the screw hole.</li>
<li><b>Set the drive's torque limit to about 2 N·m.</b> It protects the cube too.</li>
<li><b>Key:</b> comes fitted to the motor (5 × 5 mm). If you lose one: 5 × 5 × 20 mm parallel key (DIN 6885 A).</li>
<li><b>Fit:</b> slide it on over the key, put an M5 × 20 socket screw (no washer, it does not fit the 9 mm hole) down the cube end into the shaft's M5 thread, tighten the
  M3 × 12 clamp screw. The bore is set from your ring test: see the <a href="#attach">Motor attachment</a> tab.</li>
<li><b>Fallback if it wears:</b> a rigid clamp coupling 14 → 8 mm (about Ø25 × 30) + 8 mm shaft. The old "assumed coupling" (Ø26 × 30)
  was that bought part, not the motor shaft. The motor shaft (Ø14 × 30, 5 mm key, M5 × 10 thread) is from the datasheet.</li>
</ul>
<h4>Bottom servo, NEMA on top</h4>
<ul>
<li><b>The cube sits upside down:</b> white (U) on the bottom servo, yellow (D) on the NEMA. The solver never turns D, so the slow NEMA is
  still only used for mirroring and the firmware doesn't change. Orange and red stay at the back and front; green (L) is now on the right.</li>
<li><b>Weight:</b> the cube pushes straight down the shaft with about 1.2 N. That adds roughly 0.2% of the motor's rated torque as friction.</li>
<li><b>Mounting:</b> the cradle plate fits round the motor's Ø50 circle and bolts to its flange. Bolt the motor in first. Lay the base
  ring on the wood, lower the cradle's feet into its cutouts, then screw both down. The cables leave through the gap at the back left.</li>
<li><b>NEMA bridge:</b> an H lying across the left and right brackets, so the cube stays open to the front and back. Its two side bars drop over
  the tops of the bracket plates; 4 × M5 × 25 clamp them, heads on the motor side, nuts in the pockets on the cube side.</li>
</ul>
<h4>Loading the cube</h4>
<ol><li>Take out the 4 bridge screws and lift the bridge off, with the NEMA and its attachment on it.</li><li>Take out the 4 foot screws of each side bracket, pull the lock wedges, slide the brackets back 13 mm.</li>
<li>Set the cube on the bottom servo, white side down, red to the front.</li><li>Push the brackets in to the base stops, push the wedges down, put the foot screws back.</li>
<li>Lower the bridge so the attachment goes into the yellow centre, then tighten its 4 screws.</li></ol>
<h4>Printing</h4>
<table>
<tr><td><b>Part</b></td><td><b>Material</b></td><td><b>Settings / orientation (as exported)</b></td></tr>
<tr><td>servo_drive ×5</td><td>PAHT-CF (best), PETG-CF</td><td>100% infill, 6 walls, 0.12–0.16 mm; motor end down; dry 8 h at 80 °C; hardened nozzle</td></tr>
<tr><td>cube_attachment ×1</td><td>PETG or PAHT-CF</td><td>100% infill; cube end down</td></tr>
<tr><td>servo_bracket ×2, servo_bracket_top ×2</td><td>PETG-CF or PETG</td><td>1.0 mm nozzle: 2 walls, 10% gyroid, 0.5 mm layers; plate face down; brim; no supports. PLA is fine for test fits</td></tr>
<tr><td>bracket_stop ×4, lock_wedge ×4</td><td>PETG</td><td>4 walls, 50%; on their side</td></tr>
<tr><td>motor_cradle ×1</td><td>PETG or PETG-CF</td><td>5 walls, 40%; plate down, legs up, no supports. Not PLA (it holds a warm servo)</td></tr>
<tr><td>base_ring ×1</td><td>PETG</td><td>4 walls, 40%; flat</td></tr>
<tr><td>top_bridge ×1</td><td>PETG or PLA</td><td>4 walls, 40%; top face down, no supports</td></tr>
<tr><td>control_console ×1</td><td>PLA or PETG</td><td>3 walls, 20%; panel face down, no supports</td></tr>
<tr><td>drive_spacer ×6</td><td>PLA or PETG</td><td>3 walls, 20%; on its side</td></tr>
</table>
<h4>Hardware</h4>
<ul>
<li>Servo flanges: 20 × M5 × 25 + nuts. servo_drive: 5 × M5 × 20 socket (no washers), 5 × M3 × 12 + nuts.</li>
<li>Side brackets: 16 × M5 × 25 into threaded inserts or T-nuts in the wood (they come out to load the cube; wood screws wear the holes out). Stops: 8 × #10 × 1" wood screws.</li>
<li>NEMA bridge: 4 × M5 × 25 + nuts. Stepper: 4 × M3 × 8. Cradle: 6 × #10 × 1" wood screws; base ring: 8 × #10 × ¾" flat-head. Spacers, console: small wood screws / foam tape.</li>
<li>Felt pads (0.5 mm) between each side servo and its block.</li>
<li>4 × 4 in PVC box + cable clamps, wire nuts or Wago 221-415, about 3 m of 14 AWG (black, white, green), 3-prong cord, 12 V 2 A adapter.</li>
</ul>`;

// ---------- renderer ----------
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(devicePixelRatio);
$("view").appendChild(renderer.domElement);
const labelRenderer = new CSS2DRenderer();
labelRenderer.domElement.style.cssText = "position:absolute;top:0;left:0;pointer-events:none";
$("view").appendChild(labelRenderer.domElement);

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x1d232a);
const camera = new THREE.PerspectiveCamera(40, 1, 5, 5000);
camera.up.set(0, 0, 1);
const controls = new OrbitControls(camera, renderer.domElement);
scene.add(new THREE.HemisphereLight(0xffffff, 0x445566, 1.0));
const sun = new THREE.DirectionalLight(0xffffff, 1.5);
sun.position.set(300, -400, 700);
scene.add(sun);

const VIEWS = {
  machine: { pos: [300, -400, 370], target: [0, 0, 135] },
  elec: { pos: [330, -420, 380], target: [300, 0, 60] },
  all: { pos: [140, -720, 620], target: [140, 0, 60] },
};
function setView(name) {
  const v = VIEWS[name];
  camera.position.set(...v.pos);
  controls.target.set(...v.target);
}
document.querySelectorAll("[data-cam]").forEach(b => b.addEventListener("click", () => setView(b.dataset.cam)));
setView("all");

const mat = (color, metal = 0.1, rough = 0.6, opacity = 1) => new THREE.MeshStandardMaterial({
  color, metalness: metal, roughness: rough, transparent: opacity < 1, opacity, side: THREE.DoubleSide });
const M = {
  printed: mat(0xff8c1a, 0.0, 0.55), servo: mat(0x3a3f45, 0.3, 0.5), nema: mat(0x2b2d30, 0.3, 0.5),
  steel: mat(0xc0c4c8, 0.7, 0.3), attach: mat(0x4dabf7, 0.0, 0.5), wood: mat(0xc8a26b, 0.0, 0.85),
  drivePart: mat(0xffc078, 0.0, 0.5),
  drive: mat(0x2f3e46, 0.2, 0.6), box: mat(0x495057, 0.2, 0.6), sweep: mat(0x4dabf7, 0, 0.5, 0.12),
};

const G = {};
for (const k of ["cube", "sweep", "drive", "motors", "printed", "platform", "elec", "wires", "labels"]) {
  G[k] = new THREE.Group();
  scene.add(G[k]);
}

const loader = new STLLoader();
const stl = name => new Promise((ok, bad) => loader.load(`${P}view/${name}.stl`, g => { g.computeVertexNormals(); ok(g); }, undefined, bad));

function label(text, pos, parent = G.labels) {
  const div = document.createElement("div");
  div.className = "lbl";
  div.textContent = text;
  const o = new CSS2DObject(div);
  o.position.set(...pos);
  parent.add(o);
  return o;
}

// box sitting on z0 (bottom), centred on x, y
function box(size, x, y, z0, material, parent = G.elec) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(...size), material);
  m.position.set(x, y, z0 + size[2] / 2);
  parent.add(m);
  return m;
}

function wire(points, color, r = 1.5) {
  const curve = new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p)), false, "centripetal");
  const m = new THREE.Mesh(new THREE.TubeGeometry(curve, Math.max(24, points.length * 16), r, 8, false), mat(color, 0.1, 0.5));
  G.wires.add(m);
  return m;
}

// ---------- build ----------
const NAMES = ["v_servo", "v_nema", "v_drive", "v_attachment", "v_bracket", "v_bracket_top", "v_stop", "v_wedge", "v_cradle", "v_ring", "v_bridge",
  "v_console", "v_spacers"];
Promise.all([fetch(`${P}machine.json`, { cache: "no-store" }).then(r => r.json()), ...NAMES.map(stl)])
  .then(([J, ...geos]) => build(J, Object.fromEntries(NAMES.map((n, i) => [n.slice(2), geos[i]]))))
  .catch(e => { msg.style.display = "block"; msg.textContent = "Could not load the machine files: " + e; });

const sideLabels = [];
const sides = [];    // everything that belongs to the 4 side motors
const movers = [];   // {obj, axis: Vector3 (in the parent's frame), factor, lift}
const X = new THREE.Vector3(1, 0, 0), Z = new THREE.Vector3(0, 0, 1);
const yawTilt = deg => new THREE.Matrix4().makeRotationZ(THREE.MathUtils.degToRad(deg)).multiply(new THREE.Matrix4().makeRotationY(Math.PI / 2));
const FACE = {   // the cube sits upside down: U on the bottom servo, D on the NEMA on top
  D: new THREE.Matrix4(), U: new THREE.Matrix4().makeRotationX(Math.PI),
  L: yawTilt(0), B: yawTilt(90), R: yawTilt(180), F: yawTilt(270),
};

function build(J, S) {
  const Hc = J.Hc;
  const faceMatrix = f => new THREE.Matrix4().makeTranslation(0, 0, Hc).multiply(FACE[f]);
  const axisOf = f => new THREE.Vector3(0, 0, 1).applyMatrix4(FACE[f]);

  // the bottom servo is turned about its shaft so its cables leave between two side brackets
  const motorMatrix = f => f !== "U" ? faceMatrix(f)
    : new THREE.Matrix4().makeRotationZ(THREE.MathUtils.degToRad(J.crad_turn)).multiply(faceMatrix(f));

  // cube: white U, red F, blue R, orange B, green L, yellow D; centre stickers left off (the attachments go there)
  const s = J.cube / 3, col = { U: 0xffffff, D: 0xffd500, F: 0xc41e3a, B: 0xff5800, R: 0x0051ba, L: 0x009e60 };
  const cube = new THREE.Group();
  cube.position.z = Hc;
  G.cube.add(cube);
  for (const x of [-1, 0, 1]) for (const y of [-1, 0, 1]) for (const z of [-1, 0, 1]) {
    if (!x && !y && !z) continue;
    const c = new THREE.Mesh(new THREE.BoxGeometry(s - 0.5, s - 0.5, s - 0.5), mat(0x151515, 0, 0.7));
    c.position.set(x * s, y * s, z * s);
    cube.add(c);
    const centre = Math.abs(x) + Math.abs(y) + Math.abs(z) === 1;
    if (centre) continue;
    const st = [[x === 1, "L", [1, 0, 0]], [x === -1, "R", [-1, 0, 0]], [y === 1, "B", [0, 1, 0]],
                [y === -1, "F", [0, -1, 0]], [z === 1, "D", [0, 0, 1]], [z === -1, "U", [0, 0, -1]]];
    for (const [on, f, n] of st) if (on) {
      const size = n.map(v => (v ? 0.6 : s - 3));
      const k = new THREE.Mesh(new THREE.BoxGeometry(...size), mat(col[f], 0, 0.4));
      k.position.set(x * s + n[0] * (s / 2 - 0.1), y * s + n[1] * (s / 2 - 0.1), z * s + n[2] * (s / 2 - 0.1));
      cube.add(k);
    }
  }
  label("Cube 55.5 mm", [0, -J.half - 5, Hc + J.half + 8]);

  // swept volume of any turning layer: radius = half the face diagonal
  const R = J.half * Math.SQRT2;
  for (const rot of [[Math.PI / 2, 0, 0], [0, 0, 0], [0, 0, Math.PI / 2]]) {
    const m = new THREE.Mesh(new THREE.CylinderGeometry(R, R, J.cube, 48, 1, true), M.sweep);
    m.rotation.set(...rot);
    m.position.z = Hc;
    G.sweep.add(m);
  }

  // drive parts and motors on each face
  for (const f of ["U", "D", "R", "F", "L", "B"]) {
    const parts = f === "D" ? [[S.attachment, M.attach, G.drive, 0.35], [S.nema, M.nema, G.motors, 1.3]]
      : [[S.drive, M.drivePart, G.drive, f === "U" ? 0 : 0.35], [S.servo, M.servo, G.motors, f === "U" ? 0 : 1]];
    for (const [geo, m, grp, factor] of parts) {
      const holder = new THREE.Group();
      holder.matrixAutoUpdate = false;
      holder.matrix.copy(geo === S.servo ? motorMatrix(f) : faceMatrix(f));
      const mesh = new THREE.Mesh(geo, m);
      holder.add(mesh);
      grp.add(holder);
      if (f !== "U" && f !== "D") sides.push(holder);
      movers.push({ obj: mesh, axis: Z, factor, lift: f === "D" });
    }
    if (f === "D") movers.push({ obj: label("NEMA 17 (17HE19-2004S) – D (yellow), mirroring only", [0, 0, Hc + J.nema_face + J.nema_len + 12]), axis: Z, factor: 1.3, lift: true });
    else {
      const ax = axisOf(f);
      const p = ax.clone().multiplyScalar(J.servo_face + J.servo_len / 2).add(new THREE.Vector3(0, f === "U" ? -45 : 0, Hc + (f === "U" ? 0 : 42)));
      movers.push({ obj: label(f === "U" ? "A6 servo – U (white), shaft up" : `A6 servo – ${f}`, p.toArray()), axis: ax, factor: f === "U" ? 0 : 1 });
      if (f !== "U") sideLabels.push(movers[movers.length - 1].obj);
    }
  }
  sideLabels.push(label("servo_drive: printed, on the shaft + key", [0, -J.drive_end, Hc - 24]));

  // printed mounts: per side a bracket (walls + saddle), a stop and a lock wedge
  for (const yaw of [0, 90, 180, 270]) {
    const g = new THREE.Group();
    g.rotation.z = THREE.MathUtils.degToRad(yaw);
    G.printed.add(g);
    sides.push(g);
    for (const [geo, axis, factor] of [[yaw % 180 ? S.bracket : S.bracket_top, X, 1], [S.stop, X, 1.4], [S.wedge, new THREE.Vector3(0.3, 0, 1), 1.2]]) {
      const mesh = new THREE.Mesh(geo, M.printed);
      g.add(mesh);
      movers.push({ obj: mesh, axis, factor });
    }
  }
  for (const n of ["cradle", "ring", "console", "spacers"]) G.printed.add(new THREE.Mesh(S[n], M.printed));
  const bridge = new THREE.Mesh(S.bridge, M.printed);
  G.printed.add(bridge);
  movers.push({ obj: bridge, axis: Z, factor: 1, lift: true });
  sideLabels.push(label("servo_bracket: block under the motor", [J.saddle_x0 + 20, -J.bracket_w / 2 - 8, J.saddle_top - 25]),
    label("bracket_stop + lock_wedge", [J.stop_x, -30, 50]));
  label("motor_cradle: round the bottom servo's Ø50 circle", [J.crad_out, -J.crad_out / 2, J.crad_top - 5]);
  label("base_ring (end stops)", [J.base_half - 10, -J.base_half + 5, 10]);
  movers.push({ obj: label("top_bridge: H clamped on the L and R brackets", [J.bridge_out, -J.bracket_w / 2, J.top_plate_z + 8]), axis: Z, factor: 1, lift: true });
  label("drive_spacer ×6", [J.drive_x0 - J.pitch / 2, J.drive_y0 + J.drive_d + 5, 32]);

  // one platform
  const [px0, px1, py0, py1] = J.plat;
  box([px1 - px0, py1 - py0, 18], (px0 + px1) / 2, (py0 + py1) / 2, -18, M.wood, G.platform);
  label(`Platform ${px1 - px0} × ${py1 - py0} mm (18 mm plywood)`, [px0 + 90, py0, 0]);

  // ---------- electronics (box sizes: datasheet where known, otherwise typical; see "Measurements used") ----------
  const [cx0, cy0, cw, cd, ch] = J.conv;
  box([cw, cd, ch], cx0 + cw / 2, cy0 + cd / 2, 0, mat(0x2b2f33, 0.5, 0.4));
  const uni1 = cx0 + 40, uni2 = cx0 + 85, us = cx0 + 135;
  for (const x of [uni1, uni2, us]) box([34, 3, 34], x, cy0 - 1.5, 103, mat(0xdee2e6));
  box([16, 3, 22], cx0 + 182, cy0 - 1.5, 110, mat(0xc92a2a));
  box([24, 28, 26], uni1, cy0 - 14, 107, mat(0x111111));
  box([40, 30, 50], uni2, cy0 - 15, 95, mat(0x222222));
  box([28, 26, 32], us, cy0 - 13, 104, mat(0xf8f9fa));
  label("LVYUAN 800 W converter (21.5 × 18 × 18 cm)", [cx0 + cw / 2, cy0 + cd / 2, ch + 12]);
  label("240 V outlet → 3-prong cord", [uni1, cy0 - 30, 150]);
  label("12 V 2 A adapter", [uni2, cy0 - 30, 160]);
  label("5 V USB charger (120 V outlet)", [us + 20, cy0 - 30, 145]);

  const drives = [];
  "URFLB".split("").forEach((f, k) => {
    const cx = J.drive_x0 + k * J.pitch, y0 = J.drive_y0;
    box([40, J.drive_d, J.drive_h], cx, y0 + J.drive_d / 2, 0, M.drive);
    box([30, 2, 16], cx, y0 - 1, 140, mat(0x111111));
    box([8, 2, 4], cx - 6, y0 - 1.5, 147, mat(0xff3333, 0, 0.3));
    box([12, 6, 12], cx + 10, y0 - 3, 112, mat(0x495057));
    box([30, 6, 14], cx, y0 - 3, 86, mat(0x343a40));
    box([16, 12, 12], cx, y0 - 6, 54, mat(0xadb5bd));
    box([34, 6, 30], cx, y0 - 3, 4, mat(0x2b8a3e));
    label(`A6-400RS – ${f}`, [cx, y0 + J.drive_d / 2, J.drive_h + 12]);
    drives.push({ f, k, cx, l1: [cx - 12, y0 - 6, 26], l2: [cx - 5, y0 - 6, 26], pe: [cx + 13, y0 - 6, 26],
      mot: [cx + 4, y0 - 6, 12], enc: [cx, y0 - 12, 60], rs: [cx + 10, y0 - 6, 118] });
  });

  const [jx, jy, js, jh] = J.jbox;
  box([js, js, jh], jx + js / 2, jy + js / 2, 0, mat(0x868e96, 0.1, 0.6));
  box([js + 4, js + 4, 3], jx + js / 2, jy + js / 2, jh, mat(0xadb5bd));
  label("4×4 in electrical box: L1 / L2 / ground splits", [jx + js / 2, jy + js / 2, jh + 14]);

  const [tx, ty, tw, td, th] = J.tb6600;
  box([tw, td, th], tx + tw / 2, ty + td / 2, 0, mat(0x1b1b1b));
  label("TB6600 (12 V)", [tx + tw / 2, ty + td / 2, th + 10]);

  const [bx, by, bw, bd] = J.bboard;
  box([bw, bd, 10], bx + bw / 2, by + bd / 2, 0, mat(0xf1f3f5));
  const esp = [bx + bw / 2, by + 60, 16], rs = [bx + bw / 2, by + 130, 15];
  box([26, 69, 6], esp[0], esp[1], 10, mat(0x1c3d2a)); label("ESP32-S3 (Freenove WROOM)", [esp[0], esp[1], 32]);
  box([14, 44, 5], rs[0], rs[1], 10, mat(0x1864ab)); label("RS485 module", [rs[0] + 20, rs[1], 26]);

  const t = THREE.MathUtils.degToRad(J.con_tilt), [kx, ky] = J.console_xy;
  const onPanel = (u, v, n) => new THREE.Vector3(kx + u, ky + v * Math.cos(t) - n * Math.sin(t), J.con_h0 + v * Math.sin(t) + n * Math.cos(t));
  const panelMesh = (geo, m, u, v, n, cyl) => {
    const o = new THREE.Mesh(geo, m);
    o.position.copy(onPanel(u, v, n));
    o.rotation.x = cyl ? t + Math.PI / 2 : t;
    G.elec.add(o);
  };
  panelMesh(new THREE.BoxGeometry(71, 24, 6), mat(0x222222), J.con_w / 2, J.lcd_v, 0.5);
  panelMesh(new THREE.BoxGeometry(64, 14, 1), mat(0x74c0fc, 0, 0.3), J.con_w / 2, J.lcd_v, 3.6);
  panelMesh(new THREE.CylinderGeometry(2, 2, 16), mat(0x333333), J.con_w / 2, J.joy_v, 4, true);
  panelMesh(new THREE.CylinderGeometry(12, 12, 8, 32), mat(0x222222), J.con_w / 2, J.joy_v, 14, true);
  label("16×2 LCD + joystick, tilted 35°", onPanel(J.con_w / 2, 105, 22).toArray());

  // ---------- wiring ----------
  const RED = 0xe03131, RED2 = 0xb02525, GREEN = 0x2fb344;
  wire([[cx0 + cw / 2, cy0 + cd, 60], [cx0 + cw / 2, py1 + 40, 20], [px1 + 60, py1 + 60, -40]], 0x111111, 3);   // converter -> wall
  wire([[uni1, cy0 - 28, 120], [uni1, cy0 - 12, 30], [250, -196, 20], [189, -150, 14], [189, 0, 40],
    [189, 70, 24], [jx + js, jy + js / 2, 25]], 0x111111, 3);                                                // 240 V cord -> box
  for (const d of drives) {
    const o = d.k * 3, a = [jx + js, jy + js - 15 - o, 18], b = [194, 36 - o, 10];
    wire([a, b, [d.l1[0], 30, 20], d.l1], RED, 1.6);
    wire([[a[0], a[1] - 2, a[2]], [b[0], b[1] - 2, b[2]], [d.l2[0], 28, 20], d.l2], RED2, 1.6);
    wire([[a[0], a[1] - 4, a[2]], [b[0], b[1] - 4, b[2]], [d.pe[0], 26, 20], d.pe], GREEN, 1.4);
  }
  wire([[uni2, cy0 - 30, 98], [uni2 - 5, -200, 8], [190, -189, 8], [-20, -188, 40], [-70, -186, 20], [tx + tw, ty + td / 2, 18]], 0xff6b6b, 1.6);
  wire([[us, cy0 - 26, 104], [us - 5, -198, 8], [bx + bw + 4, -170, 8], [esp[0], esp[1] - 36, 14]], 0xdddddd, 1.5);
  wire([[esp[0], esp[1] + 36, 14], [rs[0], rs[1] - 24, 14]], 0xb07cff, 1.2);
  const chain = [[rs[0], rs[1] + 24, 14], ...drives.map(d => d.rs)];
  wire([chain[0], [rs[0] + 5, 10, 60], [drives[0].cx - 10, 30, 110], chain[1]], 0xb07cff, 1.2);
  for (let i = 1; i + 1 < chain.length; i++) {
    const a = chain[i], b = chain[i + 1];
    wire([a, [(a[0] + b[0]) / 2, a[1] - 14, a[2] - 12], b], 0xb07cff, 1.2);
  }
  label("120 Ω across A/B here (you add it)", [drives[4].rs[0] + 15, drives[4].rs[1] - 10, drives[4].rs[2] + 14]);
  wire([[esp[0] - 13, esp[1] - 20, 14], [188, -186, 10], [-20, -187, 42], [-60, -184, 14], [tx + tw, ty + 20, 22]], 0xffd60a, 1.2);
  const nz = Hc + J.nema_face + J.nema_len - 6;
  wire([[tx + tw / 2, ty + td, 18], [tx + tw / 2 + 10, ty + td + 14, 40], [-66, -66, 150], [-58, -58, nz - 15],
    [-J.nema_sq / 2 - 2, -8, nz]], 0xf77f00, 2);                                                             // up the front-left corner
  wire([[esp[0] - 13, esp[1] + 10, 14], [189, -120, 22], [kx + J.con_w / 2 + 20, ky + J.con_run + 12, 14],
    [kx + J.con_w / 2, ky + J.con_run - 2, 8]], 0x52b788, 1.2);

  // servo cables: drive -> its motor's connectors (3 m cables come with the kit)
  const conn = f => new THREE.Vector3(-J.servo_sq / 2 - 15, 0, J.servo_face + 66).applyMatrix4(motorMatrix(f));
  const route = {
    U: c => [[120, 192, 30], [-60, 188, 30], [-100, 100, 14], [c.x - 22, c.y + 22, c.z]], L: c => [[175, 60, 140], [c.x + 10, 10, c.z + 30]],
    B: c => [[150, 150, 110], [20, c.y + 10, c.z + 30]], R: c => [[120, 196, 60], [-120, 196, 80], [c.x - 10, 20, c.z + 30]],
    F: c => [[189, -40, 60], [100, -110, 150], [20, c.y - 10, c.z + 30]],
  };
  for (const d of drives) {
    const c = conn(d.f), via = route[d.f](c), start = [194, 40 - d.k * 3, 30];
    wire([d.mot, [d.mot[0], 34, 10], start, ...via, c.toArray()], 0x111111, 2.6);
    wire([d.enc, [d.enc[0], 30, 50], [start[0], start[1] + 4, start[2] + 6], ...via.map(p => [p[0] + 5, p[1] + 5, p[2]]), c.toArray()], 0x8899a6, 1.8);
  }

  // measurements panel
  const rows = [
    ["Cube", "55.5 mm", "you"], ["Servo flange / length", `${J.servo_sq} / ${J.servo_len} mm`, "you"],
    ["Servo PCD / holes / spigot", "Ø70 / 4×Ø5.5 / Ø50×3", "A6M60 drawing"],
    ["Servo shaft", "Ø14 h6 × 30, 5 mm key 14 long (16 over key), M5 × 10 thread", "A6M60 drawing"],
    ["A6-400RS drive", "170 × 150 × 40", "StepperOnline"], ["LVYUAN 800 W converter", "215 × 180 × 180, 3 kg", "Amazon listing"],
    ["17HE19-2004S", "42.3² × 48, Ø5 D × 24, M3 on 31", "datasheet"], ["Attachment (NEMA, D)", "16.2 block, 5 mm D hole 10.5 deep", "your STL"],
    ["Cube centre height", `${J.Hc} mm`, "computed"], ["Servo flange from cube centre", `${J.servo_face} mm`, "computed"],
    ["NEMA face from cube centre", `${J.nema_face} mm`, "computed"], ["Top bridge", `${2 * J.bridge_out} × ${J.bracket_w} mm`, "computed"],
    ["TB6600", "96 × 71 × 37", "ASSUMED"], ["Joystick module holes", "26.5 × 20, M3", "ASSUMED"],
    ["LCD 1602", "80 × 36, holes 75 × 31, bezel 71.2 × 24", "typical"], ["Breadboard / ESP32 board", "165×55 / 69×26", "typical"],
  ];
  $("dims").innerHTML = rows.map(r => `<tr><td>${r[0]}</td><td>${r[1]}</td><td${r[2] === "ASSUMED" ? ' style="color:#ffa94d"' : ""}>${r[2]}</td></tr>`).join("");

  update();
}

function update() {
  const ex = +$("explode").value, lift = +$("lift").value;
  for (const m of movers) {
    if (!m.home) m.home = m.obj.position.clone();
    m.obj.position.copy(m.home).addScaledVector(m.axis, ex * m.factor);
    if (m.lift) m.obj.position.z += lift;
  }
  G.cube.visible = $("gCube").checked;
  G.sweep.visible = $("gSweep").checked;
  G.drive.visible = $("gDrive").checked;
  G.motors.visible = $("gMotors").checked;
  G.printed.visible = $("gPrinted").checked;
  G.platform.visible = $("gPlatform").checked;
  G.elec.visible = $("gElec").checked;
  G.wires.visible = $("gWires").checked && ex === 0 && lift === 0 && $("gSides").checked;
  for (const o of sides) o.visible = $("gSides").checked;
  for (const o of sideLabels) o.visible = $("gSides").checked;
  G.labels.visible = $("gLabels").checked;
  labelRenderer.domElement.style.display = G.labels.visible ? "" : "none";
}
for (const id of ["explode", "lift", "gCube", "gSweep", "gDrive", "gMotors", "gPrinted", "gSides", "gPlatform", "gElec", "gWires", "gLabels"])
  $(id).addEventListener("input", update);

function resize() {
  renderer.setSize(innerWidth, innerHeight);
  labelRenderer.setSize(innerWidth, innerHeight);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
}
addEventListener("resize", resize);
resize();
renderer.setAnimationLoop(() => {
  controls.update();
  renderer.render(scene, camera);
  labelRenderer.render(scene, camera);
});
