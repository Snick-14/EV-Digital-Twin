%% TEST_EV_POWERTRAIN  Test script for Member 1 (EV Powertrain Modelling)
% Run from this folder:  >> test_EV_Powertrain
% What it does:
%   1. Runs the MATLAB model on the NEDC drive cycle
%   2. Runs automatic checks (pass/fail printed in the Command Window)
%   3. Runs a full-throttle 0-100 km/h performance test
%   4. Runs a constant-speed and a hill-climb test
%   5. Runs regenerative-braking, torque-saturation, battery-voltage-input
%      and sign-convention tests
%   6. Builds and runs Powertrain_Subsystem.slx and compares it with MATLAB
%      separately for traction and for regenerative braking
%   7. Saves all graphs as PNG in ./figures and results in Powertrain_Test_Results.mat
% It does NOT clear your workspace or close your figures. Its own figures
% are tagged 'EV_PT_test' and only those are replaced on a re-run.

close(findall(0, 'Type', 'figure', 'Tag', 'EV_PT_test'));   % only our own old figures
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
cd(here); addpath(here);
figDir = fullfile(here, 'figures');
if ~exist(figDir, 'dir'), mkdir(figDir); end

p = EV_Powertrain_Params();
checks = struct('name', {}, 'passed', {}, 'detail', {});

%% ===== Test 1: NEDC drive cycle =====
[t, v] = EV_Drive_Cycle('NEDC', p.dt);
out = EV_Powertrain_Model(t, v, p);

fprintf('\n===== NEDC RESULTS =====\n');
fprintf('Distance            : %.2f km\n', out.total_distance_km);
fprintf('Net DC energy       : %.1f Wh\n', out.E_dc_Wh);
fprintf('Regenerated energy  : %.1f Wh\n', out.E_regen_Wh);
fprintf('Motor losses        : %.1f Wh\n', out.E_motor_loss_Wh);
fprintf('Inverter losses     : %.1f Wh\n', out.E_inv_loss_Wh);
fprintf('Consumption         : %.1f Wh/km\n', out.consumption_Wh_per_km);
fprintf('Peak motor torque   : %.1f Nm\n', out.max_motor_torque_Nm);
fprintf('Peak motor speed    : %.0f rpm\n', out.max_motor_rpm);
fprintf('Peak DC power       : %.1f kW\n', out.max_P_dc_W/1e3);

checks(end+1) = mkcheck('No NaN/Inf in outputs', ...
    all(isfinite([out.motor_torque_Nm; out.motor_rpm; out.P_dc_W; out.I_dc_A])), '');
checks(end+1) = mkcheck('NEDC distance ~ 11.0 km (+/-3%)', ...
    abs(out.total_distance_km - 11.0) / 11.0 < 0.03, sprintf('%.3f km', out.total_distance_km));
checks(end+1) = mkcheck('Motor torque within limits', ...
    all(out.motor_torque_Nm <= p.T_max + 1e-6) && all(out.motor_torque_Nm >= -p.T_regen_max - 1e-6), '');
checks(end+1) = mkcheck('Motor speed within limit', all(out.motor_rpm <= p.rpm_max), '');
checks(end+1) = mkcheck('Consumption plausible (80-250 Wh/km)', ...
    out.consumption_Wh_per_km > 80 && out.consumption_Wh_per_km < 250, ...
    sprintf('%.1f Wh/km', out.consumption_Wh_per_km));
checks(end+1) = mkcheck('Losses never negative', ...
    all(out.P_motor_loss_W >= 0) && all(out.P_inv_loss_W >= 0), '');
traction = out.P_mech_W > 1000;
checks(end+1) = mkcheck('DC power > mech power when motoring', ...
    all(out.P_dc_W(traction) > out.P_mech_W(traction)), '');
checks(end+1) = mkcheck('Regen present during braking', out.E_regen_Wh > 0, ...
    sprintf('%.1f Wh', out.E_regen_Wh));
checks(end+1) = mkcheck('Cycle followed (no traction torque saturation)', ...
    ~any(out.drive_limited), sprintf('%d samples drive-limited', sum(out.drive_limited)));
fprintf('Regen-limited samples: %d (friction brakes cover the rest)\n', sum(out.regen_limited));
brk = out.F_trac_req_N < 0;
checks(end+1) = mkcheck('Braking: regen + friction = requested force', ...
    all(abs(out.F_trac_ach_N(brk) - out.F_trac_req_N(brk)) < 1e-6), '');

%% ===== Test 1a: Parameters match the project specification =====
cp_file = fullfile(here, '..', 'Parameters', 'Common_Parameters.m');
if ~exist('Common_Parameters', 'file') && exist(cp_file, 'file')
    addpath(fileparts(cp_file));
end
if exist('Common_Parameters', 'file')
    cp = Common_Parameters();
    pairs = {p.m_veh, cp.vehicle.mass; p.r_wheel, cp.vehicle.wheelRadius; ...
             p.Cd, cp.vehicle.dragCoefficient; p.A_front, cp.vehicle.frontalArea; ...
             p.Crr, cp.vehicle.rollingResistance; p.rho_air, cp.vehicle.airDensity; ...
             p.G_ratio, cp.motor.gearRatio; p.eta_gear, cp.motor.drivetrainEfficiency; ...
             p.T_max, cp.motor.peakTorque; p.P_max, cp.motor.maxPower; ...
             p.rpm_max, cp.motor.maxRPM; p.V_dc_nom, cp.battery.nominalVoltage; ...
             p.P_regen_max, cp.battery.maxChargeCurrent * cp.battery.nominalVoltage};
    same = cellfun(@(a, b) abs(a - b) <= 1e-9*max(1, abs(b)), pairs(:,1), pairs(:,2));
    checks(end+1) = mkcheck('Parameters match Common_Parameters.m', all(same), ...
        sprintf('%d/%d values match', sum(same), numel(same)));
else
    fprintf('Common_Parameters.m not on the path: parameter cross-check skipped.\n');
end

%% ===== Test 1b: Sign convention (+ discharge / - charge) =====
checks(end+1) = mkcheck('Sign: P_dc and I_dc always have the same sign', ...
    all(sign(out.P_dc_W) == sign(out.I_dc_A)), '');
checks(end+1) = mkcheck('Sign: strong regen gives negative P_dc and I_dc', ...
    all(out.P_dc_W(out.P_mech_W < -5000) < 0) && all(out.I_dc_A(out.P_mech_W < -5000) < 0), '');
checks(end+1) = mkcheck('Sign: traction gives positive P_dc and I_dc', ...
    all(out.P_dc_W(out.P_mech_W > 0) > 0) && all(out.I_dc_A(out.P_mech_W > 0) > 0), '');
checks(end+1) = mkcheck('Regen torque <= 0 and friction torque <= 0', ...
    all(out.T_regen_Nm <= 0) && all(out.T_brake_fric_Nm <= 0), '');

%% ===== Test 2: Full-throttle acceleration (vehicle performance) =====
perf = wot_acceleration(p);
fprintf('\n===== PERFORMANCE =====\n');
fprintf('0-100 km/h          : %.2f s\n', perf.t_0_100_s);
fprintf('Top speed (sim)     : %.1f km/h\n', perf.v_top_kmh);
checks(end+1) = mkcheck('0-100 km/h between 5 and 15 s', ...
    perf.t_0_100_s > 5 && perf.t_0_100_s < 15, sprintf('%.2f s', perf.t_0_100_s));

%% ===== Test 3: Constant speed 60 km/h, flat and 5% grade =====
tc = (0:1:300).';
vc = 60/3.6 * ones(size(tc));
out_flat = EV_Powertrain_Model(tc, vc, p, 0);
out_hill = EV_Powertrain_Model(tc, vc, p, atan(0.05));
fprintf('\n===== CONSTANT 60 km/h =====\n');
fprintf('Flat  : P_dc = %.2f kW, torque = %.1f Nm\n', out_flat.P_dc_W(end)/1e3, out_flat.motor_torque_Nm(end));
fprintf('5%% up : P_dc = %.2f kW, torque = %.1f Nm\n', out_hill.P_dc_W(end)/1e3, out_hill.motor_torque_Nm(end));
checks(end+1) = mkcheck('Hill climb needs more power than flat', ...
    out_hill.P_dc_W(end) > out_flat.P_dc_W(end), '');
% hand-check of road load at 60 km/h
vv = 60/3.6;
F_hand = p.m_veh*p.g*p.Crr + 0.5*p.rho_air*p.Cd*p.A_front*vv^2;
checks(end+1) = mkcheck('Road load matches hand calculation', ...
    abs(out_flat.F_trac_N(end) - F_hand) < 1e-6, sprintf('%.2f N', F_hand));

%% ===== Test 4: Regenerative braking (hard stop from 100 km/h) =====
tb = (0:0.1:12).';
vb = max(100/3.6 - 3.0*tb, 0);                 % ~0.3 g deceleration
out_brk = EV_Powertrain_Model(tb, vb, p);
fprintf('\n===== REGEN BRAKING (100 km/h -> 0 at 3 m/s^2) =====\n');
fprintf('Regen energy        : %.1f Wh\n', out_brk.E_regen_Wh);
fprintf('Friction-brake energy: %.1f Wh\n', out_brk.E_fric_brake_Wh);
fprintf('Peak regen torque   : %.1f Nm (limit %d)\n', min(out_brk.motor_torque_Nm), p.T_regen_max);
fprintf('Regen-limited samples: %d\n', out_brk.n_regen_limited);
checks(end+1) = mkcheck('Regen test: regen saturation detected', ...
    any(out_brk.regen_limited), sprintf('%d samples', out_brk.n_regen_limited));
checks(end+1) = mkcheck('Regen test: torque_limited also flags regen', ...
    isequal(out_brk.torque_limited > 0, (out_brk.drive_limited | out_brk.regen_limited) > 0), '');
checks(end+1) = mkcheck('Regen test: regen torque within limit', ...
    all(out_brk.T_regen_Nm >= -p.T_regen_max - 1e-6), '');
checks(end+1) = mkcheck('Regen test: friction brakes used when regen saturates', ...
    all(out_brk.T_brake_fric_Nm(out_brk.regen_limited > 0) < 0), '');
checks(end+1) = mkcheck('Regen test: achieved = requested braking force', ...
    max(abs(out_brk.F_trac_ach_N - out_brk.F_trac_req_N)) < 1e-6, '');
checks(end+1) = mkcheck('Regen test: battery charged (E_regen > 0, I_dc < 0)', ...
    out_brk.E_regen_Wh > 0 && any(out_brk.I_dc_A < 0), sprintf('%.1f Wh', out_brk.E_regen_Wh));

%% ===== Test 5: Traction saturation (demand above motor capability) =====
ts = (0:0.1:10).';
vs = min(6.0*ts, 130/3.6);                     % 6 m/s^2 is more than the motor can give
out_sat = EV_Powertrain_Model(ts, vs, p);
checks(end+1) = mkcheck('Traction test: drive saturation detected', ...
    any(out_sat.drive_limited), sprintf('%d samples', out_sat.n_drive_limited));
lim = out_sat.drive_limited > 0;
checks(end+1) = mkcheck('Traction test: achievable force < requested when limited', ...
    all(out_sat.F_trac_ach_N(lim) < out_sat.F_trac_req_N(lim)), '');
checks(end+1) = mkcheck('Traction test: requested torque > delivered when limited', ...
    all(out_sat.T_motor_req_Nm(lim) > out_sat.motor_torque_Nm(lim)), '');

%% ===== Test 6: Battery terminal voltage input (per-sample, from Member 2) =====
V_prof = linspace(400, 300, numel(t)).';       % falling terminal voltage
out_V  = EV_Powertrain_Model(t, v, p, 0, V_prof);
fprintf('\n===== BATTERY VOLTAGE INPUT =====\n');
fprintf('V_dc 400 -> 300 V   : %.1f Wh/km (vs %.1f at %.0f V)\n', ...
    out_V.consumption_Wh_per_km, out.consumption_Wh_per_km, p.V_dc_nom);
checks(end+1) = mkcheck('Voltage test: per-sample V_dc used', ...
    isequal(out_V.V_dc_V, V_prof), '');
checks(end+1) = mkcheck('Voltage test: I_dc = P_dc / V_dc at every sample', ...
    max(abs(out_V.I_dc_A - out_V.P_dc_W ./ V_prof)) < 1e-9, '');
checks(end+1) = mkcheck('Voltage test: same mechanical result as fixed voltage', ...
    max(abs(out_V.motor_torque_Nm - out.motor_torque_Nm)) < 1e-9, '');
out_Vc = EV_Powertrain_Model(t, v, p, 0, p.V_dc_nom*ones(size(t)));
checks(end+1) = mkcheck('Voltage test: constant vector = scalar input', ...
    max(abs(out_Vc.P_dc_W - out.P_dc_W)) < 1e-9, '');
bad_len_caught = false;
try, EV_Powertrain_Model(t, v, p, 0, V_prof(1:end-1)); catch, bad_len_caught = true; end
checks(end+1) = mkcheck('Voltage test: wrong-length V_dc rejected', bad_len_caught, '');

%% ===== Plots =====
f = figure('Tag', 'EV_PT_test', 'Name', 'Drive cycle', 'Position', [100 100 900 500]);
subplot(2,1,1); plot(t, v*3.6, 'LineWidth', 1.2); grid on;
ylabel('Speed [km/h]'); title('NEDC drive cycle');
subplot(2,1,2); plot(t, out.accel_mps2, 'LineWidth', 1.0); grid on;
ylabel('Acceleration [m/s^2]'); xlabel('Time [s]');
savefig_png(f, figDir, '01_drive_cycle');

f = figure('Tag', 'EV_PT_test', 'Name', 'Forces', 'Position', [100 100 900 500]);
plot(t, out.F_roll_N, t, out.F_aero_N, t, out.F_acc_N, t, out.F_trac_N, 'LineWidth', 1.1);
grid on; legend('Rolling', 'Aerodynamic', 'Inertial (m·a)', 'Total tractive', 'Location', 'best');
xlabel('Time [s]'); ylabel('Force [N]'); title('Road-load forces, NEDC');
savefig_png(f, figDir, '02_forces');

f = figure('Tag', 'EV_PT_test', 'Name', 'Motor', 'Position', [100 100 900 500]);
subplot(2,1,1); plot(t, out.motor_torque_Nm, 'LineWidth', 1.1); grid on;
ylabel('Torque [Nm]'); title('Motor torque (negative = regen)');
subplot(2,1,2); plot(t, out.motor_rpm, 'LineWidth', 1.1); grid on;
ylabel('Speed [rpm]'); xlabel('Time [s]'); title('Motor speed');
savefig_png(f, figDir, '03_motor_torque_rpm');

f = figure('Tag', 'EV_PT_test', 'Name', 'Power', 'Position', [100 100 900 500]);
plot(t, out.P_mech_W/1e3, t, out.P_dc_W/1e3, t, out.P_motor_loss_W/1e3, t, out.P_inv_loss_W/1e3, 'LineWidth', 1.1);
grid on; legend('Mechanical', 'DC (battery side)', 'Motor loss', 'Inverter loss', 'Location', 'best');
xlabel('Time [s]'); ylabel('Power [kW]'); title('Power flow, NEDC');
savefig_png(f, figDir, '04_power_flow');

f = figure('Tag', 'EV_PT_test', 'Name', 'Operating points', 'Position', [100 100 800 550]);
rpm_env = linspace(1, p.rpm_max, 400);
w_env = rpm_env*2*pi/60;
T_env = min(p.T_max, p.P_max ./ w_env);
T_reg = -min(p.T_regen_max, p.P_regen_max ./ w_env);
plot(rpm_env, T_env, 'k-', rpm_env, T_reg, 'k--', 'LineWidth', 1.5); hold on;
scatter(out.motor_rpm, out.motor_torque_Nm, 12, out.P_mech_W/1e3, 'filled');
cb = colorbar; ylabel(cb, 'Mechanical power [kW]');
grid on; xlabel('Motor speed [rpm]'); ylabel('Torque [Nm]');
legend('Drive limit', 'Regen limit', 'NEDC operating points', 'Location', 'best');
title('Motor operating points vs torque-speed envelope');
savefig_png(f, figDir, '05_torque_speed_envelope');

f = figure('Tag', 'EV_PT_test', 'Name', 'Efficiency & current', 'Position', [100 100 900 500]);
subplot(2,1,1);
eta_m = out.eta_motor; eta_m(eta_m == 0) = NaN;
eta_i = out.eta_inv;   eta_i(eta_i == 0) = NaN;
plot(t, eta_m*100, '.', t, eta_i*100, '.'); grid on; ylim([60 100]);
ylabel('Efficiency [%]'); legend('Motor', 'Inverter', 'Location', 'best'); title('Instantaneous efficiency');
subplot(2,1,2); plot(t, out.I_dc_A, 'LineWidth', 1.1); grid on;
ylabel('DC current [A]'); xlabel('Time [s]'); title('Battery/DC-link current (+ discharge, - charge)');
savefig_png(f, figDir, '06_efficiency_current');

f = figure('Tag', 'EV_PT_test', 'Name', 'Energy', 'Position', [100 100 900 450]);
yyaxis left;  plot(t, out.E_dc_cum_Wh, 'LineWidth', 1.3); ylabel('Cumulative DC energy [Wh]');
yyaxis right; plot(t, out.distance_m/1000, 'LineWidth', 1.3); ylabel('Distance [km]');
grid on; xlabel('Time [s]'); title(sprintf('Energy use: %.1f Wh/km', out.consumption_Wh_per_km));
savefig_png(f, figDir, '07_energy_distance');

f = figure('Tag', 'EV_PT_test', 'Name', 'Acceleration test', 'Position', [100 100 900 450]);
subplot(1,2,1); plot(perf.t, perf.v*3.6, 'LineWidth', 1.3); grid on;
xlabel('Time [s]'); ylabel('Speed [km/h]');
title(sprintf('Full throttle: 0-100 km/h in %.2f s', perf.t_0_100_s));
subplot(1,2,2); plot(perf.t, perf.T_motor, 'LineWidth', 1.3); grid on;
xlabel('Time [s]'); ylabel('Motor torque [Nm]'); title('Motor torque during WOT');
savefig_png(f, figDir, '08_acceleration_performance');

f = figure('Tag', 'EV_PT_test', 'Name', 'Regen braking test', 'Position', [100 100 900 600]);
subplot(3,1,1); plot(tb, vb*3.6, 'LineWidth', 1.2); grid on; ylabel('Speed [km/h]');
title('Hard braking 100 \rightarrow 0 km/h: regen vs friction');
subplot(3,1,2); plot(tb, out_brk.T_regen_wheel_Nm, tb, out_brk.T_brake_fric_Nm, ...
    tb, out_brk.T_wheel_Nm, 'k--', 'LineWidth', 1.1); grid on;
ylabel('Wheel torque [Nm]'); legend('Regen', 'Friction', 'Requested', 'Location', 'best');
subplot(3,1,3); plot(tb, out_brk.I_dc_A, 'LineWidth', 1.1); grid on;
ylabel('I_{dc} [A]'); xlabel('Time [s]');
savefig_png(f, figDir, '10_regen_braking');

%% ===== Simulink test (traction AND regen, time-varying V_dc) =====
sl = struct('ran', false);
if license('test', 'Simulink') && exist('new_system', 'file')
    try
        build_Powertrain_Subsystem();          % backs up any existing .slx
        % (a) NEDC with a time-varying battery voltage
        [sl.nedc, e1] = compare_simulink(t, v, out_V.accel_mps2, V_prof, out_V, p);
        % (b) hard regen braking
        [sl.brake, e2] = compare_simulink(tb, vb, out_brk.accel_mps2, ...
            p.V_dc_nom*ones(size(tb)), out_brk, p);
        sl.ran = true;
        fprintf('\n===== SIMULINK vs MATLAB =====\n');
        prt = @(nm, e) fprintf('%-6s traction: |dT|=%.3g Nm |dPdc|=%.3g W | regen: |dT|=%.3g Nm |dPdc|=%.3g W |dTfric|=%.3g Nm\n', ...
            nm, e.trac_T, e.trac_P, e.regen_T, e.regen_P, e.fric);
        prt('NEDC', e1); prt('Brake', e2);
        tolT = 0.5; tolP = 50;
        checks(end+1) = mkcheck('Simulink = MATLAB, traction (NEDC, varying V_dc)', ...
            e1.trac_T < tolT && e1.trac_P < tolP, sprintf('%.3g Nm / %.3g W', e1.trac_T, e1.trac_P));
        checks(end+1) = mkcheck('Simulink = MATLAB, regen (NEDC)', ...
            e1.regen_T < tolT && e1.regen_P < tolP, sprintf('%.3g Nm / %.3g W', e1.regen_T, e1.regen_P));
        checks(end+1) = mkcheck('Simulink = MATLAB, regen + friction (hard braking)', ...
            e2.regen_T < tolT && e2.regen_P < tolP && e2.fric < tolT, ...
            sprintf('%.3g Nm / %.3g W / %.3g Nm', e2.regen_T, e2.regen_P, e2.fric));
        checks(end+1) = mkcheck('Simulink regen_limited flag matches MATLAB', e2.flag_match, '');
        sl.errors = struct('nedc', e1, 'brake', e2);

        f = figure('Tag', 'EV_PT_test', 'Name', 'Simulink vs MATLAB', 'Position', [100 100 900 700]);
        subplot(3,1,1); plot(t, out_V.motor_torque_Nm, 'b-', sl.nedc.time_s, sl.nedc.motor_torque_Nm, 'r--', 'LineWidth', 1.1); grid on;
        ylabel('Torque [Nm]'); legend('MATLAB', 'Simulink'); title('Simulink verification: NEDC, V_{dc} 400\rightarrow300 V');
        subplot(3,1,2); plot(t, out_V.P_dc_W/1e3, 'b-', sl.nedc.time_s, sl.nedc.P_dc_W/1e3, 'r--', 'LineWidth', 1.1); grid on;
        ylabel('P_{dc} [kW]'); legend('MATLAB', 'Simulink');
        subplot(3,1,3); plot(tb, out_brk.motor_torque_Nm, 'b-', sl.brake.time_s, sl.brake.motor_torque_Nm, 'r--', ...
            tb, out_brk.T_brake_fric_Nm, 'b-.', sl.brake.time_s, sl.brake.T_brake_fric_Nm, 'm:', 'LineWidth', 1.1); grid on;
        ylabel('Torque [Nm]'); xlabel('Time [s]'); title('Hard braking: regen and friction');
        legend('Motor (MATLAB)', 'Motor (Simulink)', 'Friction (MATLAB)', 'Friction (Simulink)', 'Location', 'best');
        savefig_png(f, figDir, '09_simulink_vs_matlab');
    catch ME
        warning('Simulink test failed: %s', ME.message);
        checks(end+1) = mkcheck('Simulink model runs', false, ME.message);
    end
else
    fprintf('\nSimulink not available, so the Simulink test was skipped.\n');
end

%% ===== Summary & save =====
fprintf('\n===== TEST SUMMARY =====\n');
for k = 1:numel(checks)
    st = 'PASS'; if ~checks(k).passed, st = 'FAIL'; end
    fprintf('[%s] %s %s\n', st, checks(k).name, checks(k).detail);
end
nFail = sum(~[checks.passed]);
fprintf('%d of %d checks passed.\n', numel(checks) - nFail, numel(checks));

results.params      = p;
results.nedc        = out;
results.performance = perf;
results.const60_flat = out_flat;
results.const60_hill5pct = out_hill;
results.regen_braking = out_brk;
results.traction_saturation = out_sat;
results.battery_voltage_input = out_V;
results.simulink    = sl;
results.checks      = checks;
results.created     = datestr(now);
save(fullfile(here, 'Powertrain_Test_Results.mat'), 'results');
fprintf('Saved Powertrain_Test_Results.mat and PNG files in %s\n', figDir);

%% ===== Local functions =====
function [r, e] = compare_simulink(t, v, a, Vdc, ref, p)
% Run Powertrain_Subsystem.slx on (t, v, a, Vdc) and compare with MATLAB ref.
in = Simulink.SimulationInput('Powertrain_Subsystem');
dt = t(2) - t(1);
in = in.setVariable('sim_dt', dt);
in = in.setVariable('sim_tend', t(end));
in = in.setVariable('sim_speed', [t v]);
in = in.setVariable('sim_accel', [t a]);
in = in.setVariable('sim_grade', 0);
in = in.setVariable('sim_Vdc', [t Vdc]);
so = sim(in);
r.time_s = so.tout;
names = {'motor_torque_Nm','motor_rpm','P_dc_W','I_dc_A','T_regen_Nm', ...
         'T_brake_fric_Nm','F_trac_ach_N','regen_limited'};
for k = 1:numel(names), r.(names{k}) = so.(['sl_' names{k}])(:); end
ml = @(fn) interp1(t, ref.(fn), r.time_s);
dT = abs(r.motor_torque_Nm - ml('motor_torque_Nm'));
dP = abs(r.P_dc_W - ml('P_dc_W'));
dF = abs(r.T_brake_fric_Nm - ml('T_brake_fric_Nm'));
Tml = ml('motor_torque_Nm');
tr = Tml > 1e-6; rg = Tml < -1e-6;
mx = @(x, m) max([0; x(m)]);
e.trac_T  = mx(dT, tr);  e.trac_P  = mx(dP, tr);
e.regen_T = mx(dT, rg);  e.regen_P = mx(dP, rg);
e.fric    = max(dF);
e.flag_match = isequal(r.regen_limited > 0, round(ml('regen_limited')) > 0);
e.n_traction = sum(tr); e.n_regen = sum(rg);
end

function c = mkcheck(name, passed, detail)
c = struct('name', name, 'passed', logical(passed), 'detail', detail);
end

function savefig_png(f, figDir, name)
fn = fullfile(figDir, [name '.png']);
try
    exportgraphics(f, fn, 'Resolution', 150);   % R2020a+
catch
    saveas(f, fn);
end
end

function perf = wot_acceleration(p)
% Full-throttle (wide-open throttle) acceleration on flat road, explicit Euler.
dt = 0.01; tend = 60;
n = round(tend/dt) + 1;
t = (0:n-1).' * dt; v = zeros(n,1); Tm = zeros(n,1);
for i = 1:n-1
    w = v(i)/p.r_wheel*p.G_ratio;
    T = min(p.T_max, p.P_max/max(w, 1e-3));
    if w*60/(2*pi) >= p.rpm_max, T = 0; end
    F_drive = T*p.G_ratio*p.eta_gear/p.r_wheel;
    F_res = p.m_veh*p.g*p.Crr + 0.5*p.rho_air*p.Cd*p.A_front*v(i)^2;
    a = (F_drive - F_res)/(p.m_veh*p.k_rot);
    v(i+1) = max(v(i) + a*dt, 0);
    Tm(i) = T;
end
Tm(end) = Tm(end-1);
idx = find(v >= 100/3.6, 1);
perf.t = t; perf.v = v; perf.T_motor = Tm;
if isempty(idx), perf.t_0_100_s = NaN; else, perf.t_0_100_s = t(idx); end
perf.v_top_kmh = max(v)*3.6;
end
