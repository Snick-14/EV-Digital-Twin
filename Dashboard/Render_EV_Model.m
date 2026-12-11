function H = Render_EV_Model(EV_Model, ax, varargin)
%RENDER_EV_MODEL  Draw the EV digital-twin actors in a hologram / studio style.
%
%   Render_EV_Model(EV_Model)            % new figure
%   Render_EV_Model(EV_Model, ax)        % into existing axes or uiaxes (e.g. in an app)
%   H = Render_EV_Model(..., 'Reflection', true, 'Floor', true, 'Studio', true, ...
%                            'View', [125 21])
%
%   EV_Model : struct of actors (fields Vertices, Faces (0-based), Color,
%              Transparency, Translation, Rotation [roll pitch yaw] rad,
%              Scale, Hidden), as in EV_Complete_3D_Model(_v2).mat
%   H        : struct of patch handles, one field per actor name, so
%              you can change or animate individual actors later
%              (e.g. H.FrontLeftWheel)
%
%   Uses only core MATLAB graphics: patch, light, material properties.

opt = struct('Reflection', true, 'Floor', true, 'Studio', true, 'View', [125 21], ...
             'Background', [0.012 0.018 0.035]);
for k = 1:2:numel(varargin), opt.(varargin{k}) = varargin{k+1}; end

if nargin < 2 || isempty(ax)
    fig = figure('Color', opt.Background, 'Name', 'EV Digital Twin - 3D', ...
                 'NumberTitle', 'off', 'Position', [80 80 1400 800]);
    ax = axes('Parent', fig, 'Position', [0 0 1 1]);
end
cla(ax);
hold(ax, 'on');
set(ax, 'Color', opt.Background);

names = fieldnames(EV_Model);
ground = groundLevel(EV_Model);
H = struct();

% ---------- actors ----------
for k = 1:numel(names)
    a = EV_Model.(names{k});
    if a.Hidden || isempty(a.Faces), continue; end
    W = actorWorld(a);
    st = styleFor(names{k}, a);
    if st.glass
        H.(names{k}) = drawGlass(ax, W, a.Faces + 1, st, opt.View, 1);
    else
        H.(names{k}) = drawPatch(ax, W, a.Faces + 1, st, 1);
    end
    if opt.Reflection
        Wm = W;  Wm(:,3) = 2*ground - Wm(:,3);
        drawGlass(ax, Wm, a.Faces + 1, st, opt.View, 0.30);   % dim mirror image in the floor
    end
end

% ---------- floor ----------
if opt.Floor
    [gx, gy] = meshgrid(linspace(-5, 5, 41), linspace(-4, 4, 33));
    r = sqrt((gx/2.6).^2 + (gy/1.6).^2);
    glow = exp(-r.^2);
    cdata = bsxfun(@plus, reshape(opt.Background, 1, 1, 3), ...
            bsxfun(@times, glow, reshape([0.02 0.10 0.28], 1, 1, 3)));
    s = surf(ax, gx, gy, (ground - 0.002)*ones(size(gx)), cdata, ...
        'EdgeColor', 'none', 'FaceAlpha', 0.78, 'FaceLighting', 'none');
    H.Floor_ = s;
end

% ---------- studio light strips (behind the car, as seen from opt.View) ----------
if opt.Studio
    ch = [sind(opt.View(1)), -cosd(opt.View(1))];          % camera direction (horizontal)
    pp = [-ch(2), ch(1)];                                  % sideways
    for sp = [-2.6 -0.9 0.9 2.6]
        c0 = -3.0*ch + sp*pp;
        e  = 0.03*pp;
        patch(ax, 'XData', c0(1) + [-e(1) e(1) e(1) -e(1)], 'YData', c0(2) + [-e(2) e(2) e(2) -e(2)], ...
            'ZData', ground + [0.4 0.4 2.2 2.2], 'FaceColor', [0.85 0.92 1], ...
            'EdgeColor', 'none', 'FaceLighting', 'none');
    end
end

% ---------- lights and camera ----------
light(ax, 'Position', [-3 -4 5], 'Style', 'local', 'Color', [0.95 0.97 1]);
light(ax, 'Position', [ 4  3 4], 'Style', 'local', 'Color', [0.45 0.65 1]);
light(ax, 'Position', [ 0  0 -3], 'Style', 'infinite', 'Color', [0.10 0.20 0.45]);
axis(ax, 'equal');
axis(ax, 'off');
try, set(ax, 'SortMethod', 'depth'); end %#ok<TRYNC>   % correct see-through order in MATLAB
xlim(ax, [-3.3 3.3]); ylim(ax, [-3.3 3.3]); zlim(ax, [ground - 1.1, 1.9]);
view(ax, opt.View(1), opt.View(2));
try, camproj(ax, 'perspective'); end %#ok<TRYNC>
try, camva(ax, 6.0); end %#ok<TRYNC>
hold(ax, 'off');
end

% ======================================================================
function W = actorWorld(a)
r = a.Rotation(:)';
cx = cos(r(1)); sx = sin(r(1)); cy = cos(r(2)); sy = sin(r(2)); cz = cos(r(3)); sz = sin(r(3));
Rx = [1 0 0; 0 cx -sx; 0 sx cx];
Ry = [cy 0 sy; 0 1 0; -sy 0 cy];
Rz = [cz -sz 0; sz cz 0; 0 0 1];
R = Rz * Ry * Rx;
V = bsxfun(@times, a.Vertices, a.Scale(:)');
W = bsxfun(@plus, (R * V')', a.Translation(:)');
end

function g = groundLevel(M)
g = 0; wn = {'FrontLeftWheel','FrontRightWheel','RearLeftWheel','RearRightWheel'};
for k = 1:numel(wn)
    if isfield(M, wn{k}), W = actorWorld(M.(wn{k})); g = min(g, min(W(:,3))); end
end
if g == 0
    acts = struct2cell(M); g = inf;
    for k = 1:numel(acts), if ~acts{k}.Hidden, W = actorWorld(acts{k}); g = min(g, min(W(:,3))); end, end
end
end

function h = drawPatch(ax, W, F, st, alphaScale)
h = patch(ax, 'Vertices', W, 'Faces', F, 'FaceColor', st.color, ...
    'FaceAlpha', st.alpha * alphaScale, 'EdgeColor', 'none', ...
    'FaceLighting', st.lighting, 'BackFaceLighting', 'reverselit', ...
    'AmbientStrength', st.amb, 'DiffuseStrength', st.diff, ...
    'SpecularStrength', st.spec, 'SpecularExponent', st.specExp);
end

function h = drawGlass(ax, W, F, st, vw, alphaScale)
% Unlit patch with shading baked into vertex colours: diffuse + specular
% from a key light, plus a Fresnel-like edge glow (faces seen edge-on are
% brighter and more opaque). Looks the same in MATLAB and Octave.
N = vertexNormals(W, F);
az = vw(1); el = vw(2);
cv = [sind(az)*cosd(el), -cosd(az)*cosd(el), sind(el)];        % towards camera
L  = [-0.45 -0.55 0.70];  L = L / norm(L);
Hh = (L + cv) / norm(L + cv);
ndv  = abs(N * cv');
diff = abs(N * L');
spec = abs(N * Hh').^st.specExp;
fres = (1 - ndv).^2.2;
base = st.color;
col = bsxfun(@times, 0.38 + 0.55*diff, base) + 0.9*spec*[1 1 1] + fres*(0.75*[0.55 0.85 1]);
if st.glowOnly, col = repmat(base, size(W,1), 1); fres(:) = 0; end
col = min(col * alphaScale^0.35, 1);
al = min(1, st.alpha + st.edgeAlpha*fres) * alphaScale;
if exist('OCTAVE_VERSION', 'builtin')
    % Octave does not draw per-vertex alpha: use one alpha for the patch
    h = patch(ax, 'Vertices', W, 'Faces', F, 'FaceVertexCData', col, 'FaceColor', 'interp', ...
        'FaceAlpha', min(1, (st.alpha + 0.22*st.edgeAlpha) * alphaScale), ...
        'EdgeColor', 'none', 'FaceLighting', 'none');
else
    h = patch(ax, 'Vertices', W, 'Faces', F, 'FaceVertexCData', col, 'FaceColor', 'interp', ...
        'FaceVertexAlphaData', al, 'FaceAlpha', 'interp', 'AlphaDataMapping', 'none', ...
        'EdgeColor', 'none', 'FaceLighting', 'none');
end
end

function N = vertexNormals(W, F)
e1 = W(F(:,2),:) - W(F(:,1),:);  e2 = W(F(:,3),:) - W(F(:,1),:);
fn = cross(e1, e2, 2);
N = zeros(size(W));
for j = 1:3
    N = N + accumarray([repmat(F(:,j),3,1), kron((1:3)', ones(size(F,1),1))], fn(:), size(W));
end
N = bsxfun(@rdivide, N, sqrt(sum(N.^2, 2)) + eps);
end

function st = styleFor(nm, a)
st.color = a.Color(:)';
st.alpha = max(0.03, 1 - a.Transparency);
st.lighting = 'gouraud';
if size(a.Vertices, 1) <= 24, st.lighting = 'flat'; end
st.amb = 0.35; st.diff = 0.65; st.spec = 0.35; st.specExp = 15;
st.glowOnly = false; st.glass = false; st.edgeAlpha = 0;
if st.alpha < 0.9, st.glass = true; st.edgeAlpha = 0.3; end
if strcmp(nm, 'EV_Redesigned_Body') || strncmp(nm, 'EV_Connected_Transparent_Body', 29)
    st.alpha = 0.10; st.edgeAlpha = 0.55; st.specExp = 40; st.glass = true;
elseif ~isempty(strfind(nm, 'EdgeGlow')) || ~isempty(strfind(nm, 'DRL')) || ~isempty(strfind(nm, 'TailLight'))
    st.lighting = 'none'; st.alpha = 1; st.amb = 1; st.glass = true; st.glowOnly = true;
    if ~isempty(strfind(nm, 'EdgeGlow')), st.alpha = 0.85; end
elseif strncmp(nm, 'EV_Fender', 9)
    st.alpha = 0.95; st.spec = 0.9; st.specExp = 25; st.amb = 0.45;
elseif ~isempty(strfind(nm, 'Wheel')) && isempty(strfind(nm, '_Rim'))
    st.spec = 0.15; st.amb = 0.5; st.lighting = 'gouraud';
elseif ~isempty(strfind(nm, '_Rim')) || ~isempty(strfind(nm, 'Fins')) || ~isempty(strfind(nm, 'Heatsink')) ...
        || ~isempty(strfind(nm, 'Motor')) || ~isempty(strfind(nm, 'Disc')) || ~isempty(strfind(nm, 'Rod'))
    st.spec = 1.0; st.specExp = 20; st.amb = 0.4;
elseif ~isempty(strfind(nm, 'Spring')) || ~isempty(strfind(nm, 'Caliper')) || ~isempty(strfind(nm, 'HV_Cable'))
    st.spec = 0.8; st.specExp = 18; st.amb = 0.5;
elseif ~isempty(strfind(nm, 'Battery'))
    st.spec = 0.7; st.specExp = 20; st.amb = 0.45;
end
end
