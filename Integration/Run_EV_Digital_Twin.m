function R = Run_EV_Digital_Twin(opts)
%RUN_EV_DIGITAL_TWIN  Integrate Member 1 (powertrain) with Members 2 and 3.
%
%   R = Run_EV_Digital_Twin()            % run from anywhere inside the project
%   R = Run_EV_Digital_Twin(struct('makePlots', false))
%
%   Steps (following Integration/Integration_Interface.m):
%     1. Load Common_Parameters and the interface contract.
%     2. Load the Member 2/3 results (Dashboard/Dashboard_Integration_Data.mat).
%     3. Run the Member 1 powertrain model on the SAME speed profile, using
%        Member 2's battery terminal voltage at every sample.
%     4. Convert Member 1 outputs to the contract names and validate every
%        contract field (exists, one value per sample, finite).
%     5. Cross-check Member 1's battery power against Member 3's.
%     6. Produce the contract input for Member 2 (time_s, battery_power_W)
%        on a standard drive cycle (NEDC), for a re-run with a real cycle.
%     7. Save:
%          Dashboard/Dashboard_Integration_Data_v2.mat  (res + res.pt)
%          Results/Integrated_Results.mat
%          Results/Battery_Input_NEDC.mat               (for Member 2)
%          Results/Integration_Report.txt
%          Results/figures/*.png
%   The original Dashboard_Integration_Data.mat is not changed.

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'makePlots'), opts.makePlots = true; end

root = fileparts(fileparts(mfilename('fullpath')));       % EV_Digital_Twin_Final
addpath(fullfile(root, 'Parameters'), fullfile(root, 'Integration'), ...
        fullfile(root, 'Powertrain'), fullfile(root, 'Dashboard'));
resDir = fullfile(root, 'Results');  figDir = fullfile(resDir, 'figures');
if ~exist(figDir, 'dir'), mkdir(figDir); end

log = {};
say = @(varargin) fprintf([varargin{1} '\n'], varargin{2:end});
note = @(txt) txt;

% ---------------- 1. parameters and contract ----------------
cp = Common_Parameters();
contract = Integration_Interface();
p = EV_Powertrain_Params();
say('===== EV DIGITAL TWIN INTEGRATION =====');

% ---------------- 2. Member 2/3 results ----------------
d = load(fullfile(root, 'Dashboard', 'Dashboard_Integration_Data.mat'), 'res');
res = d.res;
t = double(res.out.time(:));
n = numel(t);
v = double(res.out.speed(:));  if isscalar(v), v = v * ones(n, 1); end
V = double(res.bat.voltage(:));
say('Member 2/3 data: %d samples, %.0f s, speed %.1f..%.1f m/s', n, t(end), min(v), max(v));
speedConstant = (max(v) - min(v)) < 1e-6;
if speedConstant
    log{end+1} = sprintf(['WARNING: vehicle speed in Dashboard_Integration_Data.mat is constant ' ...
        '(%.1f m/s = %.1f km/h) for the whole run, but regenerative braking events are present. ' ...
        'Members 2 and 3 should re-run with a real drive cycle (input provided in ' ...
        'Results/Battery_Input_NEDC.mat).'], v(1), 3.6*v(1));
    say('%s', log{end});
end

% ---------------- 3. Member 1 on the same profile, with Member 2 voltage ----------------
out = EV_Powertrain_Model(t, v, p, 0, V);

% ---------------- 4. contract outputs + validation ----------------
pt = Powertrain_To_Contract(out, t, v);
[ok1, msg1] = Validate_Contract(contract.powertrain.outputs, pt, n);
[ok2, msg2] = Validate_Contract({'battery_power_W'}, pt, n);
say('Contract (Member 1 outputs): %s', msg1);
say('Contract (Member 2 input battery_power_W): %s', msg2);
log{end+1} = sprintf('Contract check, powertrain outputs: %s', msg1);
log{end+1} = sprintf('Contract check, battery input: %s', msg2);

% ---------------- 5. cross-check against Member 3 ----------------
P1 = pt.battery_power_W;
P3 = double(res.out.P_battery_baseline(:));
E1 = trapz(t, P1) / 3600;  E3 = trapz(t, P3) / 3600;
rmsdiff = sqrt(mean((P1 - P3).^2));
xc = struct('E_member1_Wh', E1, 'E_member3_baseline_Wh', E3, ...
            'energy_diff_pct', 100*(E1 - E3)/max(abs(E3), 1), 'rms_power_diff_kW', rmsdiff/1000);
say('Battery energy: Member 1 %.0f Wh vs Member 3 baseline %.0f Wh (%+.1f %%), RMS power difference %.1f kW', ...
    E1, E3, xc.energy_diff_pct, xc.rms_power_diff_kW);
log{end+1} = sprintf(['Cross-check: battery energy over the run, Member 1 = %.0f Wh, ' ...
    'Member 3 baseline = %.0f Wh (difference %+.1f %%, RMS power difference %.1f kW).'], ...
    E1, E3, xc.energy_diff_pct, xc.rms_power_diff_kW);
Froad = cp.vehicle.mass*cp.vehicle.gravity*cp.vehicle.rollingResistance + ...
        0.5*cp.vehicle.airDensity*cp.vehicle.dragCoefficient*cp.vehicle.frontalArea*mean(v)^2;
xc.road_load_power_kW = Froad*mean(v)/1000;
xc.member3_mean_kW = mean(P3)/1000;  xc.member3_peak_kW = max(P3)/1000;
if abs(xc.energy_diff_pct) > 10
    log{end+1} = sprintf(['NOTE: Member 3''s battery power (mean %.1f kW, peak %.1f kW) is not ' ...
        'consistent with the saved speed signal. Holding %.1f km/h on a flat road needs only about ' ...
        '%.1f kW at the wheels with the Common_Parameters vehicle (1900 kg, Cd 0.28), so the speed ' ...
        'that Member 3 used internally is not the one saved in res.out.speed (stored as one uint8 ' ...
        'value). Members 2/3 should save the speed profile they actually used, or take ' ...
        'powertrain_outputs from Member 1 as the contract specifies.'], xc.member3_mean_kW, ...
        xc.member3_peak_kW, 3.6*mean(v), xc.road_load_power_kW);
    say('%s', log{end});
end

% ---------------- 6. Member 2 input on a real drive cycle ----------------
[tc, vc] = EV_Drive_Cycle('NEDC', cp.simulation.sampleTime);
outc = EV_Powertrain_Model(tc, vc, p);
ptc = Powertrain_To_Contract(outc, tc, vc);
battery_input = struct('time_s', ptc.time_s, 'battery_power_W', ptc.battery_power_W, ...
    'vehicle_speed_mps', ptc.vehicle_speed_mps, 'source', 'Member 1 EV_Powertrain_Model, NEDC', ...
    'sign_convention', '+ discharge / - charge (regen)');
save(fullfile(resDir, 'Battery_Input_NEDC.mat'), 'battery_input');
say('NEDC for Member 2: %.1f km, %.1f Wh/km, peak %.1f kW, regen %.0f Wh', ...
    outc.total_distance_km, outc.consumption_Wh_per_km, max(outc.P_dc_W)/1000, outc.E_regen_Wh);
log{end+1} = sprintf(['Member 2 input on NEDC (Results/Battery_Input_NEDC.mat): %.1f km, ' ...
    '%.1f Wh/km, peak battery power %.1f kW, regenerated %.0f Wh.'], outc.total_distance_km, ...
    outc.consumption_Wh_per_km, max(outc.P_dc_W)/1000, outc.E_regen_Wh);

% ---------------- 7. save ----------------
res.pt = pt;
res.pt_info = struct('source', 'Member 1 EV_Powertrain_Model v1.1', ...
    'parameters', 'Common_Parameters.m', 'voltage_input', 'res.bat.voltage (Member 2)', ...
    'sign_convention', '+ traction / discharge, - regen / charge');
save(fullfile(root, 'Dashboard', 'Dashboard_Integration_Data_v2.mat'), 'res');

R = struct('powertrain', pt, 'powertrain_nedc', ptc, 'cross_check', xc, ...
    'contract_ok', ok1 && ok2, 'speed_constant', speedConstant, 'log', {log});
R.summary = struct('n', n, 'duration_s', t(end), ...
    'motor_rpm_max', max(pt.motor_rpm), 'motor_torque_max_Nm', max(pt.motor_torque_Nm), ...
    'motor_torque_min_Nm', min(pt.motor_torque_Nm), 'P_mech_max_kW', max(pt.motor_mechanical_power_W)/1000, ...
    'nedc_Wh_per_km', outc.consumption_Wh_per_km, 'nedc_distance_km', outc.total_distance_km, ...
    'energy_saving_pct_member3', double(res.out.energy_saving_pct));
save(fullfile(resDir, 'Integrated_Results.mat'), 'R');

fid = fopen(fullfile(resDir, 'Integration_Report.txt'), 'w');
fprintf(fid, 'EV DIGITAL TWIN - INTEGRATION REPORT\n%s\n\n', datestr(now));
fprintf(fid, 'Samples: %d, duration %.0f s\n', n, t(end));
fprintf(fid, 'Member 1 on Member 2/3 profile: max %.0f rpm, torque %.1f..%.1f Nm, max shaft power %.1f kW\n', ...
    R.summary.motor_rpm_max, R.summary.motor_torque_min_Nm, R.summary.motor_torque_max_Nm, R.summary.P_mech_max_kW);
fprintf(fid, 'Member 3 energy saving: %.2f %%\n\n', R.summary.energy_saving_pct_member3);
for k = 1:numel(log), fprintf(fid, '- %s\n', log{k}); end
fclose(fid);

if opts.makePlots
    f = figure('Visible', 'off', 'Position', [100 100 1000 650]);
    subplot(2,1,1);
    plot(t, P3/1000, 'Color', [0.5 0.5 0.5], 'LineWidth', 1.2); hold on;
    plot(t, P1/1000, 'b', 'LineWidth', 1.4); hold off; grid on;
    ylabel('Battery power [kW]'); legend('Member 3 baseline', 'Member 1 (powertrain model)', 'Location', 'best');
    title('Cross-check: battery power on the integration speed profile');
    subplot(2,1,2);
    plot(tc, ptc.battery_power_W/1000, 'b', 'LineWidth', 1.1); grid on;
    xlabel('Time [s]'); ylabel('Battery power [kW]');
    title('Member 2 input on NEDC (+ discharge / - regen)');
    saveFig(f, fullfile(figDir, 'integration_power_crosscheck.png'));
    close(f);
end
say('Saved Dashboard_Integration_Data_v2.mat and Results/ (report, results, figures).');
end

function saveFig(f, fn)
try
    exportgraphics(f, fn, 'Resolution', 130);
catch
    saveas(f, fn);
end
end
