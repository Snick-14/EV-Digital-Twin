function pngFile = Create_EV_Render_PNG_v2(pngFile)
%CREATE_EV_RENDER_PNG_V2  Save a 1920x1080 render of the upgraded model for the dashboard.
%   Create_EV_Render_PNG_v2                       % writes EV_3D_Dashboard_v2.png
%   Create_EV_Render_PNG_v2('my_render.png')
% To show it in EV_Digital_Twin_Dashboard.mlapp, set the ImageSource of
% Image2 (or Image) to 'EV_3D_Dashboard_v2.png'. The existing PNGs are not
% overwritten.

here = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(pngFile), pngFile = fullfile(here, 'EV_3D_Dashboard_v2.png'); end
v2File = fullfile(here, 'EV_Complete_3D_Model_v2.mat');
if ~exist(v2File, 'file')
    Build_EV_Model_v2(fullfile(here, 'EV_Complete_3D_Model.mat'), v2File);
end
S = load(v2File, 'EV_Model');
fig = figure('Visible', 'off', 'Position', [0 0 1920 1080], 'Color', [0.012 0.018 0.035], 'InvertHardcopy', 'off');
ax = axes('Parent', fig, 'Position', [0 0 1 1]);
Render_EV_Model(S.EV_Model, ax);
if exist('exportgraphics', 'file')
    exportgraphics(ax, pngFile, 'Resolution', 150, 'BackgroundColor', 'current');
else
    print(fig, pngFile, '-dpng', '-r100');
end
close(fig);
fprintf('Saved %s\n', pngFile);
end
