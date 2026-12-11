// DIY smart cube – printable 3x3 with a hollow electronics core.
// Open in OpenSCAD (free, openscad.org), set `part` below, press F6 (Render), then File > Export > STL.
//
// Mechanism: three nested layers around the core (A: feet, B: centre "caps", C: outer bodies).
// Each layer is cut by its own set of planes (c < b < a), so edges' feet sit under the centres
// and corners' feet sit under the edges -> pieces are trapped but every face can turn.
// Centres hold 4 magnets (N S N S); the core holds 2 Hall sensors under each centre.

part = "assembly";   // assembly | core_half_a | core_half_b | centre | centre_cap | edge | corner | tile
                      // in place, for the viewer: core_full | centre_raw | edge_raw | corner_raw

// ---------- main sizes (mm) ----------
S  = 100;      // cube size (normal cube is 57; this is ~1.75x)
H  = S / 2;
a  = S / 6;    // outer layer cut
b  = 14;       // cap layer cut
c  = 9;        // foot layer cut
R0 = 20;       // core radius
R1 = 32;       // feet / caps boundary
R2 = 40;       // caps / outer boundary
g  = 0.35;     // clearance between pieces (raise to 0.4–0.5 if it turns too tight)
centre_lift = 1.0;   // centres float above the core so spring tension goes through the edges

// ---------- core / electronics ----------
core_wall    = 2.4;
boss_r       = 3.6;   // screw boss inside the core
insert_d     = 4.0;   // hole for M3 heat-set insert (check your insert's datasheet)
insert_depth = 6.5;
sensor_r     = 5.8;   // Hall sensors: distance from the axis (same as magnet_r)
sensor_w     = 3.4;   // pocket for a TO-92 "UA" Hall sensor (e.g. US1881): 4.06 x 3.0 x 1.52 mm body,
sensor_l     = 4.4;   // lying flat with its marked face up towards the magnets; legs bend down into the core
sensor_angles = [-22.5, 112.5];   // A and B: 135 deg apart = electrically 45 deg (B reads inverted), leaves room for TO-92

// ---------- centre ----------
magnet_d   = 4.2;     // 4 x 2 mm disc magnets (3.2 for 3 x 2 mm)
magnet_h   = 2.2;     // magnet thickness + 0.2 so the magnet sits flush with the underside
magnet_r   = 5.8;     // keeps a 0.9 mm wall to the side of the centre's foot and 2 mm to the screw hole
screw_d    = 3.4;     // M3 clearance
bore_d     = 8;       // spring + screw head
bore_floor = 30.5;    // spring seat: with M3 x 25 the spring works between 7 and 10.8 mm long
cap_d      = 14;
cap_h      = 2.5;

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

// ---------- parts ----------
module centre() {   // built on +Z
    zb = sqrt(pow(R0 + g/2 + centre_lift, 2) - magnet_r * magnet_r);   // underside of the plug at the magnets
    difference() {
        piece_raw([0,0,1]);
        cylinder(d = screw_d, h = BIG);
        translate([0,0,bore_floor]) cylinder(d = bore_d, h = BIG);
        translate([0,0,H - cap_h]) cylinder(d = cap_d + 0.3, h = 10);
        // 4 magnet pockets, open towards the core. Insert them N, S, N, S going round.
        for (k = [0:3]) rotate([0,0,90*k]) translate([magnet_r, 0, zb - 1]) cylinder(d = magnet_d, h = magnet_h + 1);
    }
}

module centre_cap() {
    difference() {
        cylinder(d = cap_d, h = cap_h);
        translate([cap_d/2 - 1, -1, cap_h - 0.8]) cube([2, 2, 1]);   // pry notch
    }
}

module core_full() {
    r_out = R0 - g/2;
    r_in  = r_out - core_wall;
    zi = sqrt(r_in * r_in - sensor_r * sensor_r);
    zo = sqrt(r_out * r_out - sensor_r * sensor_r);
    difference() {
        intersection() {
            sphere(r_out);
            union() {
                shell(r_in, r_out);
                for (r = axes) rotate(r) translate([0,0,12]) cylinder(r = boss_r, h = R0);
            }
        }
        for (r = axes) rotate(r) {
            translate([0,0,r_out - insert_depth]) cylinder(d = insert_d, h = 10);   // heat-set insert
            translate([0,0,12.5]) cylinder(d = screw_d, h = R0);                    // room for the screw tip below the insert
            translate([0,0,8]) cylinder(d = 1.6, h = R0);                          // wire to insert (charging contact)
            // 2 Hall sensor pockets, each 22.5 deg from a magnet at rest, 1 mm wall left towards the centre
            for (s = sensor_angles) rotate([0,0,s])
                translate([sensor_r, 0, ((zi - 2) + (zo - 1)) / 2])
                    cube([sensor_w, sensor_l, (zo - 1) - (zi - 2)], center = true);
        }
    }
}

// split along the plane x+y+z=0 so no screw boss is cut in half
module halfspace() { rotate(a = 54.7356, v = [-1,1,0]) translate([-BIG/2, -BIG/2, 0]) cube(BIG); }
module core_half_a() { rotate(a = -54.7356, v = [-1,1,0]) intersection() { core_full(); halfspace(); } }
module core_half_b() { rotate([180,0,0]) rotate(a = -54.7356, v = [-1,1,0]) difference() { core_full(); halfspace(); } }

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
if (part == "core_full")   core_full();
if (part == "centre_raw")  centre();
if (part == "edge_raw")    piece_raw([1,1,0]);
if (part == "corner_raw")  piece_raw([1,1,1]);
