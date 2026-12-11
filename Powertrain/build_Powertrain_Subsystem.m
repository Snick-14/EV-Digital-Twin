function build_Powertrain_Subsystem(overwriteMode)
%BUILD_POWERTRAIN_SUBSYSTEM  Creates Powertrain_Subsystem.slx programmatically.
%   Run in MATLAB (with Simulink installed) from this folder:
%       >> build_Powertrain_Subsystem            % backs up an existing .slx first
%       >> build_Powertrain_Subsystem('ask')     % asks before replacing it
%   An existing Powertrain_Subsystem.slx is never deleted. In the default
%   'backup' mode it is renamed to Powertrain_Subsystem_backup_<date>.slx.
%   In 'ask' mode you are asked first and can cancel.
%   It creates a model with:
%     * a subsystem block "Powertrain" (this is what the integrator copies)
%       Inputs : speed_mps, accel_mps2, grade_rad, V_dc_V
%       Outputs: 1 motor_torque_Nm, 2 motor_rpm, 3 P_mech_W, 4 P_motor_loss_W,
%                5 P_inv_loss_W, 6 P_dc_W, 7 I_dc_A, 8 F_trac_N (requested),
%                9 T_motor_req_Nm, 10 F_trac_ach_N, 11 T_regen_Nm,
%                12 T_brake_fric_Nm, 13 torque_limited, 14 regen_limited
%       (ports 1-8 keep their original order, so existing wiring still works)
%     * a test harness around it (From Workspace inputs, To Workspace outputs).
%       V_dc_V comes from a time series, so Member 2's battery voltage can
%       vary at every sample.
%   The subsystem uses a MATLAB Function block that calls
%   EV_Powertrain_Step.m, so Simulink and MATLAB give the same results.

if nargin < 1 || isempty(overwriteMode), overwriteMode = 'backup'; end
mdl = 'Powertrain_Subsystem';
here = fileparts(mfilename('fullpath'));
slxFile = fullfile(here, [mdl '.slx']);
if exist(slxFile, 'file')
    if strcmpi(overwriteMode, 'ask')
        reply = input(sprintf('%s exists. Back it up and rebuild? [y/N]: ', slxFile), 's');
        if ~strcmpi(strtrim(reply), 'y')
            fprintf('Build cancelled. Existing model left unchanged.\n');
            return;
        end
    end
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    bak = fullfile(here, sprintf('%s_backup_%s.slx', mdl, datestr(now, 'yyyymmdd_HHMMSS')));
    [ok, msg] = movefile(slxFile, bak);
    if ~ok
        error('build_Powertrain_Subsystem:backup', 'Could not back up %s: %s', slxFile, msg);
    end
    fprintf('Existing model backed up to %s\n', bak);
elseif bdIsLoaded(mdl)
    close_system(mdl, 0);
end

new_system(mdl);
load_system(mdl);

% ---------------- Solver settings ----------------
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', ...
    'FixedStep', 'sim_dt', 'StopTime', 'sim_tend', ...
    'SaveTime', 'on', 'ReturnWorkspaceOutputs', 'on');

% ---------------- Subsystem ----------------
sub = [mdl '/Powertrain'];
add_block('built-in/Subsystem', sub, 'Position', [420 60 620 700]);

inNames  = {'speed_mps', 'accel_mps2', 'grade_rad', 'V_dc_V'};
outNames = {'motor_torque_Nm', 'motor_rpm', 'P_mech_W', 'P_motor_loss_W', ...
            'P_inv_loss_W', 'P_dc_W', 'I_dc_A', 'F_trac_N', ...
            'T_motor_req_Nm', 'F_trac_ach_N', 'T_regen_Nm', 'T_brake_fric_Nm', ...
            'torque_limited', 'regen_limited'};

for i = 1:numel(inNames)
    add_block('built-in/Inport', [sub '/' inNames{i}], ...
        'Position', [40 40+60*(i-1) 70 54+60*(i-1)], 'Port', num2str(i));
end

fcn = [sub '/Powertrain_Core'];
add_block('simulink/User-Defined Functions/MATLAB Function', fcn, ...
    'Position', [200 30 420 800]);

code = sprintf([ ...
 'function [motor_torque_Nm, motor_rpm, P_mech_W, P_motor_loss_W, P_inv_loss_W, P_dc_W, I_dc_A, F_trac_N, T_motor_req_Nm, F_trac_ach_N, T_regen_Nm, T_brake_fric_Nm, torque_limited, regen_limited] = Powertrain_Core(speed_mps, accel_mps2, grade_rad, V_dc_V)\n' ...
 '%%#codegen\n' ...
 '%% Core EV powertrain physics (Member 1). See EV_Powertrain_Step.m\n' ...
 'p = EV_Powertrain_Params();\n' ...
 's = EV_Powertrain_Step(speed_mps, accel_mps2, grade_rad, V_dc_V, p);\n' ...
 'motor_torque_Nm = s.motor_torque_Nm;\n' ...
 'motor_rpm       = s.motor_rpm;\n' ...
 'P_mech_W        = s.P_mech_W;\n' ...
 'P_motor_loss_W  = s.P_motor_loss_W;\n' ...
 'P_inv_loss_W    = s.P_inv_loss_W;\n' ...
 'P_dc_W          = s.P_dc_W;\n' ...
 'I_dc_A          = s.I_dc_A;\n' ...
 'F_trac_N        = s.F_trac_N;\n' ...
 'T_motor_req_Nm  = s.T_motor_req_Nm;\n' ...
 'F_trac_ach_N    = s.F_trac_ach_N;\n' ...
 'T_regen_Nm      = s.T_regen_Nm;\n' ...
 'T_brake_fric_Nm = s.T_brake_fric_Nm;\n' ...
 'torque_limited  = s.torque_limited;\n' ...
 'regen_limited   = s.regen_limited;\n']);

rt = sfroot;
chart = rt.find('-isa', 'Stateflow.EMChart', 'Path', fcn);
chart.Script = code;

for i = 1:numel(outNames)
    add_block('built-in/Outport', [sub '/' outNames{i}], ...
        'Position', [540 40+55*(i-1) 570 54+55*(i-1)], 'Port', num2str(i));
end

for i = 1:numel(inNames)
    add_line(sub, [inNames{i} '/1'], ['Powertrain_Core/' num2str(i)], 'autorouting', 'on');
end
for i = 1:numel(outNames)
    add_line(sub, ['Powertrain_Core/' num2str(i)], [outNames{i} '/1'], 'autorouting', 'on');
end

% ---------------- Test harness (top level) ----------------
add_block('simulink/Sources/From Workspace', [mdl '/Speed_Profile'], ...
    'VariableName', 'sim_speed', 'Interpolate', 'on', 'OutputAfterFinalValue', 'Holding final value', ...
    'SampleTime', 'sim_dt', 'Position', [80 70 200 100]);
add_block('simulink/Sources/From Workspace', [mdl '/Accel_Profile'], ...
    'VariableName', 'sim_accel', 'Interpolate', 'on', 'OutputAfterFinalValue', 'Holding final value', ...
    'SampleTime', 'sim_dt', 'Position', [80 150 200 180]);
add_block('simulink/Sources/Constant', [mdl '/Grade'], ...
    'Value', 'sim_grade', 'SampleTime', 'sim_dt', 'Position', [120 230 200 260]);
add_block('simulink/Sources/From Workspace', [mdl '/V_dc'], ...
    'VariableName', 'sim_Vdc', 'Interpolate', 'on', 'OutputAfterFinalValue', 'Holding final value', ...
    'SampleTime', 'sim_dt', 'Position', [80 310 200 340]);   % [time, V] from Member 2

srcs = {'Speed_Profile', 'Accel_Profile', 'Grade', 'V_dc'};
for i = 1:numel(srcs)
    add_line(mdl, [srcs{i} '/1'], ['Powertrain/' num2str(i)], 'autorouting', 'on');
end

for i = 1:numel(outNames)
    blk = [mdl '/tw_' outNames{i}];
    add_block('simulink/Sinks/To Workspace', blk, 'VariableName', ['sl_' outNames{i}], ...
        'SaveFormat', 'Array', 'Position', [760 40+45*(i-1) 880 64+45*(i-1)]);
    add_line(mdl, ['Powertrain/' num2str(i)], ['tw_' outNames{i} '/1'], 'autorouting', 'on');
end

% Default values in the model workspace so the model runs on its own
mws = get_param(mdl, 'ModelWorkspace');
[t, v] = EV_Drive_Cycle('NEDC', 1);
p = EV_Powertrain_Params();
assignin(mws, 'sim_dt',    1);
assignin(mws, 'sim_tend',  t(end));
assignin(mws, 'sim_speed', [t v]);
assignin(mws, 'sim_accel', [t gradient(v, t)]);
assignin(mws, 'sim_grade', 0);
assignin(mws, 'sim_Vdc',   [t p.V_dc_nom*ones(size(t))]);   % [time_s, V_dc_V]

save_system(mdl, slxFile);
fprintf('Created %s\n', slxFile);
end
