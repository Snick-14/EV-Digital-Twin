function out = EV_Powertrain_Model(time_s, speed_mps, p, grade_rad, V_dc_V)
%EV_POWERTRAIN_MODEL  Member 1: EV powertrain model over a full drive cycle.
%
%   out = EV_Powertrain_Model(time_s, speed_mps)
%   out = EV_Powertrain_Model(time_s, speed_mps, p, grade_rad, V_dc_V)
%
%   INPUTS
%     time_s     [N x 1] time vector                        [s]
%     speed_mps  [N x 1] vehicle speed profile              [m/s]
%     p          parameter struct (default EV_Powertrain_Params())
%     grade_rad  scalar or [N x 1] road grade               [rad] (default 0)
%     V_dc_V     scalar or [N x 1] DC-link/battery voltage  [V]
%                (default p.V_dc_nom). At integration pass the battery
%                terminal voltage from Member 2 as an [N x 1] vector, one
%                value per simulation sample. It must be finite and > 0.
%
%   OUTPUT  struct "out" with [N x 1] fields in team units:
%     time_s, speed_mps, accel_mps2, F_roll_N, F_aero_N, F_grade_N, F_acc_N,
%     F_trac_N (= F_trac_req_N), F_trac_req_N, F_trac_ach_N, F_motor_ach_N,
%     T_motor_req_Nm, motor_torque_Nm (achievable), motor_rpm,
%     motor_speed_radps, P_mech_W, P_motor_loss_W, P_inv_loss_W, P_dc_W,
%     I_dc_A, T_regen_Nm, T_regen_wheel_Nm, T_brake_fric_Nm, eta_motor,
%     eta_inv, torque_limited, drive_limited, regen_limited, distance_m
%   See README.md "Integration interface" for units and sign convention
%   (+ = traction / battery discharge, - = regen / battery charge).
%   plus scalar summary fields: total_distance_km, E_dc_Wh,
%     E_regen_Wh, consumption_Wh_per_km
%
%   Example:
%     [t, v] = EV_Drive_Cycle('NEDC', 1);
%     out = EV_Powertrain_Model(t, v);
%     plot(out.time_s, out.motor_torque_Nm)

if nargin < 3 || isempty(p),         p = EV_Powertrain_Params(); end
if nargin < 4 || isempty(grade_rad), grade_rad = 0;              end
if nargin < 5 || isempty(V_dc_V),    V_dc_V = p.V_dc_nom;        end

time_s    = time_s(:);
speed_mps = speed_mps(:);
N = numel(time_s);
if numel(speed_mps) ~= N
    error('EV_Powertrain_Model:size', 'time_s and speed_mps must have the same length.');
end
if isscalar(grade_rad), grade_rad = repmat(grade_rad, N, 1); end
if isscalar(V_dc_V),    V_dc_V    = repmat(V_dc_V,    N, 1); end
grade_rad = grade_rad(:);
V_dc_V    = V_dc_V(:);
if numel(grade_rad) ~= N
    error('EV_Powertrain_Model:size', 'grade_rad must be scalar or have the same length as time_s.');
end
if numel(V_dc_V) ~= N
    error('EV_Powertrain_Model:size', ...
        'V_dc_V must be scalar or one value per sample (%d), got %d.', N, numel(V_dc_V));
end
if any(~isfinite(V_dc_V)) || any(V_dc_V <= 0)
    error('EV_Powertrain_Model:Vdc', 'V_dc_V must be finite and positive at every sample.');
end

% Acceleration from the speed profile (central differences)
accel_mps2 = gradient(speed_mps, time_s);

% Pre-allocate the output fields
fields = {'F_roll_N','F_aero_N','F_grade_N','F_acc_N','F_trac_N', ...
          'F_trac_req_N','F_trac_ach_N','F_motor_ach_N','T_wheel_Nm','T_wheel_ach_Nm', ...
          'P_wheel_W','T_motor_req_Nm','motor_torque_Nm','T_regen_Nm','T_regen_wheel_Nm', ...
          'motor_rpm','motor_speed_radps','P_mech_W', ...
          'P_motor_loss_W','P_motor_elec_W','I_phase_A','P_inv_loss_W','P_dc_W', ...
          'I_dc_A','T_brake_fric_Nm','eta_motor','eta_inv', ...
          'torque_limited','drive_limited','regen_limited'};
out = struct();
out.time_s     = time_s;
out.speed_mps  = speed_mps;
out.accel_mps2 = accel_mps2;
out.grade_rad  = grade_rad;
out.V_dc_V     = V_dc_V;
for k = 1:numel(fields), out.(fields{k}) = zeros(N,1); end

% Time loop (same core function as the Simulink block)
for i = 1:N
    s = EV_Powertrain_Step(speed_mps(i), accel_mps2(i), grade_rad(i), V_dc_V(i), p);
    for k = 1:numel(fields)
        out.(fields{k})(i) = s.(fields{k});
    end
end

% Integrated quantities
out.distance_m        = cumtrapz(time_s, speed_mps);
out.E_dc_cum_Wh       = cumtrapz(time_s, out.P_dc_W) / 3600;
out.total_distance_km = out.distance_m(end) / 1000;
out.E_dc_Wh           = out.E_dc_cum_Wh(end);
out.E_traction_Wh     = trapz(time_s, max(out.P_dc_W, 0)) / 3600;
out.E_regen_Wh        = -trapz(time_s, min(out.P_dc_W, 0)) / 3600;
out.E_motor_loss_Wh   = trapz(time_s, out.P_motor_loss_W) / 3600;
out.E_inv_loss_Wh     = trapz(time_s, out.P_inv_loss_W) / 3600;
out.consumption_Wh_per_km = out.E_dc_Wh / max(out.total_distance_km, 1e-6);
out.max_motor_torque_Nm   = max(out.motor_torque_Nm);
out.max_motor_rpm         = max(out.motor_rpm);
out.max_P_dc_W            = max(out.P_dc_W);
out.n_drive_limited       = sum(out.drive_limited);
out.n_regen_limited       = sum(out.regen_limited);
out.E_fric_brake_Wh       = -trapz(time_s, out.T_brake_fric_Nm ./ p.r_wheel .* speed_mps) / 3600;
out.sign_convention = '+ traction / battery discharge, - regen / battery charge';
out.interface_version = '1.1';
out.units = 'time s | speed m/s | torque Nm | speed rpm | power W | voltage V | current A';
end
