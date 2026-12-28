// MRCS 2.0 machine: 3D-printed motor mounts plus models of the bought parts, all positioned from the cube centre.
// Units mm. World: platform top is z = 0, cube centre at (0, 0, Hc). L = +X, R = -X, B = +Y, F = -Y, D = +Z, U = -Z.
// The cube sits upside down: U (white) on the bottom servo, D (yellow) on the NEMA on top. So L is at +X and R at -X.
// Print parts:  fit_test (x1, print first)  servo_drive (x5)  cube_attachment (x1, D)  servo_bracket (x2, F B)  servo_bracket_top (x2, L R)
//               bracket_stop (x4)  lock_wedge (x4)  motor_cradle (x1)  base_ring (x1)  top_bridge (x1)  control_console (x1)  drive_spacer (x6)
// View parts:   v_servo v_nema v_drive v_attachment  (face frame: +Z = out of the face, cube centre at 0)
//               v_bracket v_bracket_top v_stop v_wedge (+X side, world z)  v_cradle v_ring v_bridge v_console v_spacers (world)
//               "assembly"  |  "info" (echo the numbers the viewer uses)
part = "assembly";
$fn = 64;

// ---------- measured by you ----------
cube_size = 55.5;
servo_sq  = 60.1;      // servo flange width
servo_len = 91.5;      // spigot face to the back of the servo

// ---------- A6M60-400H2A1-M17 drawing (StepperOnline) ----------
servo_pcd = 70;  servo_hole = 5.5;  spigot_d = 50;  spigot_h = 3;  flange_t = 6.5;
shaft_d = 14;  shaft_l = 30;        // shaft length from the mounting face
key_w = 5;  key_top = 16;           // 5 mm key (comes fitted to the motor); shaft + key measure 16 mm across
key_l = 14;                         // the key is only 14 mm long, from the shaft tip back (manual p. 349)
shaft_tap = 10;                     // M5 thread in the shaft end, 10 deep

// ---------- 17HE19-2004S drawing (StepperOnline) ----------
nema_sq = 42.3;  nema_len = 48;  nema_boss_d = 22;  nema_boss_h = 2;
nema_shaft_d = 5;  nema_shaft_l = 24;  nema_holes = 31;

// ---------- cube attachment (your "pyramid cube atch.stl", copied to cube_attachment.stl), used on D ----------
att_len = 19;       // along its axis
att_step = 10.5;    // shaft end to the 16.2 mm block that sits in the cube centre
att_hole = 10.5;    // depth of the 5 mm D hole

// ---------- servo_drive: printed straight onto the servo shaft + key (no coupling, no metal shaft) ----------
// Fits: [bore diameter, keyway width, keyway top measured from the shaft axis]. Print fit_test first: 1, 2 or 3 dots.
// Measured shaft: 13.95 mm, 15.9 over the key, key 4.98 wide = the drawing's 14 / 16 / 5.  1 = tight   2 = normal   3 = loose
drive_fits = [[14.1, 5.1, 9.1], [14.2, 5.2, 9.2], [14.4, 5.4, 9.3]];
drive_final = [14.3, 5.3, 9.25];   // used for servo_drive: on the real shaft ring 2 was a bit too tight and ring 3 too loose; the clamp takes up the rest
mouth = 1;          // 45 deg lead-in at the motor end (also clears the squashed first layer)
skin = 0.4;         // print only: closes the M5 hole so the bore ceiling can bridge; push it out afterwards
drive_bite = 26;    // length of servo shaft inside the part
blk_l = 9;  blk_hole_l = 7.5;   // cube end, copied from cube_attachment.stl: 16.18 block 9 long, 9 mm hole 7.5 deep
blk_flat = 8.82;                // length of each flat side of the block (its corners are cut off); servo_drive adds cube_final all round
neck_d = 16.18;     // square, same width as the cube block; stays inside the middle slice (+-9.25) where the neighbouring layers sweep past
neck_end = 41;      // past the sweep's reach (half the face diagonal, 39.25); wider from here
drive_od = 30;
wall_end = 32;      // underside of the M5 x 20 screw head; its 5 mm head ends where the old part's 7.5 mm deep hole ended
wall_t = 12;        // solid plastic between the screw head and the shaft tip

// ---------- printed frame ----------
base_t = 8;  plate_t = 10;  bracket_w = 78;  wing = 50;  foot_len = 92;  foot_t = 8;
wing2 = 60;  foot_hole_y = 51;  foot_holes = [100, 142];   // wider foot behind the plate, screw holes
block_w = 40;       // block under the motor
bridge_w = 24;  clamp_y = 28;       // NEMA bridge: crossbar width, clamp screws beside the middle
crad_wall = 8;  crad_leg = 36;  crad_foot = 58;  crad_turn = -45;   // bottom servo turned 45 deg: its cables leave between two side brackets
cable_w = 44;       // gap in the base ring for the bottom servo's cables
wedge_gap = 13;  wedge_a = 3;  wedge_pre = 0.3;   // gap behind the bracket (= how far it slides back), wedge angle, preload
top_t = 6;  fit = 0.25;
m5 = 5.5;  m3 = 3.4;  nut5 = 8.0 / cos(30) + 0.5;  nut3 = 5.5 / cos(30) + 0.4;

// ---------- control console (LCD 1602 + joystick module): typical sizes, check yours with calipers ----------
con_w = 100;  con_tilt = 35;  con_h0 = 15;  con_len = 100;  con_t = 3;   // panel tilted 35 deg towards the user
lcd_holes = [75, 31];  lcd_bezel = [71.6, 24.6];  lcd_standoff = 4.5;  lcd_v = 70;
joy_holes = [26.5, 20];  joy_hole_d = 26;  joy_standoff = 8;  joy_v = 32;
con_run = con_len * cos(con_tilt);
con_top = con_h0 + con_len * sin(con_tilt);

// ---------- one platform (18 mm plywood); positions of the bought boxes ----------
plat = [-190, 470, -190, 200];                // x0 x1 y0 y1  ->  660 x 390 mm
conv = [252, -184, 215, 180, 180];            // LVYUAN 800 W, 21.5 x 18 x 18 cm: x0 y0 w d h
drive_x0 = 220;  drive_y0 = 48;  pitch = 50;  spacer_t = 9.5;  drive_d = 150;  drive_h = 170;   // A6-400RS 170 x 150 x 40
jbox = [78, 78, 102, 54];                     // 4 x 4 in PVC electrical box: x0 y0 size height
tb6600 = [-180, -180, 96, 71, 37];            // x0 y0 w d h (typical TB6600 box), front-left
bboard = [192, -184, 55, 165];                // full-size breadboard: x0 y0 w d
console_xy = [78, -184];                      // front-left corner of the console

// ---------- derived positions (distance from the cube centre along each motor axis) ----------
half          = cube_size / 2;
att_outer     = half + att_step;                          // shaft end of the D attachment
hole_bottom   = att_outer - att_hole;                     // where the NEMA shaft bottoms out in it
shaft_end     = wall_end + wall_t;                        // servo shaft tip
servo_face    = shaft_end + shaft_l;                      // servo mounting face (flange)
drive_end     = shaft_end + drive_bite;                   // motor end of servo_drive, 1 mm short of the spigot
nema_face     = hole_bottom + nema_shaft_l;               // NEMA shaft goes straight into the attachment
Hc            = ceil(servo_face + servo_len - spigot_h + 2);  // cube centre height: the bottom servo stands under the cube, 2 mm off the wood
bracket_front = servo_face - plate_t;                     // cube side of the servo bracket plate
foot_rear     = bracket_front + foot_len;
saddle_top    = Hc - servo_sq / 2 - 0.4;                  // 0.4 mm under the servo body: add a felt or rubber pad
saddle_x0     = servo_face;                               // the motor rests on the block from here back
stop_x        = foot_rear + wedge_gap;                    // lock wedge gap, at platform level
wedge_raise   = wedge_pre / tan(wedge_a);                 // how high the wedge sits when it just touches
base_half     = bracket_front;                            // the base edge is the bracket's end stop
crad_in       = servo_sq + 0.9;
crad_out      = crad_in / 2 + crad_wall;                  // outside of the cradle legs
crad_z        = Hc - servo_face;                          // underside of the cradle plate = bottom servo's flange
crad_top      = crad_z + plate_t;
top_plate_z   = Hc + nema_face - top_t;                   // underside of the bridge; the NEMA's face sits on top of it
bridge_top    = top_plate_z + top_t;
bracket_top   = top_plate_z;                              // the L and R bracket plates reach up to the bridge, which rests on them
bridge_low    = Hc + servo_sq / 2 + 1.2;                  // lower edge of the clamp cheeks: just above the side motor's flange
clamp_z       = (bracket_top + bridge_low) / 2;
bridge_in     = bracket_front - fit - 8;                  // cheek on the cube side (with the nuts)
bridge_out    = bracket_front + plate_t + fit + 5;        // cheek on the motor side

// ---------- bought parts ----------
module servo() {   // mounting face at z = 0, body towards +z, shaft towards -z; cable connectors on -x
  color("DimGray") {
    difference() {
      translate([-servo_sq / 2, -servo_sq / 2, 0]) cube([servo_sq, servo_sq, flange_t]);
      for (a = [45:90:315]) rotate(a) translate([servo_pcd / 2, 0, -1]) cylinder(d = servo_hole, h = flange_t + 2);
    }
    intersection() {
      translate([-servo_sq / 2, -servo_sq / 2, flange_t]) cube([servo_sq, servo_sq, servo_len - spigot_h - flange_t]);
      cylinder(d = 70, h = servo_len);
    }
    for (z = [50, 73]) translate([-servo_sq / 2 - 15.8, -11, z]) cube([16.8, 22, 15]);   // power, encoder
    translate([0, 0, -spigot_h]) cylinder(d = spigot_d, h = spigot_h + 0.01);
  }
  color("Silver") {
    translate([0, 0, -shaft_l]) cylinder(d = shaft_d, h = shaft_l + 0.01);
    translate([-key_w / 2, shaft_d / 2 - 3, -shaft_l + 0.2]) cube([key_w, key_top - shaft_d + 3, key_l - 0.2]);   // 5 x 5 key
  }
}

module nema() {   // mounting face at z = 0, body towards +z, shaft towards -z
  difference() {
    intersection() {
      translate([-nema_sq / 2, -nema_sq / 2, 0]) cube([nema_sq, nema_sq, nema_len]);
      cylinder(d = 52, h = nema_len);
    }
    for (x = [-1, 1], y = [-1, 1]) translate([x * nema_holes / 2, y * nema_holes / 2, -1]) cylinder(d = 3, h = 5.5);
  }
  color("Silver") {
    translate([0, 0, -nema_boss_h]) cylinder(d = nema_boss_d, h = nema_boss_h + 0.01);
    translate([0, 0, -nema_shaft_l]) difference() {
      cylinder(d = nema_shaft_d, h = nema_shaft_l);
      translate([2, -3, -1]) cube([2, 6, 16]);   // D flat, 15 mm long
    }
  }
}

module attachment_raw() { import("cube_attachment.stl"); }   // its axis is +Y, shaft end at y = 0

// ---------- printed parts ----------
// One piece from the servo shaft into the cube centre (face frame). The cube end copies your attachment's block.
// the servo shaft + key as a hole, from z = 0 (shaft tip) to z = h (open end, with a lead-in)
module shaft_hole(f, h) {
  module outline(o) {
    circle(d = f[0] + 2 * o);
    translate([-f[1] / 2 - o, 0]) square([f[1] + 2 * o, f[2] + o]);
  }
  linear_extrude(h + 1) outline(0);
  // lead-in: starts just inside the hole so no faces coincide
  translate([0, 0, h - mouth - 0.05]) cylinder(d1 = f[0] - 0.1, d2 = f[0] + 2 * mouth + 2, h = mouth + 1.05);
  hull() {
    translate([-f[1] / 2 + 0.05, 1, h - mouth - 0.05]) cube([f[1] - 0.1, f[2] - 1.05, 0.01]);
    translate([-f[1] / 2 - mouth - 1, 1, h + 0.99]) cube([f[1] + 2 * mouth + 2, f[2] + mouth, 0.01]);
  }
}

// Three short rings with the three fits, marked with 1, 2 and 3 dots. Lead-in side down, like servo_drive.
module fit_test() {
  for (i = [0:2]) translate([i * 32, 0, 0]) difference() {
    cylinder(d = 28, h = 8);
    translate([0, 0, 8]) rotate([180, 0, 0]) translate([0, 0, -0.01]) shaft_hole(drive_fits[i], 8.01);
    for (k = [0:i]) rotate((k - i / 2) * 22) translate([0, 10.8, 7.2]) cylinder(d = 2, h = 2);
  }
}

// outline of your attachment's block: a 16.18 mm square with flat-cut corners
module cube_block() {
  a = 8.09;  b = blk_flat / 2;
  polygon([[a, -b], [a, b], [b, a], [-b, a], [-a, b], [-a, -b], [-b, -a], [b, -a]]);
}

// Three cube ends to try in a cube's centre piece, marked 1, 2 and 3 dots: every side of the block moved out by cube_grow.
// The first servo_drive (16.18 wide, no dots) turned 2-4 degrees in the cube before it gripped; 2 dots fitted best.
cube_grow = [0.1, 0.2, 0.3];
cube_final = cube_grow[1];   // used for servo_drive: 16.58 wide
module cube_plug(g, l) {     // tip at z = 0, slightly slimmer so it starts easily
  hull() {
    linear_extrude(0.01) offset(delta = -0.2) cube_block();
    translate([0, 0, 1.5]) linear_extrude(0.01) offset(delta = g) cube_block();
  }
  translate([0, 0, 1.5]) linear_extrude(l - 1.5) offset(delta = g) cube_block();
}
module cube_fit_test() {
  neck = 4;  grip = 6;
  for (i = [0:2]) translate([0, i * 26, 0]) difference() {
    union() {
      translate([-20, -10, 0]) cube([40, 20, grip]);
      translate([0, 0, grip + neck + blk_l]) mirror([0, 0, 1]) cube_plug(cube_grow[i], neck + blk_l);
    }
    translate([0, 0, -1]) cylinder(d = 9, h = 40);         // room for the cube's screw head
    for (k = [0:i]) translate([15, (k - i / 2) * 4, grip - 0.8]) cylinder(d = 2, h = 2);
  }
}
module servo_drive(print = false) {
  difference() {
    union() {
      translate([0, 0, half - 8.5]) cube_plug(cube_final, blk_l);
      // solid square neck: as wide as the turning layers allow, corners filled out just past the cube block
      intersection() {
        translate([-neck_d / 2, -neck_d / 2, half - 9.5 + blk_l]) cube([neck_d, neck_d, neck_end - (half - 9.5 + blk_l) + 0.5]);
        translate([0, 0, half - 9.5 + blk_l]) linear_extrude(20, scale = 3) scale(1 / 1.1) cube_block();   // reaches full block size at blk_l
      }
      translate([0, 0, neck_end]) cylinder(d = drive_od, h = drive_end - neck_end);
    }
    translate([0, 0, half - 9.5]) cylinder(d = 9, h = wall_end - half + 9.5);      // cube screw head, then the M5 x 20 head
    translate([0, 0, wall_end - 1]) cylinder(d = m5, h = 1 + wall_t + (print ? -skin : 0.01));
    translate([0, 0, shaft_end]) shaft_hole(drive_final, drive_bite);
    // clamp: 1.5 mm slit opposite the key, closed by an M3 x 12 screw + nut
    translate([-0.75, -drive_od / 2 - 1, shaft_end + 6]) cube([1.5, drive_od / 2 + 1 - (shaft_d / 2 - 0.5), drive_bite]);
    translate([0, -11, drive_end - 7]) rotate([0, 90, 0]) {
      cylinder(d = m3, h = drive_od + 2, center = true);
      translate([0, 0, 4]) cylinder(d = 6.2, h = 12);
      translate([0, 0, -16]) rotate(30) cylinder(d = nut3, h = 12, $fn = 6);
    }
  }
}

// One plain block under the motor (L side: motor axis along +X, platform at z = 0). Prints plate face down with no supports:
// everything that widens on the way up does so at 45 degrees.
// top = true: taller plate with two screw holes, for the two brackets (L and R) that carry the NEMA bridge.
module servo_bracket(top = false) {
  difference() {
    union() {
      translate([bracket_front, -bracket_w / 2, 0]) cube([plate_t, bracket_w, top ? bracket_top : Hc + 35]);
      translate([servo_face - 1, -block_w / 2, 0]) cube([foot_rear - servo_face + 1, block_w, saddle_top]);   // plain block; narrow enough to reach the lower flange bolts from the side
      linear_extrude(foot_t) polygon([[bracket_front, -wing], [servo_face, -wing], [servo_face + wing2 - wing, -wing2], [foot_rear, -wing2],
                                      [foot_rear, wing2], [servo_face + wing2 - wing, wing2], [servo_face, wing], [bracket_front, wing]]);
    }
    translate([bracket_front - 1, 0, Hc]) rotate([0, 90, 0]) cylinder(d = spigot_d + 0.4, h = plate_t + 2);
    for (a = [45:90:315]) translate([0, servo_pcd / 2 * cos(a), Hc + servo_pcd / 2 * sin(a)]) {
      translate([bracket_front - 1, 0, 0]) rotate([0, 90, 0]) cylinder(d = m5, h = plate_t + 2);
      translate([bracket_front - 0.01, 0, 0]) rotate([0, 90, 0]) rotate(30) cylinder(d = nut5, h = 4.5, $fn = 6);
    }
    if (top) for (s = [-1, 1]) translate([bracket_front - 1, s * clamp_y, clamp_z]) rotate([0, 90, 0]) cylinder(d = m5, h = plate_t + 2);
    for (x = foot_holes, s = [-1, 1]) translate([x, s * foot_hole_y, -1]) cylinder(d = m5, h = foot_t + 2);   // round screw holes
    translate([bracket_front - 0.01, -10 - fit, -0.01]) cube([10 + fit, 20 + 2 * fit, 4 + fit]);   // groove for the base tab
  }
}

module bracket_stop() {   // screwed to the platform behind the bracket; its front face leans back by wedge_a
  h = 32;
  difference() {
    translate([0, 25, 0]) rotate([90, 0, 0]) linear_extrude(50)
      polygon([[stop_x, 0], [stop_x + 16, 0], [stop_x + 16, h], [stop_x + h * tan(wedge_a), h]]);
    for (y = [-17, 17]) translate([stop_x + 9, y, -1]) {
      cylinder(d = m5, h = h + 2);
      translate([0, 0, 9]) cylinder(d = 10, h = h);
    }
  }
}

module lock_wedge() {     // drops in between the bracket heel and the stop; push it down to press the motor in
  h = 44;  t0 = wedge_gap + wedge_pre;
  difference() {
    translate([0, 20, wedge_raise]) rotate([90, 0, 0]) linear_extrude(40)
      polygon([[foot_rear, 0], [foot_rear + t0, 0], [foot_rear + t0 + h * tan(wedge_a), h], [foot_rear, h]]);
    translate([foot_rear - 1, 0, wedge_raise + h - 6]) rotate([0, 90, 0]) cylinder(d = 7, h = 20);   // finger / string hole
  }
}

// Holds the bottom servo shaft-up. The plate's hole fits round the motor's 50 mm circle and bolts to its flange; three legs
// carry it to the wood. The corners are open so you can reach the flange bolts, the fourth side is open for the cables.
module motor_cradle() {
  h = crad_z;
  difference() {
    union() {
      rotate(crad_turn) translate([-crad_out, -crad_out, h]) cube([2 * crad_out, 2 * crad_out, plate_t]);
      rotate(crad_turn) for (a = [0, 90, 270]) rotate(a) rotate([90, 0, 0]) translate([0, 0, -crad_leg / 2]) linear_extrude(crad_leg)
        polygon([[crad_in / 2, 0], [crad_foot, 0], [crad_foot, base_t], [crad_out, base_t + crad_foot - crad_out],
                 [crad_out, h + 0.01], [crad_in / 2, h + 0.01]]);
    }
    translate([0, 0, h - 1]) cylinder(d = spigot_d + 0.4, h = plate_t + 2);
    rotate(crad_turn) {
      for (a = [45:90:315]) rotate(a) translate([servo_pcd / 2, 0, h - 1]) {
        cylinder(d = m5, h = plate_t + 2);
        translate([0, 0, 1 + plate_t - 4.5]) rotate(30) cylinder(d = nut5, h = 5, $fn = 6);
      }
      for (a = [0, 90, 270], v = [-10, 10]) rotate(a) translate([crad_out + 11.5, v, -1]) {   // #10 screws into the wood, two per foot
        cylinder(d = m5, h = h);
        translate([0, 0, base_t + 1]) cylinder(d = 10.5, h = h + plate_t);                   // and room for the screwdriver
      }
    }
  }
}

module base_ring() {   // flat plate on the wood round the cradle's feet: end stops and guide tabs for the 4 side brackets
  difference() {
    union() {
      translate([-base_half, -base_half, 0]) cube([2 * base_half, 2 * base_half, base_t]);
      for (a = [0:90:270]) rotate(a) translate([base_half - 0.01, -10, 0]) cube([10, 20, 4]);
    }
    translate([0, 0, -1]) linear_extrude(base_t + 2) {
      intersection() { rotate(45) square(2 * crad_out + 0.6, center = true); square(100, center = true); }
      rotate(crad_turn) {
        for (a = [0, 90, 270]) rotate(a) translate([0, -crad_leg / 2 - 0.3]) square([crad_foot + 0.3, crad_leg + 0.6]);
        translate([-200, -cable_w / 2]) square([200, cable_w]);
      }
    }
    for (a = [0:90:270], s = [-1, 1]) rotate(a) translate([57, s * 18, -1]) {   // screws into the wood
      cylinder(d = m5, h = base_t + 2);
      translate([0, 0, base_t - 1.6]) cylinder(d1 = m5, d2 = 10.5, h = 2.7);
    }
  }
}

// H-shaped bridge for the NEMA (shaft down), lying across the +X and -X brackets; the cube stays open to the front and back.
// Its two side bars drop over the tops of the bracket plates and are clamped with two M5 x 25 each. Lift it off to load the cube.
module top_bridge() {
  difference() {
    union() {
      translate([-25, -25, top_plate_z]) cube([50, 50, top_t]);                                        // square holder for the NEMA
      translate([-bracket_front, -bridge_w / 2, top_plate_z]) cube([2 * bracket_front, bridge_w, top_t]);   // crossbar
      for (a = [0, 180]) rotate(a) {
        translate([bridge_in, -bracket_w / 2, bridge_low]) cube([bridge_out - bridge_in, bracket_w, bridge_top - bridge_low]);
        translate([0, bridge_w / 2, 0]) rotate([90, 0, 0]) linear_extrude(bridge_w)                    // thicker towards the side bar
          polygon([[bridge_in - 10, top_plate_z + 1], [bridge_in - 10, top_plate_z], [bridge_in, top_plate_z - 10], [bridge_in + 1, top_plate_z - 10], [bridge_in + 1, top_plate_z + 1]]);
      }
    }
    translate([0, 0, top_plate_z - 1]) cylinder(d = nema_boss_d + 0.6, h = top_t + 2);
    for (x = [-1, 1], y = [-1, 1]) translate([x * nema_holes / 2, y * nema_holes / 2, top_plate_z - 1]) {
      cylinder(d = m3, h = top_t + 2);
      cylinder(d = 6.2, h = 3);   // M3 x 8 head, from underneath
    }
    for (a = [0, 180]) rotate(a) {
      translate([bracket_front - fit, -bracket_w / 2 - 1, bridge_low - 1]) cube([plate_t + 2 * fit, bracket_w + 2, bracket_top - bridge_low + 1]);
      for (s = [-1, 1]) translate([0, s * clamp_y, clamp_z]) rotate([0, 90, 0]) {
        translate([0, 0, bridge_in - 1]) cylinder(d = m5, h = bridge_out - bridge_in + 2);
        translate([0, 0, bridge_in - 0.01]) cylinder(d = nut5, h = 4.5, $fn = 6);   // nut on the cube side, screw head on the motor side
      }
    }
  }
}

// ---------- control console: LCD 1602 + joystick on a panel tilted towards the user ----------
// Local frame: x across, y from the front edge (0) to the back, z up. Bottom open for the wires; stick it down with foam tape.
module on_panel(u, v) translate([u, v * cos(con_tilt), con_h0 + v * sin(con_tilt)]) rotate([con_tilt, 0, 0]) children();

module control_console() {
  prof = [[0, 0], [con_run, 0], [con_run, con_top], [0, con_h0]];
  difference() {
    union() {
      difference() {
        rotate([90, 0, 90]) linear_extrude(con_w) polygon(prof);
        translate([con_t, 0, -1]) rotate([90, 0, 90]) linear_extrude(con_w - 2 * con_t) offset(delta = -con_t)
          polygon([[0, -10], [con_run, -10], [con_run, con_top], [0, con_h0]]);
      }
      for (p = [[con_w / 2 - lcd_holes[0] / 2, lcd_v - lcd_holes[1] / 2], [con_w / 2 + lcd_holes[0] / 2, lcd_v - lcd_holes[1] / 2],
                [con_w / 2 - lcd_holes[0] / 2, lcd_v + lcd_holes[1] / 2], [con_w / 2 + lcd_holes[0] / 2, lcd_v + lcd_holes[1] / 2]])
        on_panel(p[0], p[1]) translate([0, 0, -con_t - lcd_standoff]) cylinder(d = 6, h = lcd_standoff + 0.01);
      for (sx = [-1, 1], sy = [-1, 1]) on_panel(con_w / 2 + sx * joy_holes[0] / 2, joy_v + sy * joy_holes[1] / 2)
        translate([0, 0, -con_t - joy_standoff]) cylinder(d = 6, h = joy_standoff + 0.01);
    }
    on_panel(con_w / 2, lcd_v) cube([lcd_bezel[0] + fit, lcd_bezel[1] + fit, 20], center = true);
    on_panel(con_w / 2, joy_v) cylinder(d = joy_hole_d, h = 20, center = true);
    for (sx = [-1, 1], sy = [-1, 1]) {
      on_panel(con_w / 2 + sx * lcd_holes[0] / 2, lcd_v + sy * lcd_holes[1] / 2) translate([0, 0, -20]) cylinder(d = 2.6, h = 19);
      on_panel(con_w / 2 + sx * joy_holes[0] / 2, joy_v + sy * joy_holes[1] / 2) translate([0, 0, -20]) cylinder(d = 2.6, h = 19);
    }
    translate([con_w / 2 - 20, con_run - con_t - 1, -1]) cube([40, con_t + 2, 16]);   // cable exit at the back
  }
}

module drive_spacer() {   // one between every two drives (and at both ends): keeps them upright and 10 mm apart
  difference() {
    translate([-spacer_t / 2, 0, 0]) cube([spacer_t, drive_d, 30]);
    for (y = [25, drive_d - 25]) translate([0, y, -1]) { cylinder(d = 4.5, h = 32); translate([0, 0, 25]) cylinder(d = 8.5, h = 8); }
  }
}

// ---------- placement ----------
// +Z of the child goes out of side i (0 top, 1 bottom, 2 +X, 3 +Y, 4 -X, 5 -Y); side motors are yawed so their cable connectors face up
module face(i) {
  translate([0, 0, Hc])
    if (i == 0) children();
    else if (i == 1) rotate([180, 0, 0]) children();
    else rotate([0, 0, 90 * (i - 2)]) rotate([0, 90, 0]) children();
}
module v_servo()      translate([0, 0, servo_face]) servo();
module v_nema()       translate([0, 0, nema_face]) nema();
module v_drive()      servo_drive();
module v_attachment() translate([0, 0, att_outer]) rotate([-90, 0, 0]) attachment_raw();
module v_console()    translate([console_xy[0], console_xy[1], 0]) control_console();
module v_spacers()    for (k = [0:5]) translate([drive_x0 - pitch / 2 + k * pitch, drive_y0, 0]) drive_spacer();

module boxes() {   // bought parts as plain boxes (the viewer draws these in more detail)
  color("BurlyWood") translate([plat[0], plat[2], -18]) cube([plat[1] - plat[0], plat[3] - plat[2], 18]);
  color("SlateGray") translate([conv[0], conv[1], 0]) cube([conv[2], conv[3], conv[4]]);
  color("DarkSlateGray") for (k = [0:4]) translate([drive_x0 + k * pitch - 20, drive_y0, 0]) cube([40, drive_d, drive_h]);
  color("Gainsboro") translate([jbox[0], jbox[1], 0]) cube([jbox[2], jbox[2], jbox[3]]);
  color("Black") translate([tb6600[0], tb6600[1], 0]) cube([tb6600[2], tb6600[3], tb6600[4]]);
  color("White") translate([bboard[0], bboard[1], 0]) cube([bboard[2], bboard[3], 10]);
}

module assembly() {
  color("White", 0.6) translate([0, 0, Hc]) cube(cube_size, center = true);
  for (i = [0:5]) face(i) {
    if (i == 0) { v_attachment(); v_nema(); } else { color("SteelBlue") v_drive(); rotate(i == 1 ? -crad_turn : 0) v_servo(); }
  }
  color("Orange") {
    for (a = [0:90:270]) rotate(a) { servo_bracket(a % 180 == 0); bracket_stop(); lock_wedge(); }
    motor_cradle();
    base_ring();
    top_bridge();
    v_console();
    v_spacers();
  }
  boxes();
}

if (part == "assembly") assembly();
else if (part == "servo_drive") translate([0, 0, drive_end]) rotate([180, 0, 0]) servo_drive(true);      // motor end down
else if (part == "fit_test") fit_test();
else if (part == "cube_fit_test") cube_fit_test();
else if (part == "servo_bracket") translate([0, 0, -bracket_front]) rotate([0, -90, 0]) servo_bracket();  // plate face down
else if (part == "servo_bracket_top") translate([0, 0, -bracket_front]) rotate([0, -90, 0]) servo_bracket(true);
else if (part == "bracket_stop") translate([0, 0, 25]) rotate([90, 0, 0]) translate([-stop_x, 0, 0]) bracket_stop();   // on its side
else if (part == "lock_wedge") translate([0, 0, 20]) rotate([90, 0, 0]) translate([-foot_rear, 0, -wedge_raise]) lock_wedge();
else if (part == "motor_cradle") translate([0, 0, crad_top]) rotate([180, 0, 0]) motor_cradle();         // plate down
else if (part == "base_ring") base_ring();
else if (part == "top_bridge") translate([0, 0, bridge_top]) rotate([180, 0, 0]) top_bridge();              // top face down
else if (part == "control_console") rotate([180 - con_tilt, 0, 0]) translate([0, 0, -con_h0]) control_console(); // panel face down
else if (part == "drive_spacer") translate([0, 0, spacer_t / 2]) rotate([0, 90, 0]) drive_spacer();       // on its side
else if (part == "cube_attachment") translate([0, 0, att_len]) rotate([-90, 0, 0]) attachment_raw();      // cube end down
else if (part == "v_servo") v_servo();
else if (part == "v_nema") v_nema();
else if (part == "v_drive") v_drive();
else if (part == "v_drive_cut") difference() { v_drive(); translate([0, -50, 0]) cube([50, 100, 200]); }   // cut open for the viewer
else if (part == "v_attachment") v_attachment();
else if (part == "v_bracket") servo_bracket();
else if (part == "v_bracket_top") servo_bracket(true);
else if (part == "v_stop") bracket_stop();
else if (part == "v_wedge") lock_wedge();
else if (part == "v_cradle") motor_cradle();
else if (part == "v_ring") base_ring();
else if (part == "v_bridge") top_bridge();
else if (part == "v_console") v_console();
else if (part == "v_spacers") v_spacers();
else if (part == "info") echo(str("{",
  "\"Hc\":", Hc, ",\"cube\":", cube_size, ",\"half\":", half, ",\"att_outer\":", att_outer, ",\"hole_bottom\":", hole_bottom,
  ",\"neck_d\":", neck_d, ",\"neck_end\":", neck_end, ",\"drive_od\":", drive_od, ",\"drive_end\":", drive_end,
  ",\"shaft_end\":", shaft_end, ",\"drive_bite\":", drive_bite, ",\"wall_end\":", wall_end, ",\"wall_t\":", wall_t, ",\"blk_l\":", blk_l, ",\"blk_hole_l\":", blk_hole_l, ",\"blk_w\":", 16.18 + 2 * cube_final,
  ",\"servo_face\":", servo_face, ",\"servo_sq\":", servo_sq, ",\"servo_len\":", servo_len, ",\"spigot_h\":", spigot_h, ",\"spigot_d\":", spigot_d,
  ",\"shaft_d\":", shaft_d, ",\"key_w\":", key_w, ",\"drive_fits\":", drive_fits, ",\"drive_final\":", drive_final,
  ",\"shaft_l\":", shaft_l, ",\"key_top\":", key_top, ",\"key_l\":", key_l, ",\"shaft_tap\":", shaft_tap,
  ",\"nema_face\":", nema_face, ",\"nema_sq\":", nema_sq, ",\"nema_len\":", nema_len,
  ",\"bracket_front\":", bracket_front, ",\"plate_t\":", plate_t, ",\"bracket_w\":", bracket_w, ",\"wing\":", wing, ",\"wing2\":", wing2, ",\"foot_hole_y\":", foot_hole_y, ",\"foot_holes\":", foot_holes, ",\"block_w\":", block_w,
  ",\"foot_len\":", foot_len, ",\"foot_rear\":", foot_rear, ",\"bracket_h\":", Hc + 35, ",\"saddle_top\":", saddle_top, ",\"saddle_x0\":", saddle_x0,
  ",\"stop_x\":", stop_x, ",\"wedge_gap\":", wedge_gap, ",\"wedge_raise\":", wedge_raise,
  ",\"base_t\":", base_t, ",\"base_half\":", base_half, ",\"crad_out\":", crad_out, ",\"crad_z\":", crad_z, ",\"crad_top\":", crad_top,
  ",\"crad_foot\":", crad_foot, ",\"crad_leg\":", crad_leg, ",\"crad_turn\":", crad_turn, ",\"cable_w\":", cable_w, ",\"top_t\":", top_t,
  ",\"top_plate_z\":", top_plate_z, ",\"bracket_top\":", bracket_top, ",\"bridge_w\":", bridge_w, ",\"bridge_low\":", bridge_low,
  ",\"bridge_in\":", bridge_in, ",\"bridge_out\":", bridge_out, ",\"clamp_y\":", clamp_y, ",\"clamp_z\":", clamp_z,
  ",\"plat\":", plat, ",\"conv\":", conv, ",\"drive_x0\":", drive_x0, ",\"drive_y0\":", drive_y0, ",\"pitch\":", pitch,
  ",\"drive_d\":", drive_d, ",\"drive_h\":", drive_h, ",\"jbox\":", jbox, ",\"tb6600\":", tb6600, ",\"bboard\":", bboard,
  ",\"console_xy\":", console_xy, ",\"con_w\":", con_w, ",\"con_run\":", con_run, ",\"con_top\":", con_top, ",\"con_h0\":", con_h0,
  ",\"con_tilt\":", con_tilt, ",\"lcd_v\":", lcd_v, ",\"joy_v\":", joy_v, "}"));
