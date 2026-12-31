// MRCS 2.0 machine: 3D-printed motor mounts plus models of the bought parts, all positioned from the cube centre.
// Units mm. World: platform top is z = 0, cube centre at (0, 0, Hc). L = +X, R = -X, B = +Y, F = -Y, D = +Z, U = -Z.
// The cube sits upside down: U (yellow) on the bottom servo, D (white) on the NEMA on top. So L (orange) is at +X and R (red) at -X.
// Motor numbers: 1 = F (front, blue), 2 = R (left, red), 3 = B (back, green), 4 = L (right, orange), 5 = U (bottom, yellow).
// Print parts:  fit_test (x1, print first)  servo_drive (x5)  cube_attachment (x1, D)  servo_bracket (x2, F B)  servo_bracket_top (x2, L R)
//               bracket_stop (x4)  lock_wedge (x4)  motor_cradle (x1)  base_ring (x1)  top_bridge (x1)  control_console (x1)
//               power_box (x1)  power_lid (x1)  power_door (x1)  outlet_frame (x1)
// View parts:   v_servo v_nema v_drive v_attachment  (face frame: +Z = out of the face, cube centre at 0)
//               v_bracket v_bracket_top v_stop v_wedge (+X side, world z)  v_cradle v_ring v_bridge v_console (world)  v_power_box v_power_lid v_power_door v_outlet_frame v_transformer (origin: transformer centre)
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
crad_wall = 8;  crad_leg = 36;  crad_foot = 58;  crad_turn = 135;  // bottom servo turned: its plugs face the corner between the F and L brackets (transformer side)
cable_w = 80;       // opening in the base ring at the bottom servo's plugs; the encoder plug sits off-centre, about 35 mm out
wedge_gap = 13;  wedge_a = 3;  wedge_pre = 0.3;   // gap behind the bracket (= how far it slides back), wedge angle, preload
top_t = 6;  fit = 0.25;
m5 = 5.5;  m3 = 3.4;  nut5 = 8.0 / cos(30) + 0.5;  nut3 = 5.5 / cos(30) + 0.4;

// ---------- control console: LCD 1602 + joystick on a cover over the TB6600 ----------
// Measured on the board: free space 99.23 (F bracket's foot to the breadboard) x 104.33 (R bracket's foot to the board's front edge);
// the TB6600 stands 16.99 from the F foot and 7.27 from the front edge, is 95.75 long, its terminal block 61.54.
con_gap = [99.23, 104.33];  tb_gap = [16.99, 7.27];  tb_len = 95.75;
con_front = 0.4;  con_side = 0.6;               // clearance to the board's edge, and to the feet / breadboard
con_w = con_gap[0] - 2 * con_side;  con_run = con_gap[1] - con_front - 0.5;
con_t = 3;  con_tilt = 20;  con_h0 = 50;        // front height; the top rises 20 deg towards the back
con_len = con_run / cos(con_tilt);
con_pillar = tb_gap[0] - con_side;  con_pillar_h = 30;      // right pillar fills the gap, so the driver's flange sits flat on it
tb_y = tb_gap[1] - con_front;                               // front end of the TB6600 in the cover
tb_slots = 87;  tb_slot_z = [7, 22];  tb_nut = 6;                        // slot spacing measured; the driver is 28 high, its slots' height isn't measured, so tall slots
con_win = [7.5, 93, 45];                                    // wire opening on the left: y from, y to, height (open at the bottom)
con_wood = [48, 88];  con_wood_x = con_w - 3 - 5.3;         // wood screws down through the pillar, reached through the top
lcd_holes = [75, 30.8];  lcd_bezel = [72.4, 25.4];  lcd_standoff = 3.2;  lcd_u = 43.6;  lcd_v = 80;
joy_holes = [26.5, 20];  joy_hole_d = 29;  joy_standoff = 6;  joy_u = 63;  joy_v = 27;
con_top = con_h0 + con_len * sin(con_tilt);

// ---------- one platform (18 mm plywood); positions of the bought boxes ----------
plat = [-60 - con_gap[1], 410, -159, 240];     // x0 x1 y0 y1; left (console) and front edges are measured, the rest is a guess
con_turn = -90;   // console, TB6600 and breadboard: laid out as seen by the user, then turned to the board's left edge, next to the drives
tb6600 = [-60 - tb_gap[0] - 72, -60 - con_gap[1] + tb_gap[1], 72, tb_len, 28];   // x0 y0 w d h; stands under the console, terminals to the left
bboard = [-60 - con_gap[0] - 55, -160, 55, 165];   // full-size breadboard: x0 y0 w d, left of the console
console_xy = [-60 - con_gap[0] + con_side, -60 - con_gap[1] + con_front];   // front-left corner of the console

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
// Room for the power box, measured: 130 wide from the L bracket's foot, 220 deep from the board's front edge to the drives.
room = [130, 220];
conv = [foot_rear + room[0] - 119.8, plat[2] + 2, 119.8, 193.9, 79];   // power_box, a quarter turn: transformer at the front, plug to the right: x0 y0 w d h
drive_x0 = foot_rear + room[0] - 184;  drive_y0 = 61;  pitch = 41;  drive_d = 170;  drive_h = 150;   // A6-400RS 170 x 150 x 40: five screwed down side by side, 1 mm apart (manual minimum), front panels up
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

// Three complete top attachments (NEMA shaft to cube) to try, marked 1, 2 and 3 dots: same cube end as servo_drive, tighter D hole each time.
// The old cube_attachment has a 4.95 / 4.52 hole and the old 16.18 cube end, and let the top layer stop about 2 degrees short.
// The shaft is 5.0 round and 4.5 across the flat; 0.05 mm of play at the flat is already about 2 degrees.
top_fits = [[4.90, 4.45], [4.80, 4.35], [4.70, 4.25]];   // [diameter, flat to the opposite side]
module top_attachment(f, dots = 0) {     // motor end down at z = 0, cube end up; same length as cube_attachment
  module d_hole(o) intersection() { circle(d = f[0] + 2 * o, $fn = 96); translate([-10, -10]) square([10 + f[1] - f[0] / 2 + o, 20]); }
  difference() {
    union() {
      linear_extrude(att_len - blk_l + 0.01) cube_block();                 // fills the middle slice, clear of the turning layers
      translate([0, 0, att_len]) mirror([0, 0, 1]) cube_plug(cube_final, blk_l);
    }
    translate([0, 0, -1]) linear_extrude(att_hole + 1) d_hole(0);
    hull() {                                                               // lead-in, also clears the squashed first layer
      translate([0, 0, -0.01]) linear_extrude(0.01) d_hole(0.6);
      translate([0, 0, 0.6]) linear_extrude(0.01) d_hole(0);
    }
    translate([0, 0, att_len - blk_hole_l]) cylinder(d = 9, h = 20);       // room for the cube's screw head
    if (dots > 0) for (k = [1:dots]) translate([(k - (dots + 1) / 2) * 4, -7.4, 5]) rotate([90, 0, 0]) cylinder(d = 2, h = 3);
  }
}
module top_fit_test() for (i = [0:2]) translate([i * 26, 0, 0]) top_attachment(top_fits[i], i + 1);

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
      linear_extrude(base_t) intersection() {   // corners cut at 45 deg, straight from one bracket foot to the next
        square(2 * base_half, center = true);
        rotate(45) square((base_half + wing) * sqrt(2), center = true);
      }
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
// Local frame: x across, y from the front edge (0) to the back, z up. Open underneath, at the back and on the left for the wires.
// Two #10 wood screws go down through the right pillar; the driver's flange is screwed to that pillar's inner face.
module on_panel(u, v) translate([u, v * cos(con_tilt), con_h0 + v * sin(con_tilt)]) rotate([con_tilt, 0, 0]) children();

module control_console() {
  back = con_h0 + con_run * tan(con_tilt);
  module side(o) { e = o > 0 ? 1 : 0; polygon([[0, -e], [con_run + e, -e], [con_run + e, back - o + e * tan(con_tilt)], [0, con_h0 - o]]); }
  module along(x, w, o = 0) translate([x, 0, 0]) rotate([90, 0, 90]) linear_extrude(w) side(o);
  difference() {
    union() {
      difference() {
        along(0, con_w);
        intersection() {                                            // hollow: open underneath and at the back
          along(con_t, con_w - 2 * con_t, con_t / cos(con_tilt));
          translate([0, con_t + 1, -1]) cube([con_w, con_run, 200]);
        }
        translate([-1, con_win[0], -1]) cube([con_t + 2, con_win[1] - con_win[0], con_win[2] + 1]);   // wires
      }
      translate([con_w, 0, 0]) rotate([90, 0, 180]) linear_extrude(con_run)                            // right pillar, 45 deg top
        polygon([[0, 0], [con_pillar, 0], [con_pillar, con_pillar_h], [con_t, con_pillar_h + con_pillar - con_t], [0, con_pillar_h + con_pillar - con_t]]);
      for (sx = [-1, 1], sy = [-1, 1]) {
        on_panel(lcd_u + sx * lcd_holes[0] / 2, lcd_v + sy * lcd_holes[1] / 2) translate([0, 0, -con_t - lcd_standoff]) cylinder(d = 6, h = lcd_standoff + 0.5);
        on_panel(joy_u + sx * joy_holes[0] / 2, joy_v + sy * joy_holes[1] / 2) translate([0, 0, -con_t - joy_standoff]) cylinder(d = 6, h = joy_standoff + 0.5);
      }
    }
    on_panel(lcd_u, lcd_v) cube([lcd_bezel[0] + fit, lcd_bezel[1] + fit, 20], center = true);
    on_panel(joy_u, joy_v) {                                         // 26 was too tight: the dome caught on the edge
      cylinder(d = joy_hole_d, h = 20, center = true);
      translate([0, 0, -1]) cylinder(d1 = joy_hole_d, d2 = joy_hole_d + 2.2, h = 1.1);   // bevelled top edge
    }
    for (sx = [-1, 1], sy = [-1, 1]) {
      on_panel(lcd_u + sx * lcd_holes[0] / 2, lcd_v + sy * lcd_holes[1] / 2) translate([0, 0, -20]) cylinder(d = 2.6, h = 19);
      on_panel(joy_u + sx * joy_holes[0] / 2, joy_v + sy * joy_holes[1] / 2) translate([0, 0, -20]) cylinder(d = 2.6, h = 19);
    }
    // TB6600: M3 x 16 screws go right through upright slots, at any height the driver's own slots need. The nuts slide in a channel
    // on the outside, deep enough that nothing sticks out towards the bracket foot 0.6 mm away.
    for (y = [-1, 1]) translate([con_w - con_pillar - 1, tb_y + tb_len / 2 + y * tb_slots / 2, 0])
      hull() for (z = [tb_slot_z[0] + 1.75, tb_slot_z[1] - 1.75]) translate([0, 0, z]) rotate([0, 90, 0]) cylinder(d = 3.5, h = con_pillar + 2, $fn = 32);
    for (y = [-1, 1]) translate([con_w - tb_nut, tb_y + tb_len / 2 + y * tb_slots / 2 - 2.9, tb_slot_z[0] - 2]) cube([tb_nut + 1, 5.8, tb_slot_z[1] - tb_slot_z[0] + 4]);
    for (y = con_wood) translate([con_wood_x, y, 0]) {
      translate([0, 0, -1]) cylinder(d = m5, h = 20);
      translate([0, 0, 6]) cylinder(d = 10.4, h = 200);
    }
    translate([con_w - 6, con_run - 6.5, -1]) cube([10, 10, 11]);      // the base ring's corner sticks in here
  }
}

// ---------- power box: wall plug, breaker, switch and the round transformer in one print, plus a screw-on lid ----------
// Local origin: transformer centre, on the wood. The box is on +x. Plug at -y, wires to the drives out at +x, switch + breaker in the lid.
// The parts' snap clips are broken, so nothing snaps: the plug's flange slides down a groove and the lid traps it,
// the breaker has its nut, the switch drops in from above.
tr_od = 111.13;  tr_ring = 31.58;               // measured; hole = 111.13 - 2 x 31.58 = 48
tr_r  = tr_od / 2 + 1.3;                        // inside of the round wall
tr_wall = 3;  tr_h = 30;  pw_floor = 4;       // the wall goes 3 cm up the transformer
pw_x0 = 58;  pw_x1 = 120;  pw_y = 50;  pw_t = 3;  pw_z = 75;   // box: outside in x, inside half length in y, wall, height without lid
pw_lid = 4;  pw_mid = (pw_x0 + pw_x1) / 2;
plug_body = [25.96, 19.20];                     // measured
plug_flange = [30.36, 23.44, 3.19];             // measured (width, height, thickness)
plug_z = pw_z - plug_flange[1] - 0.4;           // the flange stands here, its top just under the lid
plug_lip = 2;  plug_gap = plug_flange[2] + 0.7;  plug_in = 2.4;    // wall in front of the flange, groove, wall behind it
pw_y0 = -pw_y - plug_in - plug_gap - plug_lip;  // outside of the plug wall
sw_hole = [22, 28.2];                           // body 21.43 x 25.88 + room for clip stubs; the 25.29 x 31.06 rim covers it
sw_x = 78;  sw_y = -4;  brk_x = 105;  brk_y = -4;  brk_d = 10.5;  brk_body = [13.05, 28.01];  // side by side; breaker neck is 10 mm
// 120 V outlet for the USB charger, in the lid at the end away from the wall plug, ground hole towards the switch
out_y = 32;  out_face = [26.74, 26.83];  out_hole = [24, 21.9];   // face measured; body 23.31 (over the clip stubs) x 21.31 measured
out_bev = 0.45;  out_ft = 2.4;  out_scr = 21;                     // frame that holds it: slope of the rim's bevel (from photos), thickness, screws from the middle
pw_post = 10;  pw_tap = 4.4;                    // corner posts; an M5 screw cuts its own thread
pw_foot = 14;  pw_out = [44, 11];            // 5 x 3 wires to the drives + 2 to the 12 V board, two slots side by side
// Removable wall under the plug: stands in a groove at the bottom, two M4 x 16 screws at the top.
door_t = 3;  door_w = 57.4;  door_z = [4.3, 45.3];  door_y = pw_y0 + 2;   // thickness, width, bottom and top, outer face (2 mm inside the box's outside)
door_rec = [58, 3.4];                       // recess: width, depth from the door's outer face
door_scr = [23, 40.5];  door_tap = 3.4;     // screws: distance from the middle, height
door_open = [[-26.5, 8], [26.5, 8], [26.5, 27.5], [18, 36], [18, 38], [14, 42], [-14, 42], [-18, 38], [-18, 36], [-26.5, 27.5]];   // way in, seen from outside
function pw_screws() = [for (x = [pw_x0 + pw_t + pw_post / 2, pw_x1 - pw_t - pw_post / 2], y = [-pw_y + pw_post / 2, pw_y - pw_post / 2]) [x, y]];
module foot_tab() {     // along +x, its root at x = 0; #10 wood screw
    difference() {
        hull() { translate([-4, -9, 0]) cube([4, 18, 6]); translate([pw_foot - 7, 0, 0]) cylinder(d = 14, h = 6); }
        translate([pw_foot - 7, 0, -1]) cylinder(d = m5, h = 9);
    }
}
module power_box() {
    difference() {
        union() {
            cylinder(r = tr_r + tr_wall, h = pw_floor + tr_h, $fn = 160);
            translate([pw_x0, pw_y0, 0]) cube([pw_x1 - pw_x0, pw_y + pw_t - pw_y0, pw_z]);
            translate([30, -46, 0]) cube([pw_x0 - 29, 92, pw_floor + tr_h]);      // ties the round wall to the box
            for (s = [-1, 1]) {
                rotate(180 + s * 45) translate([tr_r + tr_wall, 0, 0]) foot_tab();
                translate([pw_x1, s * 36, 0]) foot_tab();
            }
        }
        translate([0, 0, pw_floor]) cylinder(r = tr_r, h = BIGZ, $fn = 160);
        translate([0, 0, -1]) cylinder(d = 9, h = 20);                 // the transformer's own middle bolt, into the wood
        difference() {                                                // inside of the box, corner posts left standing
            translate([pw_x0 + pw_t, -pw_y, pw_floor]) cube([pw_x1 - pw_x0 - 2 * pw_t, 2 * pw_y, BIGZ]);
            for (p = pw_screws()) if (p[1] > 0) translate([p[0] - pw_post / 2, p[1] - pw_post / 2, 0]) cube([pw_post, pw_post, BIGZ]);
            for (s = [-1, 1]) translate([pw_mid, -pw_y + pw_post, 0]) rotate([90, 0, 0]) linear_extrude(pw_post)   // posts by the door start higher up, sloped so they print without support
                polygon([[s * 28.1, 25.9], [s * 18, 36], [s * 18, BIGZ], [s * 28.1, BIGZ]]);
        }
        translate([pw_mid, 0, 0]) {   // removable wall: way in, recess with a sloped ceiling, screw holes
            translate([0, -pw_y + 0.01, 0]) rotate([90, 0, 0]) linear_extrude(20) polygon(door_open);
            translate([-door_rec[0] / 2, 0, 0]) rotate([90, 0, 90]) linear_extrude(door_rec[0]) polygon([[door_y + door_rec[1], 4], [door_y, 4], [door_y, 6.5],
                [pw_y0 - 1, 6.5], [pw_y0 - 1, 45.5 + door_y + door_rec[1] - pw_y0 + 1], [door_y + door_rec[1], 45.5]]);
            for (s = [-1, 1]) translate([s * door_scr[0], -pw_y + 11, door_scr[1]]) rotate([90, 0, 0]) cylinder(d = door_tap, h = 20);
        }
        for (p = pw_screws()) translate([p[0], p[1], pw_z - 22]) cylinder(d = pw_tap, h = 40);
        translate([pw_x0 - 8, -19, 52]) cube([pw_t + 9, 38, BIGZ]);     // transformer wires drop in here, the lid closes it
        // plug, open at the top: body, flange groove, window for the cord
        cz = plug_z + plug_flange[1] / 2;
        translate([pw_mid - plug_body[0] / 2 - 0.8, -pw_y - plug_in - 1, cz - plug_body[1] / 2 - 1]) cube([plug_body[0] + 1.6, plug_in + 2, BIGZ]);
        translate([pw_mid - plug_flange[0] / 2 - 0.5, -pw_y - plug_in - plug_gap, plug_z]) cube([plug_flange[0] + 1, plug_gap, BIGZ]);
        translate([pw_mid - plug_flange[0] / 2 + 1.7, pw_y0 - 1, plug_z + 1.7]) cube([plug_flange[0] - 3.4, plug_lip + 2, BIGZ]);
        // wires to the drives leave low on the side away from the transformer; 11 mm high, so fingers stay out
        for (s = [0, 1]) mirror([0, s, 0]) translate([pw_x1 - pw_t - 1, 1.5, 8]) cube([pw_t + 2, pw_out[0] / 2 - 1.5, pw_out[1]]);
    }
}
module power_door() {   // in place; prints lying on its outer face
    translate([pw_mid, door_y + door_t, 0]) rotate([90, 0, 0]) difference() {
        translate([-door_w / 2, door_z[0], 0]) cube([door_w, door_z[1] - door_z[0], door_t]);
        for (s = [-1, 1]) translate([s * door_scr[0], door_scr[1], -1]) cylinder(d = 4.5, h = 9);
    }
}
module power_lid() {    // underside at z = pw_z
    translate([0, 0, pw_z]) difference() {
        union() {
            translate([pw_x0, pw_y0, 0]) cube([pw_x1 - pw_x0, pw_y + pw_t - pw_y0, pw_lid]);
            for (s = [-1, 1]) translate([pw_mid + s * out_scr, out_y, -10]) cylinder(d = 9, h = 11);   // screw posts for the outlet's frame
        }
        translate([pw_mid - out_hole[0] / 2, out_y - out_hole[1] / 2, -1]) cube([out_hole[0], out_hole[1], 9]);
        for (s = [-1, 1]) translate([pw_mid + s * out_scr, out_y, -11]) cylinder(d = door_tap, h = 20);
        for (p = pw_screws()) translate([p[0], p[1], -1]) cylinder(d = m5, h = 9);
        translate([sw_x - sw_hole[0] / 2, sw_y - sw_hole[1] / 2, -1]) cube([sw_hole[0], sw_hole[1], 9]);
        translate([brk_x, brk_y, -1]) cylinder(d = brk_d, h = 9);
        translate([brk_x - brk_body[0] / 2 - 0.4, brk_y - brk_body[1] / 2 - 0.4, -1]) cube([brk_body[0] + 0.8, brk_body[1] + 0.8, 2]);  // stops it turning
    }
}
module outlet_frame() {   // sits on the lid round the outlet's rim; leans in over the rim's bevel, so the outlet can't be pulled out
    translate([pw_mid, out_y, pw_z + pw_lid]) difference() {
        union() {
            translate([-out_face[0] / 2 - 2.8, -out_face[1] / 2 - 2.8, 0]) cube([out_face[0] + 5.6, out_face[1] + 5.6, out_ft]);
            translate([-out_scr - 5, -5, 0]) cube([2 * out_scr + 10, 10, out_ft]);
        }
        hull() for (z = [-0.01, out_ft + 0.01]) translate([0, 0, z]) linear_extrude(0.001)
            square([for (i = [0, 1]) out_face[i] + 0.6 - 2 * out_bev * z], center = true);
        for (s = [-1, 1]) translate([s * out_scr, 0, -1]) cylinder(d = 4.5, h = 9);
    }
}
BIGZ = 200;

// ---------- holder for the 4 five-way lever nuts that feed the drives, on the wood beside the last drive ----------
// Local frame: x along the lever nuts, z = 0 on the wood. Two side by side, two deep, standing up with the wires out of the top.
wago = [30, 8.4, 18.6];                         // WAGO 221-415 data sheet: width, thickness, depth (wire side to back)
wg_fit = [0.6, 0.5];                            // clearance: width, thickness
wg_wall = 2;  wg_mid = 1.6;  wg_base = 3;  wg_wall_h = 12;   // walls end low enough for the short link wires to cross over
wg_tab = 12;  wg_lip = 1.2;                     // snap tab in the middle of each outer wall: width, how far its lip reaches in
wg_foot = 14;  wg_foot_t = 4;
wg_p = [wago[0] + wg_fit[0], wago[1] + wg_fit[1]];
wg_x = wg_p[0] + 1.5 * wg_wall;  wg_y = wg_p[1] + wg_mid / 2 + wg_wall;    // half the size of the block
wg_pos = [drive_x0 + 4 * pitch + 20 + 6 + wg_y, drive_y0 + drive_d - 52];  // beside the last drive, near its terminal end, turned 90 deg
module lever_holder() {
  difference() {
    union() {
      translate([-wg_x, -wg_y, 0]) cube([2 * wg_x, 2 * wg_y, wg_base + wg_wall_h]);
      for (s = [0, 1]) mirror([s, 0, 0]) hull() {
        translate([wg_x - 1, -wg_y, 0]) cube([1, 2 * wg_y, wg_foot_t]);
        translate([wg_x + wg_foot - 7, 0, 0]) cylinder(d = 14, h = wg_foot_t);
      }
    }
    for (sx = [0, 1], sy = [0, 1]) mirror([sx, 0, 0]) mirror([0, sy, 0]) {
      translate([wg_wall / 2, wg_mid / 2, wg_base]) cube([wg_p[0], wg_p[1], 50]);
      translate([wg_wall / 2 + wg_p[0] / 2 - wg_tab / 2 - 1, wg_y - wg_wall - 0.01, wg_base]) cube([wg_tab + 2, wg_wall + 1, 50]);   // gap for the snap tab
    }
    for (s = [-1, 1]) translate([s * (wg_x + wg_foot - 7), 0, -1]) cylinder(d = m5, h = 9);    // #10 wood screw
  }
  top = wg_base + wago[2] - 0.2;                // the lip's slope starts here and presses on the lever nut's edge
  for (sx = [0, 1], sy = [0, 1]) mirror([sx, 0, 0]) mirror([0, sy, 0])
    translate([wg_wall / 2 + wg_p[0] / 2 - wg_tab / 2, wg_y - wg_wall, 0]) rotate([90, 0, 90]) linear_extrude(wg_tab)
      polygon([[0, wg_base - 0.01], [wg_wall, wg_base - 0.01], [wg_wall, top + 3], [0.4, top + 3], [-wg_lip, top + wg_lip + 0.2], [-wg_lip, top + wg_lip], [0, top]]);
}
module v_transformer() translate([0, 0, pw_floor]) color("Peru") rotate_extrude($fn = 96)
    translate([tr_od / 2 - tr_ring, 0]) offset(r = 8) offset(delta = -8) square([tr_ring, 50]);   // 50 high: estimated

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
module v_console()    rotate(con_turn) translate([console_xy[0], console_xy[1], 0]) control_console();

module boxes() {   // bought parts as plain boxes (the viewer draws these in more detail)
  color("BurlyWood") translate([plat[0], plat[2], -18]) cube([plat[1] - plat[0], plat[3] - plat[2], 18]);
  color("SlateGray") translate([conv[0], conv[1], 0]) cube([conv[2], conv[3], conv[4]]);
  color("DarkSlateGray") for (k = [0:4]) translate([drive_x0 + k * pitch - 20, drive_y0, 0]) cube([40, drive_d, drive_h]);
  rotate(con_turn) color("Black") translate([tb6600[0], tb6600[1], 0]) cube([tb6600[2], tb6600[3], tb6600[4]]);
  rotate(con_turn) color("White") translate([bboard[0], bboard[1], 0]) cube([bboard[2], bboard[3], 10]);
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
  }
  boxes();
}

if (part == "assembly") assembly();
else if (part == "servo_drive") translate([0, 0, drive_end]) rotate([180, 0, 0]) servo_drive(true);      // motor end down
else if (part == "fit_test") fit_test();
else if (part == "cube_fit_test") cube_fit_test();
else if (part == "top_fit_test") top_fit_test();
else if (part == "servo_bracket") translate([0, 0, -bracket_front]) rotate([0, -90, 0]) servo_bracket();  // plate face down
else if (part == "servo_bracket_top") translate([0, 0, -bracket_front]) rotate([0, -90, 0]) servo_bracket(true);
else if (part == "bracket_stop") translate([0, 0, 25]) rotate([90, 0, 0]) translate([-stop_x, 0, 0]) bracket_stop();   // on its side
else if (part == "lock_wedge") translate([0, 0, 20]) rotate([90, 0, 0]) translate([-foot_rear, 0, -wedge_raise]) lock_wedge();
else if (part == "motor_cradle") translate([0, 0, crad_top]) rotate([180, 0, 0]) motor_cradle();         // plate down
else if (part == "base_ring") base_ring();
else if (part == "top_bridge") translate([0, 0, bridge_top]) rotate([180, 0, 0]) top_bridge();              // top face down
else if (part == "control_console") rotate([180 - con_tilt, 0, 0]) translate([0, 0, -con_h0]) control_console(); // panel face down
else if (part == "power_box") power_box();
else if (part == "power_lid") translate([0, 0, pw_z + pw_lid]) rotate([180, 0, 0]) power_lid();           // top face down
else if (part == "power_door") translate([0, 0, -door_y]) rotate([90, 0, 0]) power_door();
else if (part == "outlet_frame") translate([0, 0, -pw_z - pw_lid]) outlet_frame();
else if (part == "lever_holder") lever_holder();
else if (part == "v_lever_holder") lever_holder();
else if (part == "v_outlet_frame") outlet_frame();
else if (part == "v_power_box") power_box();
else if (part == "v_power_lid") power_lid();
else if (part == "v_power_door") power_door();
else if (part == "v_transformer") v_transformer();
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
  ",\"drive_d\":", drive_d, ",\"drive_h\":", drive_h, ",\"room\":", room, ",\"con_turn\":", con_turn, ",\"tb6600\":", tb6600, ",\"bboard\":", bboard,
  ",\"console_xy\":", console_xy, ",\"con_w\":", con_w, ",\"con_run\":", con_run, ",\"con_top\":", con_top, ",\"con_h0\":", con_h0,
  ",\"tr_r\":", tr_r, ",\"tr_wall\":", tr_wall, ",\"tr_od\":", tr_od, ",\"tr_ring\":", tr_ring, ",\"pw_floor\":", pw_floor, ",\"pw_x\":", [pw_x0, pw_x1], ",\"pw_y\":", pw_y, ",\"pw_y0\":", pw_y0,
  ",\"sw_x\":", sw_x, ",\"brk_x\":", brk_x, ",\"out_y\":", out_y, ",\"out_hole\":", out_hole, ",\"out_face\":", out_face, ",\"out_ft\":", out_ft, ",\"out_scr\":", out_scr, ",\"door_w\":", door_w, ",\"door_z\":", door_z, ",\"pw_t\":", pw_t, ",\"pw_z\":", pw_z, ",\"pw_lid\":", pw_lid, ",\"pw_mid\":", pw_mid, ",\"wg_pos\":", wg_pos, ",\"wg_x\":", wg_x, ",\"wg_y\":", wg_y, ",\"wg_foot\":", wg_foot, ",\"wg_base\":", wg_base, ",\"wg_p\":", wg_p, ",\"wg_wall\":", wg_wall, ",\"wg_mid\":", wg_mid, ",\"wago\":", wago, ",\"tb_nut\":", tb_nut, ",\"joy_hole_d\":", joy_hole_d, ",\"joy_holes\":", joy_holes, ",\"sw_y\":", sw_y, ",\"sw_hole\":", sw_hole, ",\"brk_y\":", brk_y, ",\"brk_d\":", brk_d,
  ",\"plug_z\":", plug_z, ",\"plug_flange\":", plug_flange, ",\"plug_in\":", plug_in, ",\"plug_gap\":", plug_gap,
  ",\"con_tilt\":", con_tilt, ",\"lcd_v\":", lcd_v, ",\"lcd_u\":", lcd_u, ",\"joy_u\":", joy_u, ",\"con_gap\":", con_gap, ",\"tb_gap\":", tb_gap, ",\"tb_y\":", tb_y, ",\"tb_len\":", tb_len, ",\"tb_slots\":", tb_slots, ",\"con_t\":", con_t, ",\"con_pillar\":", con_pillar, ",\"con_win\":", con_win, ",\"joy_standoff\":", joy_standoff, ",\"joy_v\":", joy_v, "}"));
