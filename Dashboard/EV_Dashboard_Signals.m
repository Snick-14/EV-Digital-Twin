function s = EV_Dashboard_Signals(res, prm)
%EV_DASHBOARD_SIGNALS  Turn the integration results into dashboard signals.
%   s = EV_Dashboard_Signals(res)
%   s = EV_Dashboard_Signals(res, prm)   % prm.wheelRadius [m], prm.gearRatio [-]
%
%   res : struct saved in Dashboard_Integration_Data.mat (fields out, bat)
%   s   : struct of column vectors (one value per time sample)
%
%   Assumptions (from Integration_Interface.m and Common_Parameters.m):
%     res.out.speed is vehicle speed in m/s (Member 1 'vehicle_speed_mps')
%     wheel radius 0.32 m, gear ratio 9 (used if prm is not given)
%     Motor mechanical power = DC traction power - inverter loss - motor loss
%     Battery sign convention: + discharge, - charge (regen)

if nargin < 2 || isempty(prm), prm = struct(); end
if ~isfield(prm, 'wheelRadius'), prm.wheelRadius = 0.32; end
if ~isfield(prm, 'gearRatio'),   prm.gearRatio   = 9;    end

o = res.out;  b = res.bat;
col = @(x) double(x(:));
s.time_s   = col(o.time);
n = numel(s.time_s);
s.speed_mps = col(o.speed);
if isscalar(s.speed_mps), s.speed_mps = s.speed_mps * ones(n, 1); end
s.speed_kmh = 3.6 * s.speed_mps;

wWheel       = s.speed_mps / prm.wheelRadius;                 % rad/s
s.wheel_radps = wWheel;
wMotor       = wWheel * prm.gearRatio;                        % rad/s
s.motor_rpm  = wMotor * 60 / (2*pi);

Pdc   = getf(o, 'P_dc_traction', n);
Pml   = getf(o, 'motor_loss', n);
Pil   = getf(o, 'inverter_loss', n);
Preg  = getf(o, 'regen_power', n);
Treg  = getf(o, 'regen_torque', n);

Ptrac = max(Pdc - Pil - Pml, 0);                             % shaft power, traction
s.motor_power_kW  = (Ptrac - Preg) / 1000;                   % - when regenerating
Ttrac = Ptrac ./ max(wMotor, 1);
s.motor_torque_Nm = Ttrac - abs(Treg);                        % - when regenerating
s.regen_power_kW  = Preg / 1000;
s.friction_brake_kW = getf(o, 'friction_brake_power', n) / 1000;

s.motor_eff_pct    = 100 * getf(o, 'motor_efficiency', n);
s.inverter_eff_pct = 100 * getf(o, 'inverter_efficiency', n);

s.soc_pct   = col(b.SOC);
s.soh_pct   = col(b.SOH_estimate);
s.temp_C    = col(b.temperature);
s.voltage_V = col(b.voltage);
s.current_A = col(b.current);
s.batt_power_kW = col(b.battery_power) / 1000;

s.P_baseline_kW  = getf(o, 'P_battery_baseline', n) / 1000;
s.P_optimized_kW = getf(o, 'P_battery_optimized', n) / 1000;
s.E_recovered_Wh = getf(o, 'recovered_energy', n);

% Member 1 (powertrain) outputs, when the integration runner has added them
% (res.pt from Integration/Run_EV_Digital_Twin.m) and the speed profile is
% a real one. On a constant-speed profile the derived values above are kept,
% because they follow Member 3's power signal.
s.source = 'derived from Member 3 power and speed';
if isfield(res, 'pt') && (max(s.speed_mps) - min(s.speed_mps)) > 0.1 && numel(res.pt.motor_rpm) == n
    s.motor_rpm       = double(res.pt.motor_rpm(:));
    s.motor_torque_Nm = double(res.pt.motor_torque_Nm(:));
    s.motor_power_kW  = double(res.pt.motor_mechanical_power_W(:)) / 1000;
    s.speed_mps       = double(res.pt.vehicle_speed_mps(:));
    s.speed_kmh       = 3.6 * s.speed_mps;
    s.wheel_radps     = s.speed_mps / prm.wheelRadius;
    s.source = 'Member 1 powertrain model (res.pt)';
end

% Drive mode per sample: 1 traction, -1 regen, 0 coast/idle
s.mode = zeros(n, 1);
s.mode(Ptrac > 100) = 1;
s.mode(Preg > 100)  = -1;

% Scalars
s.energy_saving_pct = double(o.energy_saving_pct);
s.energy_saving_Wh  = double(o.energy_saving_Wh);
s.recovered_Wh      = double(o.energy_recovered_total_Wh);
s.whkm_baseline     = double(o.Wh_per_km_baseline);
s.whkm_optimized    = double(o.Wh_per_km_optimized);
s.distance_km       = double(o.distance_km);
s.converged         = isfield(res, 'converged') && logical(res.converged);
s.gearRatio = prm.gearRatio;  s.wheelRadius = prm.wheelRadius;
end

function x = getf(st, f, n)
if isfield(st, f), x = double(st.(f)(:)); else, x = zeros(n, 1); end
if isscalar(x), x = x * ones(n, 1); end
end
