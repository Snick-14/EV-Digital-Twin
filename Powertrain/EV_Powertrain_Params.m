function p = EV_Powertrain_Params()
%EV_POWERTRAIN_PARAMS  Parameters for the EV powertrain model (Member 1).
%   p = EV_Powertrain_Params() returns a struct of numeric parameters.
%   Units follow the team standard: s, m/s, Nm, rpm, W, V, A, degC.
%   This file is codegen-safe (numeric fields only), so the Simulink
%   MATLAB Function block can call it.
%
%   PARAMETER SOURCE
%   ------------------------------------------------------------------
%   Vehicle, motor, drivetrain and battery-voltage values are the
%   project specification in Parameters/Common_Parameters.m (the
%   Integration_Interface rule: "All modules must use
%   Common_Parameters.m"). They are copied here as plain numbers to keep
%   the file codegen-safe. test_EV_Powertrain checks that they still
%   match Common_Parameters.m whenever that file is on the MATLAB path.
%   Lines marked [MODULE] are Member 1 modelling assumptions that
%   Common_Parameters.m does not define.

% ---------------- Environment ----------------
p.g        = 9.81;     % gravity [m/s^2]
p.rho_air  = 1.225;    % air density [kg/m^3]

% ---------------- Vehicle body ----------------
p.m_veh    = 1900;     % vehicle mass [kg]                    (Common: vehicle.mass)
p.k_rot    = 1.05;     % rotating-mass factor [-]             [MODULE]
p.Crr      = 0.010;    % rolling resistance coefficient [-]   (Common: vehicle.rollingResistance)
p.Cd       = 0.28;     % aerodynamic drag coefficient [-]     (Common: vehicle.dragCoefficient)
p.A_front  = 2.30;     % frontal area [m^2]                   (Common: vehicle.frontalArea)
p.r_wheel  = 0.32;     % wheel radius [m]                     (Common: vehicle.wheelRadius)

% ---------------- Transmission ----------------
p.G_ratio  = 9;        % single-speed reduction ratio [-]     (Common: motor.gearRatio)
p.eta_gear = 0.96;     % drivetrain efficiency [-]            (Common: motor.drivetrainEfficiency)

% ---------------- Traction motor (PMSM) ----------------
p.T_max        = 300;      % peak motor torque [Nm]          (Common: motor.peakTorque)
p.P_max        = 150e3;    % peak motor power [W]            (Common: motor.maxPower)
p.rpm_max      = 12000;    % max motor speed [rpm]           (Common: motor.maxRPM)
p.T_regen_max  = 200;      % max regen torque magnitude [Nm] [MODULE]
p.P_regen_max  = 32e3;     % max regen power [W] = battery maxChargeCurrent 80 A x 400 V (Common)
p.v_regen_min  = 1.5;      % below this speed regen fades out [m/s]
p.Kt           = 0.80;     % torque constant [Nm/A_rms]      [MODULE]

% Motor loss model: P_loss = k_cu*T^2 + k_fe*w + k_wind*w^3 + P_m0
p.k_cu     = 0.020;    % copper-loss coefficient [W/Nm^2]
p.k_fe     = 1.5;      % iron-loss coefficient [W/(rad/s)]
p.k_wind   = 1.0e-6;   % windage/friction coefficient [W/(rad/s)^3]
p.P_m0     = 100;      % constant loss while motor is active [W]

% ---------------- Inverter (3-phase IGBT VSI) ----------------
p.V_dc_nom = 400;      % nominal battery voltage [V]          (Common: battery.nominalVoltage)
p.f_sw     = 10e3;     % switching frequency [Hz]
p.E_sw_ref = 0.020;    % Eon+Eoff per switch at reference point [J]
p.I_sw_ref = 400;      % reference current for E_sw_ref [A]
p.V_sw_ref = 400;      % reference voltage for E_sw_ref [V]
p.R_cond   = 1.5e-3;   % equivalent conduction resistance per phase [Ohm]
p.P_inv0   = 30;       % gate-driver/control constant loss [W]

% ---------------- Simulation ----------------
p.dt       = 1.0;      % default sample time [s]
end
