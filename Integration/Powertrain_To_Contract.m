function pt = Powertrain_To_Contract(out, time_s, speed_mps)
%POWERTRAIN_TO_CONTRACT  Map EV_Powertrain_Model output to the interface contract names.
%   pt = Powertrain_To_Contract(out, time_s, speed_mps)
%
%   Contract (Integration_Interface.m, MODULE 1 outputs):
%     acceleration_mps2, tractive_force_N, wheel_torque_Nm, motor_torque_Nm,
%     motor_rpm, motor_mechanical_power_W
%   Also provided:
%     time_s, vehicle_speed_mps        (MODULE 1 inputs, echoed)
%     battery_power_W                  (MODULE 2 input; + discharge, - charge)
%     battery_current_A, motor_loss_W, inverter_loss_W, motor_torque_requested_Nm,
%     tractive_force_requested_N, regen_torque_Nm, friction_brake_torque_Nm,
%     torque_limited, regen_limited
%   tractive_force_N and wheel_torque_Nm are the ACHIEVED values (motor +
%   friction brakes); the requested values are in *_requested_*.

col = @(x) double(x(:));
pt.time_s                     = col(time_s);
pt.vehicle_speed_mps          = col(speed_mps);
pt.acceleration_mps2          = col(out.accel_mps2);
pt.tractive_force_N           = col(out.F_trac_ach_N);
pt.tractive_force_requested_N = col(out.F_trac_req_N);
pt.wheel_torque_Nm            = col(out.T_wheel_ach_Nm);
pt.motor_torque_Nm            = col(out.motor_torque_Nm);
pt.motor_torque_requested_Nm  = col(out.T_motor_req_Nm);
pt.motor_rpm                  = col(out.motor_rpm);
pt.motor_mechanical_power_W   = col(out.P_mech_W);
pt.motor_loss_W               = col(out.P_motor_loss_W);
pt.inverter_loss_W            = col(out.P_inv_loss_W);
pt.battery_power_W            = col(out.P_dc_W);
pt.battery_current_A          = col(out.I_dc_A);
pt.regen_torque_Nm            = col(out.T_regen_Nm);
pt.friction_brake_torque_Nm   = col(out.T_brake_fric_Nm);
pt.torque_limited             = col(out.torque_limited);
pt.regen_limited              = col(out.regen_limited);
end
