"""Checks smart_cube.scad: piece overlaps, face turning, and every clearance that depends on bought parts.
Uses the same shapes and numbers as the .scad file (keep the constants below in sync)."""
import math
import numpy as np

# ---- same values as smart_cube.scad ----
S = 100; H = S / 2; a = S / 6; b = 14; c = 9
R0, R1, R2 = 29, 35.5, 42
g = 0.35; centre_lift = 1.0
core_wall = 2.4; boss_r = 3.6; insert_d = 4.0; insert_depth = 6.5
sensor_r = 5.8; sensor_w = 3.2; sensor_l = 4.4; sensor_skin = 1.65; leg_relief = 1.3; leg_slot = 3.5; leg_drop = 0.6; sensor_angles = [-22.5, 112.5]
sensor_grip = 3.98; sensor_depth = 1.6; magnet_grip = 3.9; boss_z = 20.5         # push-fit ribs / pads; the holder cone round each boss starts at boss_z
magnet_d = 4.4; magnet_h = 2.2; magnet_r = 5.8
screw_d = 3.4; bore_d = 8; bore_floor = 33; cap_d = 14; cap_h = 2.5; cap_ledge = 1.0; seat_skin = 0.4
round_sphere = 0.92 * H * math.sqrt(3); round_cyl = 0.97 * H * math.sqrt(2)

# ---- bought parts ----
SCREW_LEN = 20; SCREW_HEAD_H = 3.0; SCREW_HEAD_D = 5.5; WASHER_T = 0.5; WASHER_D = 7.0
INSERT_LEN = 5.7; INSERT_OD = 4.6
SPRING_FREE = (10, 12); SPRING_OD = (6, 7)
MAGNET = (4.0, 2.0)
SENSOR = (4.06, 3.0, 1.52)                    # TO-92UA body
BOARD = (22.52, 18.0, 4.5)                    # ESP32-S3 Super Mini incl. USB-C and components
LIPO = (20, 20, 4.5)                          # 402020 with protection board
CHARGER = (17.5, 12.5, 2.5)                   # mini TP4056 USB-C

ok_all = True


def check(label, value, limit, good_if="min", unit="mm"):
    global ok_all
    ok = value >= limit if good_if == "min" else value <= limit
    ok_all &= ok
    sign = ">=" if good_if == "min" else "<="
    print(f"  {'OK ' if ok else 'BAD'} {label:58s} {value:7.2f} {unit}  (need {sign} {limit})")


# ---------- point-membership versions of the .scad shapes ----------
def cellbox(p, t, k):
    m = np.ones(len(p), bool)
    for i in range(3):
        if t[i] == 1: m &= p[:, i] >= k + g / 2
        elif t[i] == -1: m &= p[:, i] <= -(k + g / 2)
        else: m &= np.abs(p[:, i]) <= k - g / 2
    return m


def shell(r, rin, rout):
    return (r > rin) & (r <= rout)


def outer_shape(p, r):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    return ((np.abs(p) <= H).all(1) & (r <= round_sphere) & (np.hypot(x, y) <= round_cyl)
            & (np.hypot(x, z) <= round_cyl) & (np.hypot(y, z) <= round_cyl))


def piece(p, t):
    r = np.linalg.norm(p, axis=1)
    centre = sum(map(abs, t)) == 1
    rA = R0 + g / 2 + (centre_lift if centre else 0)
    return ((cellbox(p, t, c) & shell(r, rA, R1 - g / 2))
            | (cellbox(p, t, c) & cellbox(p, t, b) & shell(r, R1 - g / 2 - 0.01, R1 + g / 2 + 0.01))
            | (cellbox(p, t, b) & shell(r, R1 + g / 2, R2 - g / 2))
            | (cellbox(p, t, b) & cellbox(p, t, a) & shell(r, R2 - g / 2 - 0.01, R2 + g / 2 + 0.01))
            | (cellbox(p, t, a) & outer_shape(p, r) & (r > R2 + g / 2)))


PIECES = [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if abs(x) + abs(y) + abs(z) >= 1]


def rotz(p, deg):
    t = math.radians(deg)
    cth, sth = math.cos(t), math.sin(t)
    return np.stack([cth * p[:, 0] - sth * p[:, 1], sth * p[:, 0] + cth * p[:, 1], p[:, 2]], 1)


rng = np.random.default_rng(1)
N = 2_000_000
pts = rng.uniform(-H, H, (N, 3))

print("1. Pieces never overlap (cube at rest, 2 million sample points)")
count = np.zeros(N, np.int8)
for t in PIECES:
    count += piece(pts, t)
check("points inside two pieces at once", float((count > 1).sum()), 0, "max", "pts")
check("core fits inside every piece's inner surface (gap)", (R0 + g / 2) - (R0 - g / 2), 0.3)

print("2. U face turns 10°…80° without touching the other 2 layers (same for every face by symmetry)")
moving = [t for t in PIECES if t[2] == 1]
still = [t for t in PIECES if t[2] != 1]
worst = 0
for ang in (10, 22.5, 30, 45, 60, 80):
    back = rotz(pts, -ang)
    mov = np.zeros(N, bool)
    for t in moving: mov |= piece(back, t)
    st = np.zeros(N, bool)
    for t in still: st |= piece(pts, t)
    worst = max(worst, int((mov & st).sum()))
check("points hit while turning", float(worst), 0, "max", "pts")
check("gap between turning layer and the rest (each shell)", g, 0.3)

print("2b. The thinner grooves still hold the pieces")
check("feet thickness (edges under centres, corners under edges)", R1 - R0 - g, 5)
check("cap thickness", R2 - R1 - g, 5)
check("feet hook under the caps by", b - c - g, 4)
def moved(t, d, away=2.0):                       # how many sample points a piece hits when pulled straight out by `away`
    q = pts[piece(pts - away * np.array(d) / np.linalg.norm(d), t)]
    hit = np.zeros(len(q), bool)
    for o in PIECES:
        if o != t: hit |= piece(q, o)
    return hit.sum()
check("edge pulled out 2 mm runs into its neighbours", float(moved((1, 1, 0), (1, 1, 0))), 200, unit="pts")
check("corner pulled out 2 mm runs into its neighbours", float(moved((1, 1, 1), (1, 1, 1))), 200, unit="pts")
def bend(t_mm, pull=40.0, arm=b - c, wide=2 * (c - g / 2)):   # a foot as a short beam, pulled at its tip
    return 6 * pull * arm / (wide * t_mm ** 2)
check("bending stress in a foot at a 40 N pull (weak direction of a print holds ~15)", bend(R1 - R0 - g), 5, "max", "MPa")

print("3. Magnets in the centre (4 x 2 mm)")
check("magnet pocket clears the magnet between the ribs", magnet_d - MAGNET[0], 0.2)
check("ribs squeeze the magnet (total)", MAGNET[0] - magnet_grip, 0.05)
check("ribs squeeze the magnet, not too much", MAGNET[0] - magnet_grip, 0.2, "max")
check("magnet sits flush: pocket depth - thickness", magnet_h - MAGNET[1], 0.1)
check("wall: magnet pocket to screw hole", magnet_r - magnet_d / 2 - screw_d / 2, 1.2)
check("wall: magnet pocket to side of centre foot", (c - g / 2) - (magnet_r + magnet_d / 2), 0.8)
check("wall between neighbouring magnets", magnet_r * math.sqrt(2) - magnet_d, 2.0)

print("4. Hall sensors in the core")
r_out = R0 - g / 2; r_in = r_out - core_wall
zi = math.sqrt(r_in ** 2 - sensor_r ** 2); zo = math.sqrt(r_out ** 2 - sensor_r ** 2)
check("pocket width vs sensor body 3.0 mm", sensor_w - SENSOR[1], 0.2)
check("pocket length vs sensor body 4.06 mm", sensor_l - SENSOR[0], 0.2)
check("pads squeeze the sensor (total)", SENSOR[0] - sensor_grip, 0.05)
check("pads squeeze the sensor, not too much", SENSOR[0] - sensor_grip, 0.2, "max")
check("leg slot vs the 3 legs (3.0 mm)", leg_slot - 3.0, 0.4)
check("leg slot stops the body (total)", SENSOR[0] - leg_slot, 0.4)
# holder walls: the cone must reach down to the open end of the sensor hole
check("holder cone reaches the edge of the hole (outer end of the pads)", (zo - sensor_skin - sensor_depth) - (boss_z + sensor_r + sensor_w / 2 - boss_r - 0.2), 0.05)
check("sensor flush in its hole: hole depth minus body", sensor_depth - SENSOR[2], 0.03)
check("sensor flush in its hole, not deeper than needed", sensor_depth - SENSOR[2], 0.15, "max")
def skin(x, y, z): return r_out - math.sqrt(x * x + y * y + z * z)
check("thinnest wall over the pocket (outer corner)", skin(sensor_r + sensor_w / 2, sensor_l / 2, zo - sensor_skin), 0.8)
check("thinnest wall over the leg relief", skin(sensor_r + sensor_w / 2 + leg_relief, sensor_l / 2, zo - sensor_skin - leg_drop), 0.8)
check("room beside the body to bend the legs down", sensor_w - SENSOR[1] + leg_relief, 1.2)
check("pocket to screw boss (wall)", sensor_r - sensor_w / 2 - boss_r, 0.3)
chord = 2 * sensor_r * math.sin(math.radians(abs(sensor_angles[1] - sensor_angles[0]) / 2))
check("gap between sensors A and B", chord - SENSOR[0], 3.0)
magnet_face = math.sqrt((R0 + g / 2 + centre_lift) ** 2 - magnet_r ** 2) + magnet_h - MAGNET[1]
sensor_gap = magnet_face - (zo - sensor_skin)
check("sensor face to magnet (core wall + air gap)", sensor_gap, 1.5)
check("sensor face to magnet, upper limit for >= 20 mT", sensor_gap, 3.5, "max")

print("5. Screw, spring, washer and heat-set insert (M3 x 20)")
insert_top = r_out
insert_bottom = insert_top - INSERT_LEN
check("insert hole depth vs insert length", insert_depth - INSERT_LEN, 0.5)
check("boss wall around the insert", boss_r - INSERT_OD / 2, 1.0)
check("bore vs spring OD (largest)", bore_d - SPRING_OD[1], 0.5)
check("bore vs washer", bore_d - WASHER_D, 0.5)
cap_bottom = H - cap_h
for L in (7.0, 10.5):                                          # spring working length range (3.5 mm of adjustment)
    head_under = bore_floor + WASHER_T + L
    tip = head_under - SCREW_LEN
    print(f"   spring compressed to {L} mm (free {SPRING_FREE[0]}-{SPRING_FREE[1]} mm):")
    check("   thread engaged in insert (6 threads = 3 mm)", min(insert_top, head_under) - max(tip, insert_bottom), 3.0)
    check("   screw tip stays inside its boss", tip - boss_z, 0)
    check("   head top below the centre cap", cap_bottom - (head_under + SCREW_HEAD_H), 0.3)
cone_d = cap_d + 0.3 - 2 * cap_ledge
check("ledge the cap rests on", (cap_d - cone_d) / 2, 0.8)
check("45 deg cone under the cap ends above the squeezed spring", cap_bottom - (cone_d - bore_d) / 2 - (bore_floor + 10.8), 0.5)
check("centre: plastic under the spring seat", bore_floor - (R0 + g / 2 + centre_lift), 2.5)
check("centre: plastic between a magnet and the spring bore", bore_floor - math.sqrt((R0 + g / 2 + centre_lift) ** 2 - magnet_r ** 2) - magnet_h, 0.8)
check("skin at the spring seat: thin enough to push the screw through", seat_skin, 0.6, "max")

print("6. Electronics in the hollow core (r = %.1f mm, screw bosses from %.1f mm)" % (r_in, boss_z))
def box_fits(dx, dy, z0, z1):
    rmax = math.sqrt((dx / 2) ** 2 + (dy / 2) ** 2 + max(z0 * z0, z1 * z1))
    return rmax, max(dx, dy) / 2
stack = [("LiPo 402020", LIPO, -7.0), ("ESP32-S3 Super Mini", BOARD, -2.0), ("TP4056 mini", CHARGER, 3.0)]
for name, (dx, dy, dz), z0 in stack:
    rmax, half = box_fits(dx, dy, z0, z0 + dz)
    check(f"{name}: furthest corner inside the hollow", r_in - rmax, 1.0)
    check(f"{name}: clear of the side screw bosses", boss_z - half, 0.5)
check("top of stack clear of the top boss", boss_z - (stack[-1][2] + stack[-1][1][2]), 3.0)

print("\nALL CHECKS PASSED" if ok_all else "\nSOME CHECKS FAILED")
