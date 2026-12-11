%% SHOW_EV_MODEL_V2  Open the upgraded EV digital-twin 3D model in an interactive figure.
% Run from the Dashboard folder:   >> Show_EV_Model_v2
% Builds EV_Complete_3D_Model_v2.mat from your original model the first
% time (the original EV_Complete_3D_Model.mat is not changed).
% Rotate with the mouse. To compare with the original, run:
%   S = load('EV_Complete_3D_Model.mat'); Render_EV_Model(S.EV_Model);

here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
v2File = fullfile(here, 'EV_Complete_3D_Model_v2.mat');
if ~exist(v2File, 'file')
    Build_EV_Model_v2(fullfile(here, 'EV_Complete_3D_Model.mat'), v2File);
end
S = load(v2File, 'EV_Model');
H = Render_EV_Model(S.EV_Model);
try, rotate3d(ancestor(gca, 'figure'), 'on'); end %#ok<TRYNC>
annotation(ancestor(gca, 'figure'), 'textbox', [0.02 0.92 0.5 0.06], ...
    'String', 'EV DIGITAL TWIN  |  3D POWERTRAIN VIEW', 'Color', [0.45 0.85 1], ...
    'FontSize', 16, 'FontWeight', 'bold', 'EdgeColor', 'none');
