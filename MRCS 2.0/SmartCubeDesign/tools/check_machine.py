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
v = load_stl(os.path.join(D, "view", "v_bracket_top.stl"))
c, n = hole_centre(v, 0, J["bracket_front"], (J["spigot_d"] + 0.4) / 2, (0, Hc))
check(f"L / R bracket spigot hole: offset from the axis ({n} pts)", math.hypot(c[0], c[1] - Hc), 0.05, less=True)
v = load_stl(os.path.join(D, "view", "v_bridge.stl"))
c, n = hole_centre(v, 2, J["top_plate_z"] + J["top_t"], 22.6 / 2, (0, 0))
check(f"top bridge NEMA hole: offset from the axis ({n} pts)", math.hypot(*c), 0.05, less=True)
check("cradle plate underside = bottom servo flange height", abs((Hc - J["servo_face"]) - J["crad_z"]), 0.01, less=True)
check("top bridge upper face = NEMA face height", abs((Hc + J["nema_face"]) - (J["top_plate_z"] + J["top_t"])), 0.01, less=True)

print("2. Clearances")
R_sweep = half * math.sqrt(2)
FLANGE_T = 6.5
AXIAL = 70     # N: usual rating for 60 mm servos; the A6 manual gives no number
check("servo_drive neck inside the middle slice (other layers sweep past)", cube / 6 - J["neck_d"] / 2, 1)
check("servo_drive widens only beyond the layer sweep (radius 39.2)", J["neck_end"] - R_sweep, 1.5)
check("servo_drive end to the servo spigot face", (J["servo_face"] - J["spigot_h"]) - J["drive_end"], 0.5)
check("servo_drive to the bracket plate hole (radial)", (J["spigot_d"] + 0.4) / 2 - J["drive_od"] / 2, 5)
check("cradle plate to side bracket plates", J["bracket_front"] - J["crad_out"] * math.sqrt(2), 5)
check("cradle plate below the side servo_drive parts", (Hc - J["drive_od"] / 2) - J["crad_top"], 5)
check("cradle plate below the turning layers (radius 39.2)", (Hc - R_sweep) - J["crad_top"], 5)
check("cradle feet to the side bracket plates (corner of a foot)", J["bracket_front"] - (J["crad_foot"] + J["crad_leg"] / 2) / math.sqrt(2), 3)
check("bottom servo body between the cradle legs (each side)", (J["crad_out"] - 8) - J["servo_sq"] / 2, 0.3)
check("bottom servo off the wood", J["crad_z"] - (J["servo_len"] - J["spigot_h"]), 1)
check("cable gap between two brackets' feet, beside the bottom servo", (J["bracket_front"] - J["wing"]) * math.sqrt(2), 15)
ring = load_stl(os.path.join(D, "view", "v_ring.stl"))
ang = math.radians(J["crad_turn"] + 180)                      # direction the bottom servo's plugs face
out, side = ring[:, 0] * math.cos(ang) + ring[:, 1] * math.sin(ang), -ring[:, 0] * math.sin(ang) + ring[:, 1] * math.cos(ang)
body = np.maximum(np.abs(ring[:, 0]), np.abs(ring[:, 1])) <= J["base_half"]
check("base ring to the encoder plug (its edge ~35 mm off-centre, from photos)", np.abs(side[(out > 0) & body]).min() - 35, 4)
check("base ring corners: none past the 45 deg line between two feet", (np.abs(ring[:, 0]) + np.abs(ring[:, 1])).max() - (J["base_half"] + J["wing"]), 0.02, less=True)
check("top bridge above the turning layers", J["top_plate_z"] - (Hc + R_sweep), 5)
check("bridge cheeks to the turning layers (sideways)", J["bridge_in"] - R_sweep, 5)
check("bridge cheeks above the side motor's flange", J["bridge_low"] - (Hc + J["servo_sq"] / 2), 0.8)
check("bridge side bars to the F / B bracket plates", J["bracket_front"] - J["bracket_w"] / 2, 5)
check("bridge screws to the edge of the bracket plate", min(J["bracket_top"] - J["clamp_z"], J["bracket_w"] / 2 - J["clamp_y"]) - 2.75, 4)
check("top bridge above the D attachment block", J["top_plate_z"] - (Hc + J["att_outer"]), 5)
check("length of the side servo body resting on the block", J["foot_rear"] - J["saddle_x0"], 45)
check("weight of the servo sits over the block (centre of its body to the block's end)", J["foot_rear"] - (J["servo_face"] + (J["servo_len"] - 3) / 2), 5)
check("lower flange bolt heads beside the block, not over it", (35 * math.sqrt(0.5) - 4.25) - J["block_w"] / 2, 0.3)
check("foot screw holes to the block (screwdriver room)", J["foot_hole_y"] - J["block_w"] / 2, 10)
check("foot screw holes to the edge of the foot", J["wing2"] - J["foot_hole_y"] - 2.75, 5)
check("wide feet of neighbouring brackets apart", (J["servo_face"] + J["wing2"] - J["wing"] - J["wing2"]) * math.sqrt(2), 15)
gap = (Hc - J["servo_sq"] / 2) - J["saddle_top"]
check("saddle under the side servo body (pad gap, min)", gap, 0.2)
check("saddle under the side servo body (pad gap, max)", gap, 1.0, less=True)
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
                rot((J["servo_face"], J["servo_face"] + J["servo_len"], -J["servo_sq"] / 2, J["servo_sq"] / 2), yaw)]
machine.append((-J["base_half"] - 10, J["base_half"] + 10, -J["base_half"] - 10, J["base_half"] + 10))
cv, tb, bb = J["conv"], J["tb6600"], J["bboard"]
x0d = J["drive_x0"] - 20
servo_z = Hc - J["servo_sq"] / 2                              # low boxes may reach under the side motors
feet, low = machine[0:8:2], ("power box", "breadboard", "control console")
def turned(b):   # the console area is laid out facing the user, then turned to the left edge
    return rot(b, J["con_turn"])
boxes = {
    "power box": (cv[0], cv[0] + cv[2], cv[1], cv[1] + cv[3]),
    "drives": (x0d, J["drive_x0"] + 4 * J["pitch"] + 20, J["drive_y0"], J["drive_y0"] + J["drive_d"]),
    "breadboard": turned((bb[0], bb[0] + bb[2], bb[1], bb[1] + bb[3])),
    "control console": turned((J["console_xy"][0], J["console_xy"][0] + J["con_w"], J["console_xy"][1], J["console_xy"][1] + J["con_run"])),
}
def gap2d(a, b):
    dx = max(b[0] - a[1], a[0] - b[1]); dy = max(b[2] - a[3], a[2] - b[3])
    return max(dx, dy)
pl = J["plat"]
for name, b in boxes.items():
    check(f"{name}: clear of the machine", min(gap2d(b, m) for m in (feet if name in low else machine)), 0.5 if name in low[1:] else 1)   # the console is made to fit between two feet
    check(f"{name}: on the platform", min(b[0] - pl[0], pl[1] - b[1], b[2] - pl[2], pl[3] - b[3]), 0)
names = list(boxes)
check("electronics boxes clear of each other", min(gap2d(boxes[a], boxes[b]) for i, a in enumerate(names) for b in names[i + 1:] if {a, b} != {"breadboard", "control console"}), 2)
check("control console to the breadboard", gap2d(boxes["control console"], boxes["breadboard"]), 0.5)
check("cable room in front of the drives, power box wall (plugs ~40 mm)", J["drive_y0"] - (cv[1] + cv[3] - 14), 38)   # the network sockets are above the box anyway
check("power box in the measured 130 x 220 space: width left", J["room"][0] - cv[2], 5)
check("power box in the measured 130 x 220 space: depth left", J["room"][1] - cv[3], 15)
check("low boxes (90 mm with the switch) under the side motors", servo_z - 90, 20)
# loading the cube slides the L bracket's foot 13 mm out: it must still miss the power box
bx, by = cv[0] + cv[2] / 2, cv[1] + cv[2] / 2                # transformer centre
slid = J["foot_rear"] + J["wedge_gap"]
check("L bracket slid back 13 mm: gap to the power box", bx - (J["pw_y"] + J["pw_t"]) - slid, 2)
rr = J["tr_r"] + J["tr_wall"]
check("L bracket slid back 13 mm: gap to the round holder", bx - math.sqrt(rr ** 2 - (by + J["wing2"]) ** 2) - slid, 2)
check("bracket feet and base on the platform", min(min(m[0] - pl[0], pl[1] - m[1], m[2] - pl[2], pl[3] - m[3]) for m in feet + machine[-1:]), 0)   # the front motor body itself hangs 1 mm past the edge, 135 mm up
print(f"   platform: {pl[1] - pl[0]} x {pl[3] - pl[2]} mm")

print("3. Shaft engagement and loading the cube")
block = 8.5   # depth of the 16.2 mm block inside the cube centre
check("servo shaft inside servo_drive", J["drive_bite"], 20)
bore, slot, top = J["drive_final"]
check("servo_drive bore over the shaft", bore - J["shaft_d"], 0.1)
check("servo_drive slot over the key (width)", slot - J["key_w"], 0.1)
check("servo_drive slot over the key (height)", top - (J["key_top"] - J["shaft_d"] / 2), 0.1)
check("M5 x 20 screw thread in the shaft (20 - wall)", 20 - J["wall_t"], 7)
check("room above the M5 head for the cube's own screw (old part: 7.5)", J["wall_end"] - 5 - (half - block), J["blk_hole_l"])
check("M5 x 20 screw shorter than the shaft thread (10 deep)", (20 - J["wall_t"]) - J["shaft_tap"], 0, less=True)
check("NEMA shaft into the D attachment", J["att_outer"] - J["hole_bottom"], 8)
check("bracket slides back (wedge gap) past the cube block", J["wedge_gap"] - block, 2)

v = load_stl(os.path.join(D, "print", "cube_fit_test.stl"))
test = v[(np.abs(v[:, 1] - 26) < 9) & (v[:, 2] > 6.5)]        # the 2-dot test piece, which fitted best
v = load_stl(os.path.join(D, "view", "v_drive.stl"))
part = v[v[:, 2] < half + 0.51]
check("servo_drive cube end as wide as the 2-dot test piece", abs(np.ptp(part[:, 0]) - np.ptp(test[:, 0])), 0.01, less=True)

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
# NEMA bridge: crossbar taken as 6 mm thick all the way, resting loosely on the two brackets (worst case), PETG 2 GPa
span, bw, bt = 2 * J["bracket_front"], J["bridge_w"], J["top_t"]
F = 0.45 * 9.81                                              # NEMA + attachment, N
check("bridge sag under the NEMA", F * span ** 3 / (48 * 2000 * bw * bt ** 3 / 12), 0.3, less=True)
check("bridge bending stress under the NEMA", F * span / 4 / (bw * bt ** 2 / 6), 5, "MPa", less=True)
T = 0.59                                                     # 17HE19-2004S holding torque (datasheet), N·m
arm = J["bracket_front"] + 5
F = T * 1000 / (2 * arm)
delta = F * arm ** 3 / (3 * 2000 * bt * bw ** 3 / 12)
print(f"   bridge at the NEMA's {T} N·m: {F:4.1f} N sideways on each bracket")
check("NEMA twist from the crossbar bending", math.degrees(delta / arm), 0.2, "deg", less=True)
check("M5 x 25 through the bridge clamp: thread past the nut", 25 - (J["bridge_out"] - J["bridge_in"] - 4.5) - 4, 0.5)
# bottom servo: the cube's weight pushes along the shaft; bearing friction taken as 0.2 at 10 mm radius
W = 0.12 * 9.81
check("cube + attachment weight on the bottom servo's shaft (assumed 120 g)", W, AXIAL, "N", less=True)
check("extra friction torque from that weight, share of rated torque", W * 0.2 * 0.010 / 1.27 * 100, 1, "%", less=True)
legF = 4.45 / 3 / ((J["crad_out"] - 4) / 1000)               # sideways force on each of the 3 legs at peak torque
check("cradle leg bending stress at peak torque", legF * J["crad_z"] / (8 * J["crad_leg"] ** 2 / 6), 5, "MPa", less=True)
check("servo flange bolt shear at peak torque (4 x M5 on Ø70)", 4.45 / (4 * 0.035), 500, "N", less=True)

print("4b. Power box (local: transformer centre at 0, box on +x)")
px, pmid = J["pw_x"], J["pw_mid"]
v = load_stl(os.path.join(D, "view", "v_power_box.stl"))
size = v.max(0) - v.min(0)
check("viewer footprint matches the printed part", max(abs(size[1] - cv[2]), abs(size[0] - cv[3])), 0.2, less=True)
c, n = hole_centre(v, 2, 0, 4.5, (0, 0))
check(f"middle bolt hole on the transformer's axis ({n} pts)", math.hypot(*c), 0.05, less=True)
check("transformer to its round wall (radial)", J["tr_r"] - J["tr_od"] / 2, 0.5)
check("transformer hole (48 mm) round the 9 mm bolt hole", J["tr_od"] / 2 - J["tr_ring"] - 4.5, 10)
tab = 11                                                     # solder tabs of breaker and plug, estimated from the photos
sw_low, brk_low, plug_back = J["pw_z"] + J["pw_lid"] - 28.43, J["pw_z"] + 1 - 22.7 - tab, -J["pw_y"] - J["plug_in"] + 18.83 - J["plug_flange"][2] + tab
check("room under the switch tabs for wires", sw_low - J["pw_floor"], 25)
check("room under the breaker tabs for wires", brk_low - J["pw_floor"], 25)
check("plug tabs to the switch body", J["sw_y"] - 25.88 / 2 - plug_back, 6)
check("switch rim to the breaker nut (18 mm)", (J["brk_x"] - 9) - (J["sw_x"] + 25.29 / 2), 4)
check("breaker body (13 mm) to the switch body", (J["brk_x"] - 13.05 / 2) - (J["sw_x"] + 21.43 / 2), 5)
of = J["out_face"]
check("outlet frame to the switch rim", (J["out_y"] - of[1] / 2 - 2.8) - (J["sw_y"] + 31.06 / 2), 3)
check("outlet frame inside the lid's end", (J["pw_y"] + J["pw_t"]) - (J["out_y"] + of[1] / 2 + 2.8), 2)
check("outlet body slides through the lid", min(J["out_hole"][0] - 23.31, J["out_hole"][1] - 21.31), 0.4)
check("outlet rim rests on the lid (each side)", min(of[0] - J["out_hole"][0], of[1] - J["out_hole"][1]) / 2, 1)
check("outlet frame leans over the rim (each side, if its bevel is as in the photos)", J["out_ft"] * 0.45 - 0.3, 0.6)
check("charger (up to 30 mm wide) to the frame's screw heads", J["out_scr"] - 4 - 15, 1)
check("room under the outlet's tabs for wires", J["pw_z"] + J["pw_lid"] - 20.8 - 11 - J["pw_floor"], 35)
check("charger to the L motor", (cv[0] + cv[2] / 2 - J["out_y"] - 18) - (J["servo_face"] + J["servo_len"]), 5)
tip = 20 - J["pw_lid"]                                        # M4 x 20 lid screw: how far below the lid it ends
nut_low = J["pw_nut_z"] + J["nut4"][1]
check("lid screws (M4 x 20): thread past the nut", tip - nut_low, 1)
check("lid screws (M4 x 20) end above the bottom of their holes", 22 - tip, 0.5)
check("lid nut slot: plastic beside the nut", (J["pw_post"] - J["nut4"][0]) / 2, 1.2)
check("lid nut slot: plastic above the nut", J["pw_nut_z"], 6)
grip = -J["pw_y"] + J["pw_post"] - J["door_nut"] - J["door_y"]
check("door screws (M3 x 20): thread past the nut", 20 - grip - 2.4, 0.5)
check("door screws (M3 x 20): what sticks out inside the box", 20 - grip - J["door_nut"], 6, less=True)
check("outlet frame screws (M3 x 20): thread past the nut", 20 - J["out_ft"] - J["pw_lid"] - 10 - 2.4, 0.5)
check("space under all the tabs for 6 lever nuts + wires", (px[1] - px[0] - 6) * 2 * J["pw_y"] * (brk_low - J["pw_floor"]) / 1000, 150, "cm3")
check("breaker body (13 mm) to the side wall", px[1] - J["pw_t"] - J["brk_x"] - 13.05 / 2, 4)
check("switch rim covers its hole: long side", (31.06 - J["sw_hole"][1]) / 2, 1)
check("switch rim covers its hole: short side", (25.29 - J["sw_hole"][0]) / 2, 1)
check("switch body slides in", min(J["sw_hole"][1] - 25.88, J["sw_hole"][0] - 21.43), 0.4)
check("breaker neck (10 mm) slides in", J["brk_d"] - 10, 0.3)
check("breaker neck (about 9 mm long): thread left for the 4 mm nut", 9 - (J["pw_lid"] - 1), 4.5)
check("lid traps the plug flange (gap above it)", J["pw_z"] - J["plug_z"] - J["plug_flange"][1], 0.8, less=True)

print("4c. Control console over the TB6600")
kx, ky = J["console_xy"]
tilt = math.radians(J["con_tilt"])
check("console width inside the measured 99.23", J["con_gap"][0] - J["con_w"], 1)
check("console depth inside the measured 104.33", J["con_gap"][1] - J["con_run"], 0.8)
check("driver's flange touches the pillar (offset)", abs(kx + J["con_w"] - J["con_pillar"] - (tb[0] + tb[2])), 0.01, less=True)
check("driver behind the front wall", J["tb_y"] - J["con_t"] - 1, 1)
check("driver ends before the console's back edge", J["con_run"] - J["tb_y"] - J["tb_len"], 0.5)
check("terminals (driver 71 wide) to the left wall: room for the wires to bend", tb[0] - kx - J["con_t"], 5)
low = J["con_h0"] + (J["joy_v"] - 13) * math.sin(tilt) - (J["con_t"] + J["joy_standoff"] + 1.6 + 2) * math.cos(tilt)
check("joystick board above the driver (28 high)", low - tb[4], 3)
check("LCD board (80 wide) inside the walls", min(J["lcd_u"] - 40 - J["con_t"], J["con_w"] - J["con_t"] - J["lcd_u"] - 40), 0.5)
check("LCD board to the joystick board along the panel", J["lcd_v"] - 18 - J["joy_v"] - 13, 5)

board = 1.6                                                  # circuit board thickness
check("LCD screws (M2.5 x 12): thread past the nut", 12 - J["con_t"] - J["lcd_standoff"] - board - 2, 0.5)
check("joystick screws (M2.5 x 16): thread past the nut", 16 - J["con_t"] - J["joy_standoff"] - board - 2, 0.5)
check("joystick screw tips above the driver (28 high)", J["con_h0"] + (J["joy_v"] - 10) * math.sin(tilt) - 16 * math.cos(tilt) - tb[4], 3)
for fl in (1.0, 2.5):                                        # the TB6600 flange's thickness isn't measured
    check(f"driver screws (M3 x 16), flange {fl} mm: thread past the nut", 16 - fl - (J["con_pillar"] - J["tb_nut"]) - 2.4, 0.5)
    check(f"driver screws (M3 x 16), flange {fl} mm: tip stays inside the pillar", J["con_pillar"] - (16 - fl), 0.5)

print("5. Fits the printers (Ender-3 V3 220 x 220 x 250, Bambu 256 x 256 x 256)")
for name in ("fit_test", "cube_fit_test", "top_fit_test", "servo_drive", "cube_attachment", "servo_bracket", "servo_bracket_top", "bracket_stop", "lock_wedge", "motor_cradle", "base_ring",
             "top_bridge", "control_console", "power_box", "power_lid", "power_door", "outlet_frame"):
    v = load_stl(os.path.join(D, "print", name + ".stl"))
    size = v.max(0) - v.min(0)
    ok = size[0] <= 220 and size[1] <= 220 and size[2] <= 250 and abs(v[:, 2].min()) < 0.01
    fails += not ok
    print(f"  {'OK ' if ok else 'BAD'} {name:<16} {size[0]:6.1f} x {size[1]:6.1f} x {size[2]:6.1f} mm   bottom z = {v[:, 2].min():.2f}")

print("\nALL CHECKS PASSED" if fails == 0 else f"\n{fails} CHECK(S) FAILED")
