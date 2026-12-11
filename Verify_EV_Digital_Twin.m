%% VERIFY_EV_DIGITAL_TWIN  One-click verification of the whole project.
% Run from the EV_Digital_Twin_Final folder:   >> Verify_EV_Digital_Twin
%
%   1. Powertrain module tests (Member 1), including the Simulink
%      comparison when Simulink is installed
%   2. Integration (Member 1 <-> Members 2/3) against Integration_Interface
%   3. 3D model build (v2)
% Results go to Results/ (Verification_Log.txt, powertrain/, figures/).
% Then open the dashboard with:  cd Dashboard; EV_Digital_Twin_Dashboard_v2

root = fileparts(mfilename('fullpath'));
if isempty(root), root = pwd; end
resDir = fullfile(root, 'Results');
if ~exist(fullfile(resDir, 'powertrain'), 'dir'), mkdir(fullfile(resDir, 'powertrain')); end
addpath(fullfile(root, 'Parameters'), fullfile(root, 'Integration'), ...
        fullfile(root, 'Powertrain'), fullfile(root, 'Dashboard'));
logFile = fullfile(resDir, 'Verification_Log.txt');
if exist(logFile, 'file'), delete(logFile); end
diary(logFile);
fprintf('EV DIGITAL TWIN - VERIFICATION   %s\n', datestr(now));
fprintf('MATLAB %s\n', version);
hasSimulink = license('test', 'Simulink') && exist('new_system', 'file') > 0;
fprintf('Simulink available: %d\n\n', hasSimulink);
step = {};

% 1. Powertrain tests (runs in its own folder; it saves results there)
try
    here0 = pwd; cd(fullfile(root, 'Powertrain'));
    test_EV_Powertrain;
    cd(here0);
    copyfile(fullfile(root, 'Powertrain', 'Powertrain_Test_Results.mat'), fullfile(resDir, 'powertrain'));
    copyfile(fullfile(root, 'Powertrain', 'figures', '*.png'), fullfile(resDir, 'powertrain'));
    np = sum([checks.passed]);
    step{end+1} = sprintf('Powertrain tests: %d/%d passed (Simulink comparison %s)', np, numel(checks), ...
        ifelse_(hasSimulink, 'included', 'skipped - Simulink not installed'));
catch ME
    cd(root);
    step{end+1} = ['Powertrain tests: ERROR - ' ME.message];
end

% 2. Integration
try
    R = Run_EV_Digital_Twin();
    step{end+1} = sprintf('Integration: contract %s, %d notes (see Results/Integration_Report.txt)', ...
        ifelse_(R.contract_ok, 'OK', 'FAILED'), numel(R.log));
catch ME
    step{end+1} = ['Integration: ERROR - ' ME.message];
end

% 3. 3D model
try
    [M, ~] = Build_EV_Model_v2(fullfile(root, 'Dashboard', 'EV_Complete_3D_Model.mat'), ...
                               fullfile(root, 'Dashboard', 'EV_Complete_3D_Model_v2.mat'));
    step{end+1} = sprintf('3D model v2: %d actors built', numel(fieldnames(M)));
catch ME
    step{end+1} = ['3D model v2: ERROR - ' ME.message];
end

fprintf('\n===== VERIFICATION SUMMARY =====\n');
for k = 1:numel(step), fprintf('  %s\n', step{k}); end
fprintf('Open the dashboard:  cd(''%s''); EV_Digital_Twin_Dashboard_v2\n', fullfile(root, 'Dashboard'));
diary off;

function out = ifelse_(c, a, b)
if c, out = a; else, out = b; end
end
