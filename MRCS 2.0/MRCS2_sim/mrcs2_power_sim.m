% MRCS 2.0 power simulation, from the load side back to the wall (MATLAB version of mrcs2_power_sim.py).
% cube layer + coupler + rotor -> torque/speed -> motor current & copper loss -> drive DC bus capacitor
% -> diode bridge -> 240 V transformer (with its impedance) -> 120 V wall.
% Values marked ASSUMED are not on the spec sheets we have; replace them with the A6 datasheet / manual numbers.

p = struct();
% motor A6M60-400H2A1-M17
p.Kt = 1.27/2.8;          % N·m per A_rms = rated torque / rated current
p.T_use = 3.5;            % N·m used for moves (peak is 3.81)
p.J_rotor = 0.30e-4;      % kg·m^2  ASSUMED
p.R_ll = 3.0;             % ohm line-line  ASSUMED
p.w_max = 6000*2*pi/60;
% load
p.J_layer = 0.15e-4; p.J_coupler = 0.02e-4; p.T_fric = 0.05;
% drive A6-400RS
p.C_bus = 470e-6;         % ASSUMED
p.P_idle = 8; p.k_sw = 0.01; p.R_in = 0.5; p.V_diode = 1.0;
p.V_brake_on = 380; p.V_brake_off = 370; p.R_brake = 100; p.V_uv = 200;   % ASSUMED
% supply
p.V_wall = 120; p.ratio = 2; p.f = 60; p.R_src = 1.6; p.L_src = 3e-3;     % ASSUMED impedance
% solve
p.sequence = "R2 U2 B2 L2 F2 U' L2 R2 B2 R2 D B2 F L' F U2 F' R' D' L2 R'";
p.gap = 1.5e-3; p.t_start = 0.30; p.t_end = 0.70; p.dt = 5e-6;

r = simulate(p);
fprintf('Quarter turn %.1f ms, half turn %.1f ms, solve motion %.0f ms\n', r.t_q*1e3, r.t_h*1e3, r.t_motion*1e3);
fprintf('Motor peak current %.1f A, DC bus min %.0f V max %.0f V, brake energy %.1f J\n', r.I_mot_peak, r.vmin, r.vmax, r.E_brake);
show('Idle', r.idle, p); show('Solve avg', r.solve, p); show('Worst cycle', r.worst, p);

figure;
subplot(3,1,1); plot(r.t*1e3, r.v_rec); ylabel('|v| 240 V side (V)');
subplot(3,1,2); plot(r.t*1e3, r.i_rec); ylabel('transformer current (A)');
subplot(3,1,3); plot(r.t*1e3, r.vbus); ylabel('R drive DC bus (V)'); xlabel('time (ms)');

function show(label, w, p)
    fprintf('%-12s P = %5.0f W  I(240 V) = %4.2f A  S = %5.0f VA  PF = %4.2f  I(120 V wall) = %4.2f A\n', ...
        label, w(1), w(2), w(3), w(1)/w(3), w(2)*p.ratio);
end

function [alpha, ta, tc, wp] = profile(theta, J, p)
    alpha = (p.T_use - p.T_fric)/J;
    th = abs(theta); wp = sqrt(alpha*th);
    if wp <= p.w_max
        ta = sqrt(th/alpha); tc = 0;
    else
        wp = p.w_max; ta = wp/alpha; tc = (th - alpha*ta^2)/wp;
    end
end

function r = simulate(p)
    faces = 'UDRLFB'; opp = containers.Map({'U','D','R','L','F','B'}, {'D','U','L','R','B','F'});
    J = p.J_rotor + p.J_layer + p.J_coupler;
    dt = p.dt; n = round(p.t_end/dt);
    T = zeros(6,n); W = zeros(6,n);
    toks = split(p.sequence);
    % group opposite faces that follow each other into one simultaneous slot
    slots = {}; 
    for k = 1:numel(toks)
        tok = char(toks(k)); face = tok(1);
        if endsWith(tok,'2'), th = pi; elseif endsWith(tok,''''), th = -pi/2; else, th = pi/2; end
        if ~isempty(slots) && size(slots{end},1) == 1 && opp(slots{end}{1,1}) == face
            slots{end}(2,:) = {face, th};
        else
            slots{end+1} = {face, th}; %#ok<AGROW>
        end
    end
    t = p.t_start;
    for s = 1:numel(slots)
        slot = slots{s}; slot_dur = 0;
        for m = 1:size(slot,1)
            face = slot{m,1}; theta = slot{m,2};
            [alpha, ta, tc, wp] = profile(theta, J, p);
            dur = 2*ta + tc; slot_dur = max(slot_dur, dur);
            i0 = round(t/dt) + 1; tt = (0:round(dur/dt)-1)*dt;
            acc = alpha*(tt < ta) - alpha*(tt >= ta + tc);
            w = (tt < ta).*(alpha*tt) + (tt >= ta & tt < ta + tc)*wp + (tt >= ta + tc).*(wp - alpha*(tt - ta - tc));
            ax = find(faces == face);
            W(ax, i0:i0+numel(tt)-1) = sign(theta)*w;
            T(ax, i0:i0+numel(tt)-1) = sign(theta)*(J*acc + p.T_fric);
        end
        t = t + slot_dur + p.gap;
    end
    t_solve_end = t - p.gap;
    [~, ta, tc] = profile(pi/2, J, p); r.t_q = 2*ta + tc;
    [~, ta, tc] = profile(pi, J, p);   r.t_h = 2*ta + tc;

    I_mot = abs(T)/p.Kt;
    P_mc = T.*W + 1.5*p.R_ll*I_mot.^2;
    Vpk = p.V_wall*p.ratio*sqrt(2); w0 = 2*pi*p.f;
    R = p.R_src; L = p.L_src; Rin = p.R_in; C = p.C_bus; D = 1 + dt*R/L;
    V = (Vpk - 2*p.V_diode - 15)*ones(6,1); brake = false(6,1); E_brake = 0; i_s = 0;
    i_rec = zeros(1,n); v_rec = zeros(1,n); vbus = zeros(1,n); vmin = inf; vmax = 0;
    for k = 1:n
        vr = Vpk*abs(sin(w0*(k-1)*dt));
        thr = sort(V + 2*p.V_diode); B = i_s + dt/L*vr;
        if (B - dt/L*thr(1))/D <= 0
            i_s = 0; a = vr;
        else
            S = 0;
            for m = 1:6
                S = S + thr(m);
                a = (B/D + S/Rin)/(m/Rin + dt/(L*D));
                if m == 6 || a < thr(m+1), break; end
            end
            i_s = (B - dt/L*a)/D;
        end
        i_rec(k) = i_s; v_rec(k) = vr;
        ij = (i_s > 0)*max(0, a - V - 2*p.V_diode)/Rin;
        P = P_mc(:,k) + p.k_sw*I_mot(:,k).*V + p.P_idle;
        brake(V > p.V_brake_on) = true; brake(V < p.V_brake_off) = false;
        ib = brake.*V/p.R_brake; E_brake = E_brake + sum(V.*ib)*dt;
        V = V + dt/C*(ij - P./V - ib);
        if (k-1)*dt > p.t_start/2, vmin = min(vmin, min(V)); vmax = max(vmax, max(V)); end
        vbus(k) = V(3);
    end
    cyc = 1/p.f;
    win = @(t0,t1) [mean(v_rec(round(t0/dt)+1:round(t1/dt)).*i_rec(round(t0/dt)+1:round(t1/dt))), ...
                    sqrt(mean(i_rec(round(t0/dt)+1:round(t1/dt)).^2))];
    w = win(p.t_start - 3*cyc, p.t_start);         r.idle  = [w, p.V_wall*p.ratio*w(2)];
    w = win(p.t_start, t_solve_end + 3*cyc);       r.solve = [w, p.V_wall*p.ratio*w(2)];
    m = round(cyc/dt);
    pw = conv(v_rec.*i_rec, ones(1,m)/m, 'valid'); i2 = conv(i_rec.^2, ones(1,m)/m, 'valid');
    a0 = round(p.t_start/dt); b0 = round(t_solve_end/dt) - m;
    [~, kk] = max(i2(a0:b0)); kk = kk + a0 - 1;
    r.worst = [pw(kk), sqrt(i2(kk)), p.V_wall*p.ratio*sqrt(i2(kk))];
    r.t_motion = t_solve_end - p.t_start; r.I_mot_peak = max(I_mot(:));
    r.vmin = vmin; r.vmax = vmax; r.E_brake = E_brake;
    r.t = (0:n-1)*dt; r.i_rec = i_rec; r.v_rec = v_rec; r.vbus = vbus;
end
