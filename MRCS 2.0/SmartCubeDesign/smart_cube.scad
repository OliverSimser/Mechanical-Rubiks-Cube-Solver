// DIY smart cube – printable 3x3 with a hollow electronics core.
// Open in OpenSCAD (free, openscad.org), set `part` below, press F6 (Render), then File > Export > STL.
//
// Mechanism: three nested layers around the core (A: feet, B: centre "caps", C: outer bodies).
// Each layer is cut by its own set of planes (c < b < a), so edges' feet sit under the centres
// and corners' feet sit under the edges -> pieces are trapped but every face can turn.
// Centres hold 4 magnets (N S N S); the core holds 2 Hall sensors under each centre.

part = "assembly";   // assembly | core_half_a | core_half_b | centre | centre_cap | edge | corner | tile
                      // one-side sensor test: test_base (replaces the core and the 2 lower layers)
                      // in place, for the viewer: core_full | centre_raw | edge_raw | corner_raw

// ---------- main sizes (mm) ----------
S  = 100;      // cube size (normal cube is 57; this is ~1.75x)
H  = S / 2;
a  = S / 6;    // outer layer cut
b  = 14;       // cap layer cut
c  = 9;        // foot layer cut
// The core is as big as the screws allow: along each axis the M3 x 20, spring and magnets fill everything from the core to the cap.
// The feet and caps are 6.5 mm thick each (they were 12 and 8 with a 20 mm core); how far they hook under each other (b - c) is unchanged.
R0 = 29;       // core radius
R1 = 35.5;     // feet / caps boundary
R2 = 42;       // caps / outer boundary
g  = 0.35;     // clearance between pieces (raise to 0.4–0.5 if it turns too tight)
centre_lift = 1.0;   // centres float above the core so spring tension goes through the edges

// ---------- core / electronics ----------
core_wall    = 2.4;
boss_r       = 3.6;   // screw boss inside the core
boss_z       = 20.5;  // the bosses start this far from the middle of the cube; an M3 x 20 never sticks out of them
insert_d     = 4.0;   // hole for M3 heat-set insert (check your insert's datasheet)
insert_depth = 6.5;
sensor_r     = 5.8;   // Hall sensors: distance from the axis (same as magnet_r)
sensor_w     = 3.2;   // pocket for a TO-92 "UA" Hall sensor (e.g. US1881): 4.06 x 3.0 x 1.52 mm body,
sensor_l     = 4.4;   // lying flat with its marked face up towards the magnets; legs bend down into the core
sensor_skin  = 1.65;  // core wall over the middle of the pocket; the round core thins it to 0.8 mm at the outer corners
leg_relief   = 1.3;   // extra pocket width on the outer side, below the body, where the legs bend down
leg_drop     = 0.6;   // the relief starts this far below the sensor's marked face
leg_slot     = 3.5;   // width of that relief: wider than the 3 legs (3.0 mm), narrower than the body
sensor_grip  = 3.98;  // between the pads at the ends of the 4.06 mm wide body (tested: slides on and stays; a drop of glue locks it)
sensor_depth = 1.6;   // depth of the hole: the 1.52 mm thick body sits flush, so it is easy to press in and glue
sensor_angles = [-22.5, 112.5];   // A and B: 135 deg apart = electrically 45 deg (B reads inverted), leaves room for TO-92

// ---------- centre ----------
magnet_d   = 4.4;     // pocket for 4 x 2 mm disc magnets; only the ribs touch the magnet
magnet_grip = 3.9;    // circle between the 4 ribs: the magnet is pushed in and stays (tested: 3.9 holds for good)
magnet_h   = 2.2;     // magnet thickness + 0.2 so the magnet sits flush with the underside
magnet_r   = 5.8;     // keeps a 0.9 mm wall to the side of the centre's foot and 2 mm to the screw hole
screw_d    = 3.4;     // M3 clearance
bore_d     = 8;       // spring + screw head
bore_floor = 33;      // spring seat: with M3 x 20 the spring works between 7 and 10.5 mm long
cap_d      = 14;
cap_h      = 2.5;
cap_ledge  = 1.0;     // flat ring the cap rests on; below it the hole narrows at 45 deg, so it prints without supports
seat_skin  = 0.4;     // thin skin that closes the screw hole at the spring seat so the seat prints flat; push the screw through it once

tile_th = 1.2;

$fn = 96;
BIG = 500;
round_sphere = 0.92 * H * sqrt(3);
round_cyl    = 0.97 * H * sqrt(2);

// rotations that take +Z to each of the 6 axes
axes = [[0,0,0], [180,0,0], [0,90,0], [0,-90,0], [-90,0,0], [90,0,0]];

// ---------- building blocks ----------
function lo(ti, k) = ti == 1 ? k + g/2 : (ti == -1 ? -BIG : -(k - g/2));
function hi(ti, k) = ti == 1 ? BIG : (ti == -1 ? -(k + g/2) : k - g/2);

module cellbox(t, k) {
    l = [lo(t[0], k), lo(t[1], k), lo(t[2], k)];
    u = [hi(t[0], k), hi(t[1], k), hi(t[2], k)];
    translate(l) cube(u - l);
}

module shell(r_in, r_out) {
    difference() { sphere(r_out); if (r_in > 0) sphere(r_in); }
}

module outer_shape() {
    intersection() {
        cube(S, center = true);
        sphere(round_sphere);
        cylinder(r = round_cyl, h = S + 2, center = true);
        rotate([90,0,0]) cylinder(r = round_cyl, h = S + 2, center = true);
        rotate([0,90,0]) cylinder(r = round_cyl, h = S + 2, center = true);
    }
}

// t = which cubie: each entry -1, 0 or 1 (e.g. [1,1,0] = an edge)
module piece_raw(t) {
    is_centre = abs(t[0]) + abs(t[1]) + abs(t[2]) == 1;
    rA = R0 + g/2 + (is_centre ? centre_lift : 0);
    union() {
        intersection() { cellbox(t, c); shell(rA, R1 - g/2); }                                  // A: feet
        intersection() { cellbox(t, c); cellbox(t, b); shell(R1 - g/2 - 0.01, R1 + g/2 + 0.01); }
        intersection() { cellbox(t, b); shell(R1 + g/2, R2 - g/2); }                             // B: caps / necks
        intersection() { cellbox(t, b); cellbox(t, a); shell(R2 - g/2 - 0.01, R2 + g/2 + 0.01); }
        intersection() { cellbox(t, a); difference() { outer_shape(); sphere(R2 + g/2); } }      // C: outer body
    }
}

// ---------- push-fit holders ----------
// Hole for one magnet: opening at z = 0, bottom at z = magnet_h. 4 ribs grip it; the first 0.6 mm is rib-free so it starts straight.
module magnet_pocket(grip) {
    difference() {
        translate([0, 0, -1]) cylinder(d = magnet_d, h = magnet_h + 1);
        for (a = [45:90:315]) rotate(a) translate([grip/2, -0.4, 0.6]) cube([2, 0.8, magnet_h]);
    }
}
// Hole for one Hall sensor: its marked face goes against z = 0, the body hangs down, legs towards +x.
// The two ends are flat pads that squeeze the 4.06 mm wide body; their edge is bevelled so it starts easily. The leg slot is
// narrower than the body, so the sensor can't slide towards it or go in the wrong way round.
module sensor_pocket(grip) {
    difference() {
        translate([-sensor_w/2, -sensor_l/2, -sensor_depth - 0.01]) cube([sensor_w, sensor_l, sensor_depth + 0.01]);
        for (s = [0, 1]) mirror([0, s, 0]) translate([-1.1, 0, 0]) rotate([90, 0, 90]) linear_extrude(1.1 + sensor_w/2 + 0.01)
            polygon([[grip/2, 1], [grip/2, -sensor_depth + 0.35], [sensor_l/2 + 0.02, -sensor_depth], [sensor_l/2 + 1, -sensor_depth], [sensor_l/2 + 1, 1]]);
    }
    translate([0, -leg_slot/2, -sensor_depth - 0.01]) cube([sensor_w/2 + leg_relief, leg_slot, sensor_depth - leg_drop + 0.01]);   // legs bend down here
}
// Try-out block: one sensor hole exactly like the ones in the core.
module holder_test() {
    difference() {
        translate([-6, -6, 0]) cube([12, 12, 4]);
        translate([0, 0, 4 - sensor_depth]) mirror([0, 0, 1]) sensor_pocket(sensor_grip);
    }
}

// ---------- parts ----------
module centre() {   // built on +Z
    zb = sqrt(pow(R0 + g/2 + centre_lift, 2) - magnet_r * magnet_r);   // underside of the plug at the magnets
    difference() {
        piece_raw([0,0,1]);
        cylinder(d = screw_d, h = bore_floor - seat_skin);
        translate([0,0,bore_floor]) cylinder(d = bore_d, h = BIG);
        cone_d = cap_d + 0.3 - 2 * cap_ledge;
        translate([0,0,H - cap_h - (cone_d - bore_d)/2]) cylinder(d1 = bore_d, d2 = cone_d, h = (cone_d - bore_d)/2 + 0.01);
        translate([0,0,H - cap_h]) cylinder(d = cap_d + 0.3, h = 10);
        // 4 magnet pockets, open towards the core. Insert them N, S, N, S going round.
        for (k = [0:3]) rotate([0,0,90*k]) translate([magnet_r, 0, zb]) magnet_pocket(magnet_grip);
    }
}

module centre_cap() {
    difference() {
        cylinder(d = cap_d, h = cap_h);
        translate([cap_d/2 - 1, -1, cap_h - 0.8]) cube([2, 2, 1]);   // pry notch
    }
}

module core_full(axes = axes) {
    r_out = R0 - g/2;
    r_in  = r_out - core_wall;
    zi = sqrt(r_in * r_in - sensor_r * sensor_r);
    zo = sqrt(r_out * r_out - sensor_r * sensor_r);
    difference() {
        intersection() {
            sphere(r_out);
            union() {
                shell(r_in, r_out);
                for (r = axes) rotate(r) translate([0,0,boss_z]) {
                    cylinder(r = boss_r, h = R0);
                    cylinder(r1 = boss_r + 0.2, r2 = boss_r + 8.2, h = 8);   // solid cone round the boss: walls for the sensor holders
                }
            }
        }
        for (r = axes) rotate(r) {
            translate([0,0,r_out - insert_depth]) cylinder(d = insert_d, h = 10);   // heat-set insert
            translate([0,0,boss_z - 1]) cylinder(d = screw_d, h = R0);              // room for the screw tip below the insert, open to the inside
            // 2 Hall sensor pockets, each 22.5 deg from a magnet at rest, sensor_skin of wall left towards the centre.
            // Legs point away from the screw and bend down through the relief.
            for (s = sensor_angles) rotate([0,0,s]) {
                translate([sensor_r, 0, zo - sensor_skin]) {
                    sensor_pocket(sensor_grip);
                    translate([boss_r + 0.1 - sensor_r, -3.2, -7]) cube([sensor_r - boss_r + sensor_w/2 + leg_relief + 0.4, 6.4, 7 - sensor_depth]);   // flat, open space round the hole
                }
            }
        }
    }
}

// split along the plane x+y+z=0 so no screw boss is cut in half
module halfspace() { rotate(a = 54.7356, v = [-1,1,0]) translate([-BIG/2, -BIG/2, 0]) cube(BIG); }
module core_half_a() { rotate(a = -54.7356, v = [-1,1,0]) intersection() { core_full(); halfspace(); } }
module core_half_b() { rotate([180,0,0]) rotate(a = -54.7356, v = [-1,1,0]) difference() { core_full(); halfspace(); } }

// One-side test: the +Z part of the core (same boss, insert and sensor pockets) on a fixed block shaped like the
// two lower layers, so 1 centre + 4 edges + 4 corners turn on it like the U side. Open underneath for wiring.
// The block goes base_drop lower than the core's middle. There is no battery in the test, so the ESP32-S3 Super Mini
// sits in a bay on the -X side (taped to the bay's ceiling, USB-C facing out) and is powered through a USB-C opening.
base_drop = 10;
bay_w     = 20;    // Super Mini is 22.5 x 18 mm
bay_end   = 44;    // the board's USB end stops here; the outer wall is H - bay_end thick
usb_w     = 14;    // room for the plastic body of a USB-C plug
module base_wiring() {
    translate([0, -5, -base_drop - 1]) cube([BIG, 10, base_drop + 5]);                      // wire channel, +X side
    translate([-bay_end, -bay_w/2, -base_drop - 1]) cube([bay_end - 10, bay_w, base_drop + 1]);   // board bay, -X side
    translate([-BIG, -usb_w/2, -base_drop - 1]) cube([BIG - 40, usb_w, base_drop + 2]);     // USB-C plug opening
}
module test_base() {
    module above(z) { translate([0, 0, z]) translate([-BIG/2, -BIG/2, 0]) cube(BIG); }
    module below(z) { translate([0, 0, z - BIG]) cylinder(r = BIG, h = BIG); }
    difference() {
        intersection() {
            outer_shape();
            above(-base_drop);
            union() {
                below(c - g/2);
                difference() { below(b - g/2); sphere(R1 + g/2); }
                difference() { below(a - g/2); sphere(R2 + g/2); }
            }
        }
        sphere(R0 - g/2 - core_wall);
        translate([0, 0, -base_drop - 1]) cylinder(r = R0 - g/2 - core_wall, h = base_drop + 1);
        base_wiring();
        for (i = [0, 1], n = [0:i]) rotate([0, 0, sensor_angles[1 - i] + 8 * (n - i/2)])   // underneath: 1 dot = A, 2 dots = B
            translate([22, 0, -base_drop - 1]) cylinder(d = 2, h = 2.5);
    }
    difference() {
        intersection() { core_full([axes[0]]); above(0); }
        base_wiring();
    }
    difference() {   // pillar under the screw boss
        translate([0, 0, -base_drop]) cylinder(r = boss_r, h = base_drop + boss_z + 0.01);
        translate([0, 0, boss_z - 1]) cylinder(d = screw_d, h = 5);
    }
}
module test_base_print() { translate([0, 0, base_drop]) test_base(); }

module tile() {
    s = S/3 - 2;
    linear_extrude(tile_th) offset(r = 2) square(s - 4, center = true);
}

// print orientations: an outer face on the bed
module edge_print()   { translate([0,0,H]) rotate([0,90,0]) piece_raw([1,1,0]); }
module corner_print() { translate([0,0,H]) rotate([0,90,0]) piece_raw([1,1,1]); }
module centre_print() { translate([0,0,H]) rotate([180,0,0]) centre(); }

module assembly() {
    color("dimgray") core_full();
    for (t = [for (x = [-1:1], y = [-1:1], z = [-1:1]) if (abs(x)+abs(y)+abs(z) > 1) [x,y,z]])
        color(abs(t[0])+abs(t[1])+abs(t[2]) == 2 ? "lightgray" : "silver") piece_raw(t);
    for (r = axes) rotate(r) color("white") centre();
}

if (part == "assembly")    assembly();
if (part == "core_half_a") core_half_a();
if (part == "core_half_b") core_half_b();
if (part == "centre")      centre_print();
if (part == "centre_cap")  centre_cap();
if (part == "edge")        edge_print();
if (part == "corner")      corner_print();
if (part == "tile")        tile();
if (part == "holder_test") holder_test();
if (part == "test_base")   test_base_print();
if (part == "core_full")   core_full();
if (part == "centre_raw")  centre();
if (part == "edge_raw")    piece_raw([1,1,0]);
if (part == "corner_raw")  piece_raw([1,1,1]);
