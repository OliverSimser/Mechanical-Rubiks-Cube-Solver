"""Checks the MRCS 2.0 machine design: motor axes through the cube centre (measured on the exported STLs),
clearances, shaft engagement, strength of the printed mounts, and printer fit.
Run after tools/export_machine_stl.ps1:  python tools/check_machine.py"""
import json, math, os, struct
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, "stl", "machine")
J = json.load(open(os.path.join(D, "machine.json")))
fails = 0


def check(name, value, need, unit="mm", less=False):
    global fails
    ok = value <= need if less else value >= need
    fails += not ok
    print(f"  {'OK ' if ok else 'BAD'} {name:<62} {value:8.2f} {unit:<5} (need {'<=' if less else '>='} {need})")


def load_stl(path):
    data = open(path, "rb").read()
    if data[:5] == b"solid" and b"facet" in data[:300]:
        v = [list(map(float, l.split()[1:4])) for l in data.decode().splitlines() if l.strip().startswith("vertex")]
        return np.array(v)
    n = struct.unpack("<I", data[80:84])[0]
    rec = np.frombuffer(data[84:84 + n * 50], dtype=np.dtype([("n", "<3f4"), ("v", "<9f4"), ("a", "<u2")]))
    return rec["v"].reshape(-1, 3).astype(float)


def hole_centre(v, plane_axis, plane_val, radius, guess):
    """Centre of a round hole: midpoint of the extremes of the vertices lying on that circle in the given plane."""
    o = [i for i in range(3) if i != plane_axis]
    on = v[np.abs(v[:, plane_axis] - plane_val) < 0.01]
    r = np.hypot(on[:, o[0]] - guess[0], on[:, o[1]] - guess[1])
    ring = on[np.abs(r - radius) < 0.3][:, o]
    return (ring.min(0) + ring.max(0)) / 2, len(ring)


Hc, half, cube = J["Hc"], J["half"], J["cube"]
print("1. Every motor axis goes through the cube centre (measured on the exported parts)")
v = load_stl(os.path.join(D, "view", "v_bracket.stl"))
c, n = hole_centre(v, 0, J["bracket_front"], (J["spigot_d"] + 0.4) / 2, (0, Hc))
check(f"side bracket spigot hole: offset from the axis ({n} pts)", math.hypot(c[0], c[1] - Hc), 0.05, less=True)
v = load_stl(os.path.join(D, "view", "v_cradle.stl"))
c, n = hole_centre(v, 2, J["crad_top"], (J["spigot_d"] + 0.4) / 2, (0, 0))
check(f"motor cradle spigot hole: offset from the axis ({n} pts)", math.hypot(*c), 0.05, less=True)
v = load_stl(os.path.join(D, "view", "v_plate.stl"))
c, n = hole_centre(v, 2, J["top_plate_z"] + J["top_t"], 22.6 / 2, (0, 0))
check(f"top plate NEMA hole: offset from the axis ({n} pts)", math.hypot(*c), 0.05, less=True)
check("cradle plate underside = bottom servo flange height", abs((Hc - J["servo_face"]) - J["crad_z"]), 0.01, less=True)
check("top plate upper face = NEMA face height", abs((Hc + J["nema_face"]) - (J["top_plate_z"] + J["top_t"])), 0.01, less=True)

print("2. Clearances")
R_sweep = half * math.sqrt(2)
post_in = J["post_xy"] - J["post_w"] / 2
FLANGE_T = 6.5
AXIAL = 70     # N: usual rating for 60 mm servos; the A6 manual gives no number
check("servo_drive neck inside the middle slice (other layers sweep past)", cube / 6 - J["neck_d"] / 2, 1)
check("servo_drive widens only beyond the layer sweep (radius 39.2)", J["neck_end"] - R_sweep, 1.5)
check("servo_drive end to the servo spigot face", (J["servo_face"] - J["spigot_h"]) - J["drive_end"], 0.5)
check("servo_drive to the bracket plate hole (radial)", (J["spigot_d"] + 0.4) / 2 - J["drive_od"] / 2, 5)
check("post to any turning layer (side layers: along the axis)", post_in - half, 5)
check("post to the top/bottom layer sweep (radius 39.2)", post_in * math.sqrt(2) - R_sweep, 5)
check("post to side servo_drive parts (sideways)", post_in - J["drive_od"] / 2, 5)
check("post to side bracket plates (along the axis)", J["bracket_front"] - (J["post_xy"] + J["post_w"] / 2), 3)
check("cradle plate to side bracket plates", J["bracket_front"] - J["crad_half"], 5)
check("cradle plate below the side servo_drive parts", (Hc - J["drive_od"] / 2) - J["crad_top"], 5)
check("cradle plate below the turning layers (radius 39.2)", (Hc - R_sweep) - J["crad_top"], 5)
check("cradle feet to the side bracket plates (corner of a foot)", J["bracket_front"] - (J["crad_foot"] + J["crad_leg"] / 2) / math.sqrt(2), 3)
check("bottom servo body between the cradle legs (each side)", (J["crad_out"] - 8) - J["servo_sq"] / 2, 0.3)
check("bottom servo off the wood", J["crad_z"] - (J["servo_len"] - J["spigot_h"]), 1)
check("cable gap between two brackets' feet, beside the bottom servo", (J["bracket_front"] - J["wing"]) * math.sqrt(2), 15)
check("top plate bosses to side bracket plates (sideways)", J["bracket_front"] - (J["post_xy"] + J["boss_w"] / 2), 5)
check("top plate bosses to the top layer sweep (radius 39.2)", (J["post_xy"] - J["boss_w"] / 2) * math.sqrt(2) - R_sweep, 5)
check("top plate above the turning layers", J["top_plate_z"] - (Hc + R_sweep), 5)
check("top plate above the D attachment block", J["top_plate_z"] - (Hc + J["att_outer"]), 5)
check("length of the side servo body resting on the block", J["saddle_x1"] - J["saddle_x0"], 25)
check("weight of the servo sits over the block (centre of its body to the block's end)", J["saddle_x1"] - (J["servo_face"] + (J["servo_len"] - 3) / 2), 5)
bolt_z = Hc - 35 * math.sqrt(0.5) - 4.25                        # underside of a lower flange bolt head
check("room under the lower flange bolts, 5 mm behind the flange", bolt_z - (J["saddle_top"] - J["bolt_cut"] + FLANGE_T + 5), 10)
check("foot screw holes to the block (screwdriver room)", J["foot_hole_y"] - J["block_w"] / 2, 10)
check("foot screw holes to the edge of the foot", J["wing2"] - J["foot_hole_y"] - 2.75, 5)
check("wide feet of neighbouring brackets apart", (J["servo_face"] + J["wing2"] - J["wing"] - J["wing2"]) * math.sqrt(2), 15)
gap = (Hc - J["servo_sq"] / 2) - J["saddle_top"]
check("saddle under the side servo body (pad gap, min)", gap, 0.2)
check("saddle under the side servo body (pad gap, max)", gap, 1.0, less=True)
check("saddle starts behind the flange bolt heads", J["saddle_x0"] - (J["servo_face"] + FLANGE_T), 5)
check("lock wedge sits above the platform when it first touches", J["wedge_raise"], 2)

# footprints on the platform (x0, x1, y0, y1)
def rot(b, yaw):
    pts = [(b[0], b[2]), (b[1], b[3])]
    c, s = round(math.cos(math.radians(yaw))), round(math.sin(math.radians(yaw)))
    xs = [c * x - s * y for x, y in pts]; ys = [s * x + c * y for x, y in pts]
    return (min(xs), max(xs), min(ys), max(ys))
machine = []
for yaw in (0, 90, 180, 270):
    machine += [rot((J["bracket_front"], J["foot_rear"], -J["wing2"], J["wing2"]), yaw),
                rot((J["stop_x"], J["stop_x"] + 16, -25, 25), yaw),
                rot((J["servo_face"], J["servo_face"] + J["servo_len"], -J["servo_sq"] / 2, J["servo_sq"] / 2), yaw)]
machine.append((-J["base_half"] - 10, J["base_half"] + 10, -J["base_half"] - 10, J["base_half"] + 10))
cv, jb, tb, bb = J["conv"], J["jbox"], J["tb6600"], J["bboard"]
x0d = J["drive_x0"] - J["pitch"] / 2 - 5
boxes = {
    "converter": (cv[0], cv[0] + cv[2], cv[1], cv[1] + cv[3]),
    "drives + spacers": (x0d, J["drive_x0"] + 4.5 * J["pitch"] + 5, J["drive_y0"], J["drive_y0"] + J["drive_d"]),
    "electrical box": (jb[0], jb[0] + jb[2], jb[1], jb[1] + jb[2]),
    "TB6600": (tb[0], tb[0] + tb[2], tb[1], tb[1] + tb[3]),
    "breadboard": (bb[0], bb[0] + bb[2], bb[1], bb[1] + bb[3]),
    "control console": (J["console_xy"][0], J["console_xy"][0] + J["con_w"], J["console_xy"][1], J["console_xy"][1] + J["con_run"]),
}
def gap2d(a, b):
    dx = max(b[0] - a[1], a[0] - b[1]); dy = max(b[2] - a[3], a[2] - b[3])
    return max(dx, dy)
pl = J["plat"]
for name, b in boxes.items():
    check(f"{name}: clear of the machine", min(gap2d(b, m) for m in machine), 2)
    check(f"{name}: on the platform", min(b[0] - pl[0], pl[1] - b[1], b[2] - pl[2], pl[3] - b[3]), 0)
names = list(boxes)
check("electronics boxes clear of each other", min(gap2d(boxes[a], boxes[b]) for i, a in enumerate(names) for b in names[i + 1:]), 2)
check("cable room in front of the drives (plugs stick out ~40 mm)", J["drive_y0"] - (cv[1] + cv[3]), 45)
check("machine on the platform", min(min(m[0] - pl[0], pl[1] - m[1], m[2] - pl[2], pl[3] - m[3]) for m in machine), 0)
print(f"   platform: {pl[1] - pl[0]} x {pl[3] - pl[2]} mm")

print("3. Shaft engagement and loading the cube")
block = 8.5   # depth of the 16.2 mm block inside the cube centre
check("servo shaft inside servo_drive", J["drive_bite"], 20)
bore, slot, top = J["drive_fits"][J["drive_fit"] - 1]
check("servo_drive bore over the shaft", bore - J["shaft_d"], 0.1)
check("servo_drive slot over the key (width)", slot - J["key_w"], 0.1)
check("servo_drive slot over the key (height)", top - (J["key_top"] - J["shaft_d"] / 2), 0.1)
check("M5 x 20 screw thread in the shaft (20 - wall)", 20 - J["wall_t"], 7)
check("room above the M5 head for the cube's own screw (old part: 7.5)", J["wall_end"] - 5 - (half - block), J["blk_hole_l"])
check("M5 x 20 screw shorter than the shaft thread (10 deep)", (20 - J["wall_t"]) - J["shaft_tap"], 0, less=True)
check("NEMA shaft into the D attachment", J["att_outer"] - J["hole_bottom"], 8)
check("bracket slides back (wedge gap) past the cube block", J["wedge_gap"] - block, 2)
check("top plate lift frees the D attachment from the cube", J["lift"] - block, 2)
check("posts still in the top plate sockets when lifted", J["socket_top"] - J["lift"], 6)

print("4. Strength")
# Square neck in torsion, reduced for the 9 mm screw-head hole (a finite-difference solution gives 5.3-5.6 MPa at 4.45 N·m).
a = J["neck_d"]
neck_Z = 0.208 * a ** 3 * (1 - (9 / a) ** 4)      # mm3
for T, what in ((4.45, "peak torque 4.45 N·m"), (2.0, "torque limit 2 N·m")):
    key_p = T / ((7 + 1) / 1000) / (2 * J["key_l"])            # N/mm2: key 2 mm above the shaft
    tau = T * 1000 / neck_Z
    print(f"   {what}: key pressure on the plastic {key_p:4.1f} MPa, neck shear {tau:4.1f} MPa (PAHT-CF ~60+, PETG ~40)")
check("servo_drive key pressure at peak torque", 4.45 / 0.008 / (2 * J["key_l"]), 20, "MPa", less=True)
check("servo_drive neck shear at peak torque", 4450 / neck_Z, 12, "MPa", less=True)
r = J["post_xy"] * math.sqrt(2) / 1000                       # m, post distance from the axis
L = J["post_len"] / 1000
w = J["post_w"] / 1000
I = w ** 4 / 12 - math.pi * 0.0055 ** 4 / 64                 # m^4, with the M5 rod channel
T = 0.59                                                     # 17HE19-2004S holding torque (datasheet), N·m
F = T / (4 * r)
print(f"   top posts at the NEMA's {T} N·m: {F:4.1f} N per post")
for mat, E in (("PLA", 3.5e9), ("PETG", 2.0e9)):
    delta = F * L ** 3 / (12 * E * I)
    twist = math.degrees(delta / r)
    print(f"      {mat:<6} top plate twists {twist:5.3f} deg")
check("top plate twist, PETG posts", twist, 0.2, "deg", less=True)
check("post bending stress at the NEMA's torque", F * L / 2 * (w / 2) / I / 1e6, 10, "MPa", less=True)
# bottom servo: the cube's weight pushes along the shaft; bearing friction taken as 0.2 at 10 mm radius
W = 0.12 * 9.81
check("cube + attachment weight on the bottom servo's shaft (assumed 120 g)", W, AXIAL, "N", less=True)
check("extra friction torque from that weight, share of rated torque", W * 0.2 * 0.010 / 1.27 * 100, 1, "%", less=True)
legF = 4.45 / 3 / ((J["crad_out"] - 4) / 1000)               # sideways force on each of the 3 legs at peak torque
check("cradle leg bending stress at peak torque", legF * J["crad_z"] / (8 * J["crad_leg"] ** 2 / 6), 5, "MPa", less=True)
check("servo flange bolt shear at peak torque (4 x M5 on Ø70)", 4.45 / (4 * 0.035), 500, "N", less=True)

print("5. Fits the printers (Ender-3 V3 220 x 220 x 250, Bambu 256 x 256 x 256)")
for name in ("fit_test", "servo_drive", "servo_drive_fit1", "servo_drive_fit3", "cube_attachment", "servo_bracket", "bracket_stop", "lock_wedge", "motor_cradle", "base_ring",
             "top_post", "top_plate", "control_console", "drive_spacer"):
    v = load_stl(os.path.join(D, "print", name + ".stl"))
    size = v.max(0) - v.min(0)
    ok = size[0] <= 220 and size[1] <= 220 and size[2] <= 250 and abs(v[:, 2].min()) < 0.01
    fails += not ok
    print(f"  {'OK ' if ok else 'BAD'} {name:<16} {size[0]:6.1f} x {size[1]:6.1f} x {size[2]:6.1f} mm   bottom z = {v[:, 2].min():.2f}")

print("\nALL CHECKS PASSED" if fails == 0 else f"\n{fails} CHECK(S) FAILED")
