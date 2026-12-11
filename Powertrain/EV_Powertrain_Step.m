function s = EV_Powertrain_Step(speed_mps, accel_mps2, grade_rad, V_dc_V, p)
%EV_POWERTRAIN_STEP  One time-step of the EV powertrain (scalar inputs).
%   s = EV_Powertrain_Step(speed_mps, accel_mps2, grade_rad, V_dc_V, p)
%   This is the core physics. It is used both by EV_Powertrain_Model.m
%   (MATLAB) and by the MATLAB Function block in Powertrain_Subsystem.slx
%   (Simulink), so the two always give the same answer. Codegen-safe.
%
%   Sign convention: positive torque/power = traction (battery discharging),
%   negative = regenerative braking (battery charging).

v = max(speed_mps, 0);
a = accel_mps2;

% ===== 1. Vehicle dynamics (road-load forces) =====
moving  = (v > 0.01) || (a > 0);
F_roll  = p.m_veh * p.g * p.Crr * cos(grade_rad) * double(moving);
F_aero  = 0.5 * p.rho_air * p.Cd * p.A_front * v^2;
F_grade = p.m_veh * p.g * sin(grade_rad);
F_acc   = p.m_veh * p.k_rot * a;
F_trac  = F_roll + F_aero + F_grade + F_acc;          % required tractive force [N]

T_wheel = F_trac * p.r_wheel;                         % wheel torque [Nm]
P_wheel = F_trac * v;                                 % wheel power [W]

% ===== 2. Motor speed =====
w_motor   = v / p.r_wheel * p.G_ratio;                % [rad/s]
motor_rpm = w_motor * 60 / (2*pi);                    % [rpm]
w_safe    = max(w_motor, 1e-3);

% ===== 3. Motor torque request through the gearbox =====
if T_wheel >= 0
    T_req = T_wheel / (p.G_ratio * p.eta_gear);       % motoring: gear losses add
else
    T_req = T_wheel * p.eta_gear / p.G_ratio;         % braking: gear losses subtract
end

% ===== 4. Torque limits (constant torque / constant power) =====
T_drive_lim = min(p.T_max, p.P_max / w_safe);
if motor_rpm > p.rpm_max
    T_drive_lim = 0;
end
regen_fade  = min(1, v / p.v_regen_min);              % fade regen at low speed
T_regen_lim = min(p.T_regen_max, p.P_regen_max / w_safe) * regen_fade;

T_brake_fric = 0;                                     % friction brake at wheel [Nm] (<= 0)
if T_req >= 0
    T_motor = min(T_req, T_drive_lim);                % achievable motor torque
else
    T_motor = max(T_req, -T_regen_lim);
    T_brake_fric = T_wheel - T_motor * p.G_ratio / p.eta_gear;  % remainder (<= 0)
    T_brake_fric = min(T_brake_fric, 0);
end

% Saturation flags: traction AND regenerative braking
drive_limited  = double(T_req >= 0 && T_req > T_drive_lim + 1e-9);
regen_limited  = double(T_req <  0 && T_req < -T_regen_lim - 1e-9);
torque_limited = double(drive_limited > 0 || regen_limited > 0);

% Regenerative torque (motor side, <= 0) vs friction-brake torque (wheel side, <= 0)
T_regen_motor = min(T_motor, 0);                      % [Nm] at motor shaft
T_regen_wheel = T_regen_motor * p.G_ratio / p.eta_gear;  % [Nm] at wheel

% Achievable wheel torque / tractive force
if T_motor >= 0
    T_wheel_motor = T_motor * p.G_ratio * p.eta_gear; % motoring through gearbox
else
    T_wheel_motor = T_regen_wheel;
end
T_wheel_ach = T_wheel_motor + T_brake_fric;           % motor + friction brakes [Nm]
F_trac_ach  = T_wheel_ach / p.r_wheel;                % achievable tractive force [N]
F_motor_ach = T_wheel_motor / p.r_wheel;              % part delivered by the motor [N]

% ===== 5. Mechanical power and motor losses =====
P_mech = T_motor * w_motor;                           % [W]
active = double(abs(T_motor) > 1e-6 || w_motor > 1e-3);
P_motor_loss = p.k_cu * T_motor^2 + p.k_fe * w_motor + p.k_wind * w_motor^3 ...
             + p.P_m0 * active;
P_motor_elec = P_mech + P_motor_loss;                 % AC power into motor [W]

% ===== 6. Inverter losses (conduction + switching) =====
I_phase = abs(T_motor) / p.Kt;                        % phase current [A rms]
P_cond  = 3 * p.R_cond * I_phase^2;
P_sw    = 6 * p.f_sw * p.E_sw_ref * (I_phase / p.I_sw_ref) * (V_dc_V / p.V_sw_ref);
P_inv_loss = P_cond + P_sw + p.P_inv0 * active;

% ===== 7. DC side =====
P_dc = P_motor_elec + P_inv_loss;                     % power drawn from DC bus [W]
I_dc = P_dc / max(V_dc_V, 1);                         % DC current [A]

% Efficiencies (only meaningful when motoring)
eta_motor = 0; eta_inv = 0;
if P_mech > 1
    eta_motor = P_mech / P_motor_elec;
    eta_inv   = P_motor_elec / P_dc;
elseif P_mech < -1
    eta_motor = P_motor_elec / P_mech;
    eta_inv   = P_dc / P_motor_elec;
end

% ===== Output struct (team-standard units) =====
s.F_roll_N        = F_roll;
s.F_aero_N        = F_aero;
s.F_grade_N       = F_grade;
s.F_acc_N         = F_acc;
s.F_trac_N        = F_trac;        % = requested tractive force (kept for compatibility)
s.F_trac_req_N    = F_trac;        % requested by the drive cycle
s.F_trac_ach_N    = F_trac_ach;    % achievable (motor + friction brakes)
s.F_motor_ach_N   = F_motor_ach;   % achievable, motor only
s.T_wheel_Nm      = T_wheel;
s.T_wheel_ach_Nm  = T_wheel_ach;
s.P_wheel_W       = P_wheel;
s.T_motor_req_Nm  = T_req;         % requested motor torque
s.motor_torque_Nm = T_motor;       % achievable (delivered) motor torque
s.T_regen_Nm      = T_regen_motor; % regenerative torque at motor shaft (<= 0)
s.T_regen_wheel_Nm = T_regen_wheel;% regenerative torque at wheel (<= 0)
s.motor_rpm       = motor_rpm;
s.motor_speed_radps = w_motor;
s.P_mech_W        = P_mech;
s.P_motor_loss_W  = P_motor_loss;
s.P_motor_elec_W  = P_motor_elec;
s.I_phase_A       = I_phase;
s.P_inv_loss_W    = P_inv_loss;
s.P_dc_W          = P_dc;
s.I_dc_A          = I_dc;
s.T_brake_fric_Nm = T_brake_fric;
s.eta_motor       = eta_motor;
s.eta_inv         = eta_inv;
s.torque_limited  = torque_limited;
s.drive_limited   = drive_limited;
s.regen_limited   = regen_limited;
end
