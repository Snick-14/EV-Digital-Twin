
function contract = Integration_Interface()
% INTEGRATION INTERFACE
% Defines the data exchange contract between all modules.
%
% All modules must use Common_Parameters.m.

%% MODULE 1: EV POWERTRAIN
contract.powertrain.inputs = {
    'time_s'
    'vehicle_speed_mps'
    };

contract.powertrain.outputs = {
    'acceleration_mps2'
    'tractive_force_N'
    'wheel_torque_Nm'
    'motor_torque_Nm'
    'motor_rpm'
    'motor_mechanical_power_W'
    };

%% MODULE 2: BATTERY MONITORING
contract.battery.inputs = {
    'time_s'
    'battery_power_W'
    };

contract.battery.outputs = {
    'battery_voltage_V'
    'battery_current_A'
    'SOC_percent'
    'SOH_percent'
    'temperature_C'
    'energy_throughput_Wh'
    };

%% MODULE 3: EFFICIENCY OPTIMIZATION
contract.optimization.inputs = {
    'powertrain_outputs'
    };

contract.optimization.outputs = {
    'motor_efficiency_percent'
    'inverter_efficiency_percent'
    'baseline_battery_power_W'
    'optimized_battery_power_W'
    'recovered_energy_Wh'
    'baseline_energy_Wh'
    'optimized_energy_Wh'
    };

%% MODULE 4: INTEGRATION AND DASHBOARD
contract.dashboard.outputs = {
    'vehicle_speed_kmh'
    'motor_rpm'
    'motor_torque_Nm'
    'battery_SOC_percent'
    'battery_SOH_percent'
    'battery_voltage_V'
    'battery_current_A'
    'battery_temperature_C'
    'powertrain_efficiency_percent'
    'energy_consumption_Wh_per_km'
    };

contract.timeUnit = 'seconds';
contract.powerUnit = 'watts';
contract.energyUnit = 'watt-hours';

end