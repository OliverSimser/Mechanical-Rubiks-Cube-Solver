"""MRCS 2.0 power simulation, from the load side back to the wall.

cube layer + coupler + rotor  ->  torque/speed  ->  motor current & copper loss  ->  drive DC bus (capacitor)
->  diode bridge  ->  240 V transformer (with its impedance)  ->  120 V wall.

Values marked ASSUMED are not on the spec sheets we have; replace them with the A6 datasheet / manual numbers.
"""
import math
import sys

import numpy as np

OPP = {'U': 'D', 'D': 'U', 'R': 'L', 'L': 'R', 'F': 'B', 'B': 'F'}
AXIS = {'U': 0, 'D': 1, 'R': 2, 'L': 3, 'F': 4, 'B': 5}


def params_400w():
    return dict(
        name="A6 400 W (baseline)",
        # motor A6M60-400H2A1-M17
        Kt=1.27 / 2.8,          # N·m per A_rms = rated torque / rated current
        T_peak=3.81,            # N·m
        T_use=3.5,              # N·m used for moves, a little under peak
        J_rotor=0.30e-4,        # kg·m² (0.30 kg·cm²)  ASSUMED
        R_ll=3.0,               # ohm, line-line winding resistance  ASSUMED
        w_max=6000 * 2 * math.pi / 60,
        # load
        J_layer=0.15e-4,        # one cube layer ~150 g·cm²
        J_coupler=0.02e-4,      # aluminium coupling + 8 mm shaft
        T_fric=0.05,            # cube turning friction, N·m
        # drive A6-400RS
        C_bus=470e-6,           # DC bus capacitor  ASSUMED
        P_idle=8.0,             # control board + fan, W  ASSUMED
        k_sw=0.01,              # switching loss = k_sw * I * Vbus
        R_in=0.5,               # diode bridge + internal input resistance, ohm
        V_diode=1.0,
        V_brake_on=380.0, V_brake_off=370.0, R_brake=100.0,
        V_uv=200.0,             # typical DC undervoltage alarm  ASSUMED
        # supply: 120 V wall -> 1:2 transformer -> 240 V
        V_wall=120.0, ratio=2.0, f=60.0,
        R_src=1.6, L_src=3e-3,  # transformer + wiring, referred to 240 V side  ASSUMED
        # solve
        sequence="R2 U2 B2 L2 F2 U' L2 R2 B2 R2 D B2 F L' F U2 F' R' D' L2 R'",
        gap=1.5e-3,             # RS485 command + in-position check between moves
        t_start=0.30, t_end=0.70, dt=5e-6,
    )


def variants():
    base = params_400w()
    out = [base]
    out.append({**base, "name": "400 W, heavier rotor 0.45 kg·cm²", "J_rotor": 0.45e-4})
    out.append({**base, "name": "400 W, smaller bus cap 330 µF", "C_bus": 330e-6})
    out.append({**base, "name": "400 W, weak converter (2x impedance)", "R_src": 3.2, "L_src": 6e-3})
    out.append({**base, "name": "A6 200 W (all values ASSUMED)", "Kt": 0.637 / 1.6, "T_peak": 1.91,
                "T_use": 1.75, "J_rotor": 0.18e-4, "R_ll": 6.0, "C_bus": 330e-6, "P_idle": 7.0})
    return out


def parse(seq):
    moves = []
    for tok in seq.split():
        ang = math.pi if tok.endswith('2') else (-math.pi / 2 if tok.endswith("'") else math.pi / 2)
        moves.append((tok[0], ang))
    return moves


def group_slots(moves):
    """Opposite faces back to back turn at the same time (R L, U D, F B)."""
    slots = []
    for face, ang in moves:
        if slots and len(slots[-1]) == 1 and OPP[slots[-1][0][0]] == face:
            slots[-1].append((face, ang))
        else:
            slots.append([(face, ang)])
    return slots


def profile(theta, J, p):
    alpha = (p["T_use"] - p["T_fric"]) / J
    th = abs(theta)
    wp = math.sqrt(alpha * th)
    if wp <= p["w_max"]:
        ta, tc = math.sqrt(th / alpha), 0.0
    else:
        wp = p["w_max"]
        ta = wp / alpha
        tc = (th - alpha * ta * ta) / wp
    return alpha, ta, tc, wp, math.copysign(1.0, theta)


def build_load(p):
    J = p["J_rotor"] + p["J_layer"] + p["J_coupler"]
    n = int(round(p["t_end"] / p["dt"]))
    T = np.zeros((6, n))
    W = np.zeros((6, n))
    t = p["t_start"]
    for slot in group_slots(parse(p["sequence"])):
        slot_dur = 0.0
        for face, theta in slot:
            alpha, ta, tc, wp, s = profile(theta, J, p)
            dur = 2 * ta + tc
            slot_dur = max(slot_dur, dur)
            i0 = int(round(t / p["dt"]))
            tt = np.arange(int(round(dur / p["dt"]))) * p["dt"]
            acc = np.where(tt < ta, alpha, np.where(tt < ta + tc, 0.0, -alpha))
            w = np.where(tt < ta, alpha * tt, np.where(tt < ta + tc, wp, wp - alpha * (tt - ta - tc)))
            ax = AXIS[face]
            W[ax, i0:i0 + len(tt)] = s * w
            T[ax, i0:i0 + len(tt)] = s * (J * acc + p["T_fric"])
        t += slot_dur + p["gap"]
    t_solve_end = t - p["gap"]
    _, ta_q, tc_q, wp_q, _ = profile(math.pi / 2, J, p)
    _, ta_h, tc_h, _, _ = profile(math.pi, J, p)
    return T, W, t_solve_end, 2 * ta_q + tc_q, 2 * ta_h + tc_h, wp_q, J


def simulate(p):
    T, W, t_solve_end, t_q, t_h, wp_q, J = build_load(p)
    dt, n = p["dt"], T.shape[1]
    I_mot = np.abs(T) / p["Kt"]
    P_mech_cu = T * W + 1.5 * p["R_ll"] * I_mot ** 2     # 3·I²·R_phase, R_phase = R_ll/2

    Vpk = p["V_wall"] * p["ratio"] * math.sqrt(2)
    w0 = 2 * math.pi * p["f"]
    R, L, Rin, C = p["R_src"], p["L_src"], p["R_in"], p["C_bus"]
    D = 1 + dt * R / L
    V = [Vpk - 2 * p["V_diode"] - 15.0] * 6
    brake = [False] * 6
    E_brake = 0.0
    i_s = 0.0
    i_rec = np.zeros(n)
    v_rec = np.zeros(n)
    vmin, vmax = [1e9] * 6, [0.0] * 6
    vbus0 = np.zeros(n)

    for k in range(n):
        vr = Vpk * abs(math.sin(w0 * k * dt))
        thr = sorted((V[j] + 2 * p["V_diode"], j) for j in range(6))
        B = i_s + dt / L * vr
        if (B - dt / L * thr[0][0]) / D <= 0.0:
            i_s, a = 0.0, vr
        else:
            S = 0.0
            for m in range(6):
                S += thr[m][0]
                a = (B / D + S / Rin) / ((m + 1) / Rin + dt / (L * D))
                if m == 5 or a < thr[m + 1][0]:
                    break
            i_s = (B - dt / L * a) / D
        i_rec[k], v_rec[k] = i_s, vr
        for j in range(6):
            ij = max(0.0, a - V[j] - 2 * p["V_diode"]) / Rin if i_s > 0 else 0.0
            P = P_mech_cu[j, k] + p["k_sw"] * I_mot[j, k] * V[j] + p["P_idle"]
            if V[j] > p["V_brake_on"]:
                brake[j] = True
            elif V[j] < p["V_brake_off"]:
                brake[j] = False
            ib = V[j] / p["R_brake"] if brake[j] else 0.0
            E_brake += V[j] * ib * dt
            V[j] += dt / C * (ij - P / V[j] - ib)
            if k * dt > p["t_start"] * 0.5:
                vmin[j] = min(vmin[j], V[j])
                vmax[j] = max(vmax[j], V[j])
        vbus0[k] = V[AXIS["R"]]

    def window(t0, t1):
        a, b = int(t0 / dt), int(t1 / dt)
        P = float(np.mean(v_rec[a:b] * i_rec[a:b]))
        Irms = float(np.sqrt(np.mean(i_rec[a:b] ** 2)))
        S = p["V_wall"] * p["ratio"] * Irms
        return P, Irms, S

    cyc = 1.0 / p["f"]
    idle = window(p["t_start"] - 3 * cyc, p["t_start"])
    # include 3 cycles after the last move so the capacitors' refill is counted
    solve = window(p["t_start"], t_solve_end + 3 * cyc)
    # worst single AC cycle during the solve
    m = int(round(cyc / dt))
    pw = np.convolve(v_rec * i_rec, np.ones(m) / m, mode="valid")
    i2 = np.convolve(i_rec ** 2, np.ones(m) / m, mode="valid")
    a, b = int(p["t_start"] / dt), int(t_solve_end / dt) - m
    kk = a + int(np.argmax(i2[a:b]))
    worst = (float(pw[kk]), float(math.sqrt(i2[kk])), p["V_wall"] * p["ratio"] * math.sqrt(i2[kk]))

    return dict(
        name=p["name"], J=J, t_q=t_q, t_h=t_h, rpm_q=wp_q * 60 / (2 * math.pi),
        t_motion=t_solve_end - p["t_start"],
        I_mot_peak=float(I_mot.max()),
        T_rms_axis=float(np.sqrt(np.mean(T[:, int(p["t_start"] / dt):int(t_solve_end / dt)] ** 2, axis=1)).max()),
        P_axis_peak=float(P_mech_cu.max()),
        vmin=min(vmin), vmax=max(vmax), E_brake=E_brake,
        idle=idle, solve=solve, worst=worst,
        i_peak_240=float(i_rec.max()), ratio=p["ratio"], V_uv=p["V_uv"],
        t=np.arange(n) * dt, i_rec=i_rec, v_rec=v_rec, vbus0=vbus0,
    )


def report(r):
    print(f"\n=== {r['name']} ===")
    print(f"Total inertia {r['J'] * 1e4:.2f} kg·cm²   quarter turn {r['t_q'] * 1e3:.1f} ms (peak {r['rpm_q']:.0f} rpm)"
          f"   half turn {r['t_h'] * 1e3:.1f} ms   solve motion {r['t_motion'] * 1e3:.0f} ms")
    print(f"Motor: peak current {r['I_mot_peak']:.1f} A   peak electrical power {r['P_axis_peak']:.0f} W"
          f"   busiest axis RMS torque {r['T_rms_axis']:.2f} N·m (rated 1.27)")
    print(f"Drive DC bus: min {r['vmin']:.0f} V  max {r['vmax']:.0f} V  (undervoltage alarm ~{r['V_uv']:.0f} V)"
          f"   braking resistor energy {r['E_brake']:.1f} J")
    for label, (P, I, S) in (("Idle", r["idle"]), ("Solve avg", r["solve"]), ("Worst cycle", r["worst"])):
        pf = P / S if S > 0 else float("nan")
        print(f"{label:12s} P = {P:6.0f} W   I(240 V) = {I:5.2f} A   S = {S:6.0f} VA   PF = {pf:4.2f}"
              f"   I(120 V wall) = {I * r['ratio']:5.2f} A")
    print(f"Peak instantaneous current from transformer (240 V side): {r['i_peak_240']:.1f} A")


if __name__ == "__main__":
    results = [simulate(p) for p in variants()]
    for r in results:
        report(r)
    if "--plot" in sys.argv:
        import matplotlib.pyplot as plt
        r = results[0]
        fig, ax = plt.subplots(3, 1, sharex=True, figsize=(10, 7))
        ax[0].plot(r["t"] * 1e3, r["v_rec"]); ax[0].set_ylabel("|v| 240 V side (V)")
        ax[1].plot(r["t"] * 1e3, r["i_rec"]); ax[1].set_ylabel("transformer current (A)")
        ax[2].plot(r["t"] * 1e3, r["vbus0"]); ax[2].set_ylabel("R drive DC bus (V)")
        ax[2].set_xlabel("time (ms)")
        plt.tight_layout(); plt.show()
