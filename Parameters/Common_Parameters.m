
function p = Common_Parameters()
% COMMON PARAMETERS FOR EV DIGITAL TWIN
% Physics-Based Digital Twin for EV Powertrain
% Efficiency Optimization and Battery Health Monitoring
%
% All calculations use SI units.

%% 1. VEHICLE PARAMETERS
p.vehicle.mass = 1900;                 % kg
p.vehicle.gravity = 9.81;              % m/s^2
p.vehicle.wheelRadius = 0.32;          % m
p.vehicle.dragCoefficient = 0.28;
p.vehicle.frontalArea = 2.3;           % m^2
p.vehicle.airDensity = 1.225;          % kg/m^3
p.vehicle.rollingResistance = 0.010;

%% 2. MOTOR PARAMETERS
p.motor.maxPower = 150000;             % W
p.motor.peakTorque = 300;              % Nm
p.motor.maxRPM = 12000;                % Provisional RPM limit
p.motor.nominalEfficiency = 0.92;
p.motor.gearRatio = 9;
p.motor.drivetrainEfficiency = 0.96;

%% 3. INVERTER PARAMETERS
p.inverter.efficiency = 0.97;

%% 4. BATTERY PARAMETERS
p.battery.nominalVoltage = 400;        % V
p.battery.capacityAh = 180;            % Ah
p.battery.energyWh = 72000;            % Wh
p.battery.initialSOC = 95;             % %
p.battery.initialSOH = 100;            % %
p.battery.internalResistance = 0.06;   % Ohm
p.battery.maxDischargeCurrent = 300;   % A
p.battery.maxChargeCurrent = 80;       % A

%% 5. THERMAL PARAMETERS
p.thermal.ambientTemperature = 25;     % deg C
p.thermal.heatCapacity = 60000;        % J/K
p.thermal.heatTransfer = 15;           % W/K

%% 6. SIMULATION PARAMETERS
p.simulation.sampleTime = 1;           % seconds
p.simulation.duration = 600;            % seconds
p.simulation.time = ...
    (0:p.simulation.sampleTime:p.simulation.duration)';

%% 7. OPTIMIZATION PARAMETERS
p.optimization.regenEnabled = true;
p.optimization.maxRegenCurrent = ...
    p.battery.maxChargeCurrent;

%% 8. DISPLAY PARAMETERS
p.display.speedUnit = 'km/h';
p.display.powerUnit = 'kW';
p.display.energyUnit = 'Wh/km';

end
