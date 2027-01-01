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
  <button data-cam="ui">Console</button>
    <button data-cam="all">All</button></div>
  <label>Explode <input id="explode" type="range" min="0" max="80" value="0"></label>
  <label>Lift the top bridge off (to load the cube) <input id="lift" type="range" min="0" max="60" value="0"></label>
  <label><input id="gCube" type="checkbox" checked> Cube (55.5 mm)</label>
  <label><input id="gSweep" type="checkbox"> Cube turning radius (39.2 mm)</label>
  <label><input id="gDrive" type="checkbox" checked> Drive parts: servo_drive ×5, D attachment</label>
  <label><input id="gMotors" type="checkbox" checked> Motors: 5 A6 servos + NEMA 17 on D</label>
  <label><input id="gPrinted" type="checkbox" checked> <span style="color:#ff8c1a">&#9632;</span> 3D-printed mounts</label>
  <label><input id="gSides" type="checkbox" checked> Side motors + brackets (untick to see the bottom servo)</label>
  <label><input id="gPlatform" type="checkbox" checked> Wooden board</label>
  <label><input id="gElec" type="checkbox" checked> Electronics</label>
  <label><input id="gWires" type="checkbox" checked> Wiring</label>
  <label><input id="gLabels" type="checkbox" checked> Labels</label>
  <div style="margin:4px 0 0 4px; font-size:12px">
    <span style="color:#fff">&#9644;</span> 240 V hot (L1) &nbsp; <span style="color:#111;background:#ccc">&#9644;</span> neutral (L2) &nbsp; <span style="color:#2fb344">&#9644;</span> ground &nbsp;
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
    <tr><td><a href="${P}print/motor_cradle.stl">motor_cradle.stl</a> (holds the bottom servo)</td><td>1</td></tr>
    <tr><td><a href="${P}print/base_ring.stl">base_ring.stl</a> (end stops on the wood)</td><td>1</td></tr>
    <tr><td><a href="${P}print/top_bridge.stl">top_bridge.stl</a> (H shape, holds the NEMA)</td><td>1</td></tr>
    <tr><td><a href="${P}print/control_console.stl">control_console.stl</a> (LCD + joystick, covers the TB6600)</td><td>1</td></tr>
    <tr><td><a href="${P}print/power_box.stl">power_box.stl</a> (transformer, wall plug)</td><td>1</td></tr>
    <tr><td><a href="${P}print/power_lid.stl">power_lid.stl</a> (breaker + switch)</td><td>1</td></tr>
    <tr><td><a href="${P}print/power_door.stl">power_door.stl</a> (removable wall under the plug)</td><td>1</td></tr>
    <tr><td><a href="${P}print/outlet_frame.stl">outlet_frame.stl</a> (holds the outlet in the lid)</td><td>1</td></tr>
    <tr><td><a href="${P}print/lever_holder.stl">lever_holder.stl</a> (4 lever nuts, beside the last drive)</td><td>1</td></tr>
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
<li><b>Cord:</b> use a 3-prong desktop PC cord (SJT, 300 V insulation), not the 2-wire laptop cord. The drives need ground.
  The plug's middle pin must be wired straight through to the drives' ground; check it with a multimeter.</li>
<li><b>Power box:</b> drop the transformer in, slide the plug's flange down its groove, put the switch and breaker in the lid, then screw the lid on
  with 4 × M5 × 25 (they cut their own thread). Hold the box down with 4 × #10 × 1" wood screws and the transformer with its own dish and middle bolt.
  The wall under the plug comes off with 2 × M4 × 16 screws, to reach the wire joints. Pull the cord out before opening anything.</li>
<li><b>Splitting:</b> 4 lever nuts in the lever_holder, screwed (2 × #10 × ¾") or glued to the wood beside the last drive. 240 V and 0 V each go to all 5 drives. Ground goes from the plug to one drive's ground screw, then from drive to drive.
  Lever nuts: 2 linked for red 1 (white wires to the drives; red 2 is not used, cap its end because it is live), 2 linked for neutral, and a 3-way for blue 2 (12 V board, outlet).
  See <a href="wiring/power_wiring.svg">the wiring diagram</a>. First measure that the two blues match each other. Only the feeds leave the power box through the slot at the back: 240 V, neutral, ground, and the wires for the 12 V board and the outlet's neutral</li>
<li><b>Fuses / NTC dropped:</b> fine. The converter's breaker protects the cord and the 14 AWG wires, and each drive soft-starts its own
  capacitor. Keep the ground and the closed box.</li>
<li>The thin red/green spool wire is for signals only, never 240 V.</li>
<li><b>TB6600:</b> needs 9–42 V DC. 5 V won't run it; the Uno only sent it step/dir signals. Use the board of a 12 V 2 A adapter.
  Its bare board carries live 120 V and stays charged after unplugging: cover it. Its two 120 V wires come from the power box, after the breaker and switch.
  <b>ESP32:</b> a 5 V USB charger in the outlet in the power box's lid. One switch turns everything off.</li>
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
<li><b>Motor numbers,</b> seen from the front: 1 front (blue, F), 2 left (red, R), 3 back (green, B), 4 right (orange, L), 5 bottom (yellow, U).</li>
<li><b>The cube sits upside down:</b> yellow (U) on the bottom servo, white (D) on the NEMA. The solver never turns D, so the slow NEMA is
  still only used for mirroring.</li>
<li><b>Weight:</b> the cube pushes straight down the shaft with about 1.2 N. That adds roughly 0.2% of the motor's rated torque as friction.</li>
<li><b>Mounting:</b> the cradle plate fits round the motor's Ø50 circle and bolts to its flange. Bolt the motor in first. Lay the base
  ring on the wood, lower the cradle's feet into its cutouts, then screw both down. The bottom motor's plugs face the wide opening, towards the transformer.</li>
<li><b>NEMA bridge:</b> an H lying across the left and right brackets, so the cube stays open to the front and back. Its two side bars drop over
  the tops of the bracket plates; 4 × M5 × 25 clamp them, heads on the motor side, nuts in the pockets on the cube side.</li>
</ul>
<h4>Loading the cube</h4>
<ol><li>Take out the 4 bridge screws and lift the bridge off, with the NEMA and its attachment on it.</li><li>Take out the 4 foot screws of each side bracket, slide the brackets back 13 mm.</li>
<li>Set the cube on the bottom servo, yellow side down, blue to the front, red on the left.</li><li>Push the brackets in to the base stops, put the foot screws back.</li>
<li>Lower the bridge so the attachment goes into the white centre, then tighten its 4 screws.</li></ol>
<h4>Printing</h4>
<table>
<tr><td><b>Part</b></td><td><b>Material</b></td><td><b>Settings / orientation (as exported)</b></td></tr>
<tr><td>servo_drive ×5</td><td>PAHT-CF (best), PETG-CF</td><td>100% infill, 6 walls, 0.12–0.16 mm; motor end down; dry 8 h at 80 °C; hardened nozzle</td></tr>
<tr><td>cube_attachment ×1</td><td>PETG or PAHT-CF</td><td>100% infill; cube end down</td></tr>
<tr><td>servo_bracket ×2, servo_bracket_top ×2</td><td>PETG-CF or PETG</td><td>1.0 mm nozzle: 2 walls, 10% gyroid, 0.5 mm layers; plate face down; brim; no supports. PLA is fine for test fits</td></tr>
<tr><td>motor_cradle ×1</td><td>PETG or PETG-CF</td><td>5 walls, 40%; plate down, legs up, no supports. Not PLA (it holds a warm servo)</td></tr>
<tr><td>base_ring ×1</td><td>PETG</td><td>4 walls, 40%; flat</td></tr>
<tr><td>top_bridge ×1</td><td>PETG or PLA</td><td>4 walls, 40%; top face down, no supports</td></tr>
<tr><td>control_console ×1</td><td>PLA or PETG</td><td>3 walls, 20%; panel face down, no supports</td></tr>
<tr><td>power_box ×1, power_lid ×1, power_door ×1, outlet_frame ×1, lever_holder ×1</td><td>PETG, not PLA (the transformer gets warm)</td><td>4 walls, 25%; box floor down, lid top face down, door flat, no supports</td></tr>
</table>
<h4>Hardware</h4>
<ul>
<li>Servo flanges: 20 × M5 × 25 + nuts. servo_drive: 5 × M5 × 20 socket (no washers), 5 × M3 × 12 + nuts.</li>
<li>Side brackets: 16 × M5 × 25 into threaded inserts or T-nuts in the wood (they come out to load the cube; wood screws wear the holes out).</li>
<li>NEMA bridge: 4 × M5 × 25 + nuts. Stepper: 4 × M3 × 8. Cradle: 6 × #10 × 1" wood screws; base ring: 6 × #10 × ¾" flat-head. Drives: screwed straight to the board through their own holes. Console: 2 × #10 × 1" wood screws down through the right pillar, 2 × M3 × 16 + nuts for the TB6600's oval slots (nuts in the channels on the outside of the pillar), 4 × M3 × 6 for the LCD (longer ones poke through the panel), 4 × M3 × 8 for the joystick.</li>
<li>Felt pads (0.5 mm) between each side servo and its block.</li>
<li>4 × Wago 221-415, 1 × Wago 221-413, about 3 m of 14 AWG (black, white, green), 3-prong cord, 12 V 2 A adapter (board only), 5 V USB charger.</li>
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
  elec: { pos: [330, -480, 420], target: [230, 0, 60] },
  ui: { pos: [-520, 190, 330], target: [-60, 110, 50] },
  all: { pos: [-330, -640, 720], target: [90, 20, 40] },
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
const NAMES = ["v_servo", "v_nema", "v_drive", "v_attachment", "v_bracket", "v_bracket_top", "v_cradle", "v_ring", "v_bridge",
  "v_console", "v_power_box", "v_power_lid", "v_power_door", "v_outlet_frame", "v_lever_holder", "v_transformer"];
Promise.all([fetch(`${P}machine.json`, { cache: "no-store" }).then(r => r.json()), ...NAMES.map(stl)])
  .then(([J, ...geos]) => build(J, Object.fromEntries(NAMES.map((n, i) => [n.slice(2), geos[i]]))))
  .catch(e => { msg.style.display = "block"; msg.textContent = "Could not load the machine files: " + e; });

const sideLabels = [];
const sides = [];    // everything that belongs to the 4 side motors
const movers = [];   // {obj, axis: Vector3 (in the parent's frame), factor, lift}
const X = new THREE.Vector3(1, 0, 0), Z = new THREE.Vector3(0, 0, 1);
const yawTilt = deg => new THREE.Matrix4().makeRotationZ(THREE.MathUtils.degToRad(deg)).multiply(new THREE.Matrix4().makeRotationY(Math.PI / 2));
const MOTOR = { F: "1 – front (blue)", R: "2 – left (red)", B: "3 – back (green)", L: "4 – right (orange)", U: "5 – bottom (yellow)" };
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

  // cube: yellow U, blue F, red R, green B, orange L, white D; centre stickers left off (the attachments go there)
  const s = J.cube / 3, col = { U: 0xffd500, D: 0xffffff, F: 0x0051ba, B: 0x009e60, R: 0xc41e3a, L: 0xff5800 };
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
    if (f === "D") movers.push({ obj: label("NEMA 17 (17HE19-2004S) – D (white), mirroring only", [0, 0, Hc + J.nema_face + J.nema_len + 12]), axis: Z, factor: 1.3, lift: true });
    else {
      const ax = axisOf(f);
      const p = ax.clone().multiplyScalar(J.servo_face + J.servo_len / 2).add(new THREE.Vector3(0, f === "U" ? -45 : 0, Hc + (f === "U" ? 0 : 42)));
      movers.push({ obj: label(`Motor ${MOTOR[f]}`, p.toArray()), axis: ax, factor: f === "U" ? 0 : 1 });
      if (f !== "U") sideLabels.push(movers[movers.length - 1].obj);
    }
  }
  sideLabels.push(label("servo_drive: printed, on the shaft + key", [0, -J.drive_end, Hc - 24]));

  // printed mounts: per side a bracket (walls + saddle)
  for (const yaw of [0, 90, 180, 270]) {
    const g = new THREE.Group();
    g.rotation.z = THREE.MathUtils.degToRad(yaw);
    G.printed.add(g);
    sides.push(g);
    for (const [geo, axis, factor] of [[yaw % 180 ? S.bracket : S.bracket_top, X, 1]]) {
      const mesh = new THREE.Mesh(geo, M.printed);
      g.add(mesh);
      movers.push({ obj: mesh, axis, factor });
    }
  }
  for (const n of ["cradle", "ring", "console"]) G.printed.add(new THREE.Mesh(S[n], M.printed));
  const bridge = new THREE.Mesh(S.bridge, M.printed);
  G.printed.add(bridge);
  movers.push({ obj: bridge, axis: Z, factor: 1, lift: true });
  sideLabels.push(label("servo_bracket: block under the motor", [J.saddle_x0 + 20, -J.bracket_w / 2 - 8, J.saddle_top - 25]));
  label("motor_cradle: round the bottom servo's Ø50 circle", [J.crad_out, -J.crad_out / 2, J.crad_top - 5]);
  label("base_ring (end stops)", [J.base_half - 10, -J.base_half + 5, 10]);
  movers.push({ obj: label("top_bridge: H clamped on the L and R brackets", [J.bridge_out, -J.bracket_w / 2, J.top_plate_z + 8]), axis: Z, factor: 1, lift: true });

  // one platform
  const [px0, px1, py0, py1] = J.plat;
  box([px1 - px0, py1 - py0, 18], (px0 + px1) / 2, (py0 + py1) / 2, -18, M.wood, G.platform);
  label("Board (front and left edges measured, the rest a guess)", [px0 + 90, py0, 0]);

  // ---------- electronics (box sizes: datasheet where known, otherwise typical; see "Measurements used") ----------
  // power box: round holder with the transformer, plug on the right, breaker + switch in the lid (lid lifts with Explode)
  const [cx0, cy0] = J.conv;
  const pw = new THREE.Group();
  pw.position.set(cx0 + J.conv[2] / 2, cy0 + J.conv[2] / 2, 0);
  pw.rotation.z = Math.PI / 2;
  G.printed.add(pw);
  const pwElec = new THREE.Group();
  pwElec.position.copy(pw.position);
  pwElec.rotation.z = Math.PI / 2;
  G.elec.add(pwElec);
  pw.add(new THREE.Mesh(S.power_box, M.printed));
  pwElec.add(new THREE.Mesh(S.transformer, mat(0x8a5a3c, 0.4, 0.4)));
  const pLid = new THREE.Mesh(S.power_lid, M.printed), onLid = new THREE.Group();
  pw.add(pLid);
  pwElec.add(onLid);
  const pDoor = new THREE.Mesh(S.power_door, M.printed);
  pw.add(pDoor);
  movers.push({ obj: pDoor, axis: new THREE.Vector3(0, -1, 0), factor: 0.6 });
  const lidTop = J.pw_z + J.pw_lid, blk = mat(0x1b1b1b, 0.1, 0.6);
  box([25.3, 31, 2], J.sw_x, J.sw_y, lidTop, blk, onLid);
  box([17, 22, 5], J.sw_x, J.sw_y, lidTop + 1, mat(0xff3b1f, 0, 0.4), onLid);
  box([21.4, 25.9, 20], J.sw_x, J.sw_y, lidTop - 20, blk, onLid);
  box([13, 28, 22.7], J.brk_x, J.brk_y, J.pw_z + 1 - 22.7, blk, onLid);
  for (const [d, h, z] of [[18, 4, lidTop], [10, 9, J.pw_z + 1]]) {
    const c = new THREE.Mesh(new THREE.CylinderGeometry(d / 2, d / 2, h, 32), mat(0x2b2b2b, 0.1, 0.5));
    c.rotation.x = Math.PI / 2;
    c.position.set(J.brk_x, J.brk_y, z + h / 2);
    onLid.add(c);
  }
  onLid.add(new THREE.Mesh(S.outlet_frame, M.printed));
  box([26.7, 26.8, 3], J.pw_mid, J.out_y, lidTop, blk, onLid);
  box([23, 21, 21], J.pw_mid, J.out_y, lidTop - 21, blk, onLid);
  box([27, 27, 27], J.pw_mid, J.out_y + 3, lidTop + 3, mat(0xf8f9fa), onLid);   // USB charger, sticks up
  box([12, 7, 24], J.pw_mid, J.out_y + 3, lidTop + 30, blk, onLid);
  const fy = -J.pw_y - J.plug_in - J.plug_flange[2] / 2;
  box([J.plug_flange[0], J.plug_flange[2], J.plug_flange[1]], J.pw_mid, fy, J.plug_z, blk, pwElec);
  box([26, 16, 19.2], J.pw_mid, fy + 9.4, J.plug_z + 1.9, blk, pwElec);
  for (const o of [pLid, onLid]) movers.push({ obj: o, axis: Z, factor: 1 });
  const at = (x, y, z) => [pw.position.x - y, pw.position.y + x, z];
  const plugAt = at(J.pw_mid, J.pw_y0, J.plug_z + J.plug_flange[1] / 2), outAt = at(J.pw_x[1], 0, 13);
  label("power_box: transformer, wall plug, breaker, switch", at(0, 0, 90));
  label("120 V in", at(J.pw_mid, J.pw_y0 - 25, J.plug_z + 10));
  label("240 V + ground to the drives", at(J.pw_x[1] + 16, 0, 20));
  label("120 V outlet + USB charger (5 V for the ESP32)", at(J.pw_mid, J.out_y, 150));
  const psu = [40, 113];                                              // 12 V adapter board on the back bracket's foot (size from the photo)
  box([36, 66, 2], ...psu, J.base_t + 4, mat(0xd8b45a));
  box([26, 18, 16], psu[0], psu[1] + 2, J.base_t + 6, mat(0x1f3a8a));
  box([14, 14, 20], psu[0] + 8, psu[1] - 20, J.base_t + 6, mat(0x14532d));
  label("12 V board: live 120 V, needs a cover", [psu[0], psu[1], 44]);

  const wg = new THREE.Group();                                        // lever nuts beside the last drive: white (hot) on the outside, black (neutral) towards the drive
  wg.position.set(J.wg_pos[0], J.wg_pos[1], 0);
  wg.rotation.z = -Math.PI / 2;
  G.elec.add(wg);
  wg.add(new THREE.Mesh(S.lever_holder, M.printed));
  const nut = (sx, sy) => [sx * (J.wg_wall + J.wg_p[0]) / 2, sy * (J.wg_mid + J.wg_p[1]) / 2];
  for (const sx of [-1, 1]) for (const sy of [-1, 1]) {
    const [x, y] = nut(sx, sy);
    box([J.wago[0], J.wago[1], J.wago[2]], x, y, J.wg_base, mat(0xdde3e8), wg);
    box([J.wago[0] - 2, 0.6, 9], x, y + J.wago[1] / 2, J.wg_base + 8, mat(0xff8c1a), wg);
  }
  const port = (hot, i, k) => {                                        // where wire k (0-4) goes into lever nut i (0 = nearer the power box)
    const [x, y] = nut(i ? -1 : 1, hot ? 1 : -1), a = x + (2 - k) * 5.7;
    return [J.wg_pos[0] + y, J.wg_pos[1] - a, J.wg_base + J.wago[2]];
  };
  label("lever_holder: 4 lever nuts, 240 V to the drives", [J.wg_pos[0], J.wg_pos[1] - 30, 34]);

  const drives = [];
  "FRBLU".split("").forEach((f, k) => {   // side by side, screwed to the board, front panel (display, terminals) up, network sockets to the front
    const cx = J.drive_x0 + k * J.pitch, y0 = J.drive_y0, z = J.drive_h;
    box([39.4, J.drive_d, z], cx, y0 + J.drive_d / 2, 0, M.drive);
    box([30, 18, 2], cx, y0 + 12, z, mat(0x111111));
    box([22, 34, 6], cx, y0 + 62, z, mat(0x495057));
    box([16, 10, 5], cx, y0 + 100, z, mat(0xadb5bd));
    box([22, 34, 18], cx, y0 + 145, z, mat(0x111111));
    box([14, 3, 30], cx + 5, y0 - 1, 80, mat(0xadb5bd));
    box([18, 10, 8], cx - 10, y0 + J.drive_d + 5, 42, mat(0xced4da));   // ground screws, on the end below the terminals
    label(`Drive ${MOTOR[f]}`, [cx, y0 + 10 + k * 26, z + 14]);
    drives.push({ f, k, cx, l1: [cx - 6, y0 + 160, z + 14], l2: [cx, y0 + 160, z + 14], gnd: [cx - 10, y0 + J.drive_d + 5, 50],
      mot: [cx, y0 + 134, z + 18], enc: [cx, y0 + 100, z + 6], rs: [cx + 5, y0 - 4, 95] });
  });

  // console, TB6600 and breadboard: laid out as the user sees them, then turned to the board's left edge next to the drives
  const ui = new THREE.Group(), turn = THREE.MathUtils.degToRad(J.con_turn);
  ui.rotation.z = turn;
  G.elec.add(ui);
  const uw = p => new THREE.Vector3(...p).applyAxisAngle(Z, turn).toArray();
  const [tx, ty, tw, td, th] = J.tb6600;
  box([57, td, th], tx + tw - 28.5, ty + td / 2, 0, mat(0x1b1b1b), ui);
  box([15, 61.5, 22], tx + 7.5, ty + 45.8, 4, mat(0x2b8a3e), ui);
  label("TB6600 (12 V), hidden under the console", uw([tx, ty + td - 10, 20]));

  const [bx, by, bw, bd] = J.bboard;
  box([bw, bd, 10], bx + bw / 2, by + bd / 2, 0, mat(0xf1f3f5), ui);
  const esp = [bx + bw / 2, by + 126, 16], rs = [bx + bw / 2, by + 40, 15];   // the ESP32's USB end faces the drives
  box([26, 69, 6], esp[0], esp[1], 10, mat(0x1c3d2a), ui); label("ESP32-S3 (Freenove WROOM)", uw([esp[0], esp[1], 32]));
  box([14, 44, 5], rs[0], rs[1], 10, mat(0x1864ab), ui); label("RS485 module", uw([rs[0] + 20, rs[1], 26]));

  const t = THREE.MathUtils.degToRad(J.con_tilt), [kx, ky] = J.console_xy;
  const onPanel = (u, v, n) => new THREE.Vector3(kx + u, ky + v * Math.cos(t) - n * Math.sin(t), J.con_h0 + v * Math.sin(t) + n * Math.cos(t));
  const panelMesh = (geo, m, u, v, n, cyl) => {
    const o = new THREE.Mesh(geo, m);
    o.position.copy(onPanel(u, v, n));
    o.rotation.x = cyl ? t + Math.PI / 2 : t;
    ui.add(o);
  };
  panelMesh(new THREE.BoxGeometry(71, 24, 6), mat(0x222222), J.lcd_u, J.lcd_v, 0.5);
  panelMesh(new THREE.BoxGeometry(64, 14, 1), mat(0x74c0fc, 0, 0.3), J.lcd_u, J.lcd_v, 3.6);
  panelMesh(new THREE.CylinderGeometry(2, 2, 16), mat(0x333333), J.joy_u, J.joy_v, 4, true);
  panelMesh(new THREE.CylinderGeometry(12, 12, 8, 32), mat(0x222222), J.joy_u, J.joy_v, 12, true);
  label("Control console: 16×2 LCD + joystick, tilted 20°", uw(onPanel(J.con_w / 2, 105, 14).toArray()));

  // ---------- wiring ----------
  const RED = 0xe03131, GREEN = 0x2fb344;
  wire([plugAt, [plugAt[0] + 30, plugAt[1], plugAt[2]], [px1 - 10, plugAt[1] - 20, 14], [px1 + 60, plugAt[1] - 20, -40]], 0x111111, 3);   // plug -> wall
  const dBack = J.drive_y0 + J.drive_d, dRight = J.drive_x0 + 4 * J.pitch + 20;
  for (const [hot, colour] of [[1, 0xe03131], [0, 0x111111]]) {          // one 240 V wire and one neutral from the power box, then split in the lever nuts
    const p = port(hot, 0, 0), o = hot * 4;
    wire([[outAt[0] + o, outAt[1] - 8, outAt[2]], [outAt[0] + o + 10, outAt[1] + 16, 12], [p[0] + 4, J.drive_y0 + 10, 14], [p[0], p[1] - 14, 34], p], colour, 1.6);
    const a = port(hot, 0, 4), b = port(hot, 1, 0);
    wire([a, [a[0], (a[1] + b[1]) / 2, a[2] + 7], b], hot ? 0xffffff : 0x111111, 1.3);
  }
  for (const d of drives) for (const [n, end, colour] of [[0, d.l1, 0xffffff], [1, d.l2, 0x111111]]) {   // lever nuts -> each drive
    const p = d.k < 3 ? port(!n, 0, 1 + d.k) : port(!n, 1, d.k - 2);
    wire([p, [p[0], p[1], p[2] + 22], [dRight + 8 + n * 3, dBack - 12, J.drive_h - 10 + d.k * 3], [dRight - 8, dBack + 4 + n * 3, J.drive_h + 16 + d.k * 2],
      [end[0] + 8, dBack + 4 + n * 3, J.drive_h + 16 + d.k * 2], end], colour, 1.3);
  }
  const gnds = drives.map(d => d.gnd).reverse();                       // ground: power box -> nearest drive's ground screw -> next drive ...
  wire([[outAt[0] + 18, outAt[1] - 8, outAt[2]], [outAt[0] + 28, outAt[1] + 16, 12], [dRight + 40, J.drive_y0 + 10, 12], [dRight + 40, dBack - 14, 14], [dRight + 4, dBack + 9, 50], gnds[0]], GREEN, 1.3);
  gnds.slice(1).forEach((b, k) => wire([gnds[k], [(gnds[k][0] + b[0]) / 2, b[1] + 3, 51], b], GREEN, 1.3));
  for (const [o, colour] of [[0, 0x111111], [3, RED]])                 // 120 V from the power box to the 12 V board
    wire([[outAt[0] - 14, outAt[1] - 8, 18], [outAt[0] - 24, outAt[1] + 18, 12], [160 + o, 54, 13], [90, 52 + o, 13], [71 + o, 62, 12], [66, 74 + o, 12], [psu[0] + 4 - o * 3, psu[1] - 30, 16]], colour, 1.4);
  wire([[psu[0] - 10, psu[1] + 32, 15], [18, 160, 14], [-50, 160, 16], uw([tx + 2, ty + 74, 14])], 0xff6b6b, 1.6);
  const usb = at(J.pw_mid, J.out_y + 3, lidTop + 54);
  wire([usb, [usb[0], usb[1] + 8, usb[2] + 14], [usb[0] - 6, 40, 110], [164, 52, 20], [90, 57, 16], [70, 66, 16], [68, 160, 14], [40, 190, 16], uw([esp[0], esp[1] + 34, 15])], 0xdddddd, 1.8);
  wire([uw([esp[0], esp[1] - 34, 14]), uw([rs[0], rs[1] + 22, 14])], 0xb07cff, 1.2);
  const chain = [uw([rs[0] - 8, rs[1], 14]), [-60, 222, 12],  ...drives.map(d => d.rs)];
  wire([chain[0], chain.splice(1, 1)[0], [20, 218, 14], [66, 172, 14], [72, 130, 16], [73, 72, 40], [drives[0].cx - 10, 44, 92], chain[1]], 0xb07cff, 1.2);
  for (let i = 1; i + 1 < chain.length; i++) {
    const a = chain[i], b = chain[i + 1];
    wire([a, [(a[0] + b[0]) / 2, a[1] - 14, a[2] - 12], b], 0xb07cff, 1.2);
  }
  label("120 Ω across A/B here (you add it)", [drives[4].rs[0] + 15, drives[4].rs[1] - 10, drives[4].rs[2] + 14]);
  wire([[esp[0] + 13, esp[1] - 10, 16], [-164, ty + 25, 22], [tx + 2, ty + 25, 14]].map(uw), 0xffd60a, 1.2);
  const nz = Hc + J.nema_face + J.nema_len - 6;
  wire([...[[tx + 2, ty + 62, 14], [-164, ty + 72, 24], [-163, -57, 40], [-100, -54, 70], [-66, -66, 150], [-58, -58, nz - 15]].map(uw),
    [-J.nema_sq / 2 - 2, 8, nz]], 0xf77f00, 2);                                                              // up the corner between the R and B brackets
  wire([[esp[0] + 13, esp[1] + 14, 16], [-164, esp[1] + 16, 26], [kx + 12, esp[1] + 18, 38], onPanel(J.lcd_u - 10, J.lcd_v, -12).toArray()].map(uw), 0x52b788, 1.2);

  // servo cables: drive -> its motor's connectors (3 m cables come with the kit)
  const conn = f => new THREE.Vector3(-J.servo_sq / 2 - 15, 0, J.servo_face + 66).applyMatrix4(motorMatrix(f));
  const route = {
    U: c => [[84, 62, 215], [112, 0, 222], [88, -60, 190], [66, -66, 70], [c.x + 20, c.y - 20, c.z + 4]], L: c => [[78, 70, 215], [c.x, 40, c.z + 25]],
    B: c => [[70, 180, 215], [20, c.y + 10, c.z + 30]], R: c => [[60, 190, 220], [-120, 170, 200], [c.x - 10, 20, c.z + 30]],
    F: c => [[80, 60, 225], [110, -40, 235], [100, -110, 220], [20, c.y - 10, c.z + 30]],
  };
  for (const d of drives) {
    const c = conn(d.f), via = route[d.f](c), start = [82, 170 - d.k * 4, 178 + d.k * 2];
    wire([d.mot, [d.mot[0] - 6, d.mot[1] - 8, 178 + d.k * 2], start, ...via, c.toArray()], 0x111111, 2.6);
    wire([d.enc, [d.enc[0] - 6, d.enc[1] + 6, 172], [start[0], start[1] - 6, start[2] - 3], ...via.map(p => [p[0] + 5, p[1] + 5, p[2]]), c.toArray()], 0x8899a6, 1.8);
  }

  // measurements panel
  const rows = [
    ["Cube", "55.5 mm", "you"], ["Servo flange / length", `${J.servo_sq} / ${J.servo_len} mm`, "you"],
    ["Servo PCD / holes / spigot", "Ø70 / 4×Ø5.5 / Ø50×3", "A6M60 drawing"],
    ["Servo shaft", "Ø14 h6 × 30, 5 mm key 14 long (16 over key), M5 × 10 thread", "A6M60 drawing"],
    ["A6-400RS drive", "170 × 150 × 40", "StepperOnline"], ["Space for the power box", "130 × 220", "you"], ["Transformer (LVYUAN 800 W)", "Ø111.1, hole 48; height 50 is a guess", "you"], ["Wall plug flange", "30.36 × 23.44 × 3.19", "you"], ["Outlet for the USB charger", "26.74 × 26.83 face, 23.31 × 21.31 body", "you"],
    ["17HE19-2004S", "42.3² × 48, Ø5 D × 24, M3 on 31", "datasheet"], ["Attachment (NEMA, D)", "16.2 block, 5 mm D hole 10.5 deep", "your STL"],
    ["Cube centre height", `${J.Hc} mm`, "computed"], ["Servo flange from cube centre", `${J.servo_face} mm`, "computed"],
    ["NEMA face from cube centre", `${J.nema_face} mm`, "computed"], ["Top bridge", `${2 * J.bridge_out} × ${J.bracket_w} mm`, "computed"],
    ["TB6600", "57 (72 with the terminals) × 95.75 × 28, slots 87 apart", "you"], ["Space for the console", "99.23 × 104.33", "you"], ["Joystick module holes", "26.5 × 20, M3", "you"],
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
