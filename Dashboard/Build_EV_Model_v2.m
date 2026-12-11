function [EV_Model, changeLog] = Build_EV_Model_v2(srcFile, dstFile)
%BUILD_EV_MODEL_V2  Visual upgrade of the existing EV digital-twin 3D model.
%
%   Build_EV_Model_v2                      % uses EV_Complete_3D_Model.mat in this folder
%   Build_EV_Model_v2(srcFile, dstFile)
%   [EV_Model, changeLog] = Build_EV_Model_v2(...)
%
%   Loads the ORIGINAL model (EV_Complete_3D_Model.mat, variable EV_Model)
%   and writes an upgraded copy to EV_Complete_3D_Model_v2.mat.
%   The original file is never modified.
%
%   What is preserved
%     * Every one of the original actors, with its original name. Nothing
%       is deleted.
%     * The same actor format: Vertices (Nx3), Faces (Mx3, 0-based), Color,
%       Transparency, Translation, Rotation [roll pitch yaw] (rad), Scale,
%       Hidden.
%     * Positions of the powertrain, chassis and suspension components.
%
%   What changes (also returned in changeLog and saved in the .mat)
%     1. The body shell and the four fenders get new geometry under their
%        existing names (EV_Redesigned_Body, EV_Fender_*_Final). Their
%        original geometry is kept as hidden Legacy_* actors.
%     2. Wheels are scaled to the 0.32 m radius in Common_Parameters.m.
%     3. Round parts that should lie across the car (axles, half-shafts,
%        differential, brake discs, wheel hubs) are rotated to the
%        horizontal Y axis. Their positions are unchanged.
%     4. Brake discs are enlarged to fit the bigger wheels, and the calipers
%        are moved to the disc edge.
%     5. New detail actors are added: rims, coil springs, battery modules
%        and a warning label, HV cables, motor fins, an inverter heatsink,
%        light bars, and an edge-glow outline of the body.
%
%   Uses only base MATLAB (no toolboxes). Works in R2019b+ (tested in
%   Octave for geometry and rendering).

here = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(srcFile), srcFile = fullfile(here, 'EV_Complete_3D_Model.mat'); end
if nargin < 2 || isempty(dstFile), dstFile = fullfile(here, 'EV_Complete_3D_Model_v2.mat'); end
if strcmp(srcFile, dstFile)
    error('Build_EV_Model_v2:overwrite', 'Refusing to overwrite the original model file.');
end

S = load(srcFile, 'EV_Model');
EV_Model = S.EV_Model;
origNames = fieldnames(EV_Model);
changeLog = {};
fprintf('Loaded %d actors from %s\n', numel(origNames), srcFile);

% ------------------------------------------------------------------
% Reference dimensions (taken from the existing model + parameters)
% ------------------------------------------------------------------
P.wheelR    = 0.32;                    % Common_Parameters: wheelRadius
P.wheelX    = 1.45;                    % existing wheel/axle positions
P.wheelY    = 1.00;
P.wheelZ    = -0.35;
P.ground    = P.wheelZ - P.wheelR;     % -0.67
P.shockX    = 1.25;
P.shockY    = 0.76;

C.body      = [0.05 0.38 0.95];
C.fender    = [0.06 0.30 0.90];
C.glow      = [0.45 0.85 1.00];
C.rim       = [0.30 0.32 0.36];
C.tyre      = [0.03 0.03 0.04];
C.spring    = [0.90 0.10 0.08];
C.module    = [0.14 0.42 1.00];
C.hv        = [1.00 0.45 0.05];
C.alu       = [0.76 0.79 0.83];
C.drl       = [0.85 0.95 1.00];
C.tail      = [1.00 0.10 0.12];

% ==================================================================
% 1. Body shell (new geometry, same actor name; original kept hidden)
% ==================================================================
[bodyV, bodyF, body] = makeBody(P);
EV_Model = keepLegacy(EV_Model, 'EV_Redesigned_Body');
a = EV_Model.EV_Redesigned_Body;
a.Vertices = bodyV; a.Faces = bodyF - 1;
a.Translation = [0 0 0]; a.Rotation = [0 0 0]; a.Scale = [1 1 1];
a.Color = C.body; a.Transparency = 0.80; a.Hidden = false;
EV_Model.EV_Redesigned_Body = a;
changeLog{end+1} = 'EV_Redesigned_Body: new fastback EV shell fitted around the chassis (original kept as Legacy_EV_Redesigned_Body)';

% ==================================================================
% 2. Fenders -> curved wheel arches (same names, originals kept)
% ==================================================================
fNames = {'EV_Fender_FL_Final',  P.wheelX,  1;
          'EV_Fender_FR_Final',  P.wheelX, -1;
          'EV_Fender_RL_Final', -P.wheelX,  1;
          'EV_Fender_RR_Final', -P.wheelX, -1};
for k = 1:size(fNames, 1)
    nm = fNames{k,1};
    [V, F] = makeArch(fNames{k,2}, fNames{k,3}, P);
    if isfield(EV_Model, nm), EV_Model = keepLegacy(EV_Model, nm); a = EV_Model.(nm);
    else, a = newActor(); end
    a.Vertices = V; a.Faces = F - 1; a.Translation = [0 0 0]; a.Rotation = [0 0 0];
    a.Scale = [1 1 1]; a.Color = C.fender; a.Transparency = 0.08; a.Hidden = false;
    EV_Model.(nm) = a;
end
changeLog{end+1} = 'EV_Fender_*_Final: flat panels replaced by curved wheel arches (originals kept as Legacy_EV_Fender_*)';

% ==================================================================
% 3. Wheels: scale to the 0.32 m radius from Common_Parameters
% ==================================================================
wheels = {'FrontLeftWheel','FrontRightWheel','RearLeftWheel','RearRightWheel'};
for k = 1:numel(wheels)
    a = EV_Model.(wheels{k});
    r0 = max(sqrt(sum(a.Vertices(:,1:2).^2, 2)));          % local radius
    w0 = max(a.Vertices(:,3)) - min(a.Vertices(:,3));      % local width
    s = P.wheelR / r0;
    a.Scale = [s s 0.27/w0];
    a.Color = C.tyre;
    EV_Model.(wheels{k}) = a;
end
changeLog{end+1} = sprintf('Wheels: Scale set for %.2f m radius and 0.27 m width (positions unchanged)', P.wheelR);

% ==================================================================
% 4. Orientation fixes (positions unchanged)
% ==================================================================
toY = {'FrontAxle','RearAxle','EV_LeftHalfShaft','EV_RightHalfShaft','EV_Differential', ...
       'BrakeDisc_1','BrakeDisc_2','BrakeDisc_3','BrakeDisc_4', ...
       'WheelHub_1','WheelHub_2','WheelHub_3','WheelHub_4'};
for k = 1:numel(toY)
    if isfield(EV_Model, toY{k})
        EV_Model.(toY{k}).Rotation = [pi/2 0 0];
    end
end
changeLog{end+1} = 'Axles, half-shafts, differential, brake discs, wheel hubs: Rotation = [pi/2 0 0] so they lie along the car''s Y axis';

for k = 1:4
    d = sprintf('BrakeDisc_%d', k);
    a = EV_Model.(d);
    r0 = max(sqrt(sum(a.Vertices(:,1:2).^2, 2)));
    a.Scale = [0.17/r0 0.17/r0 1];
    EV_Model.(d) = a;
    c = sprintf('BrakeCaliper_%d', k);
    a = EV_Model.(c);
    sx = sign(a.Translation(1));
    a.Translation = [a.Translation(1) - sx*0.11, a.Translation(2), P.wheelZ + 0.10];
    a.Rotation = [0 -sx*0.75 0];
    EV_Model.(c) = a;
end
changeLog{end+1} = 'BrakeDisc_*: radius 0.17 m. BrakeCaliper_*: moved to the disc edge';

% ==================================================================
% 5. New detail actors
% ==================================================================
% 5a. Rims (follow the wheel transforms, so they spin with the wheels)
for k = 1:numel(wheels)
    w = EV_Model.(wheels{k});
    side = sign(w.Translation(2));                        % +1 left, -1 right
    [V, F] = makeRim(0.225, -side * 0.142);               % outer face of tyre
    a = newActor(V, F, C.rim, 0);
    a.Translation = w.Translation; a.Rotation = w.Rotation;
    EV_Model.([wheels{k} '_Rim']) = a;
end
changeLog{end+1} = 'Added *Wheel_Rim: 10-spoke alloy rims attached to each wheel';

% 5b. Coil springs around the existing shocks
idx = 0;
for sx = [1 -1]
    for sy = [1 -1]
        idx = idx + 1;
        c = [sx*P.shockX, sy*P.shockY];
        t = linspace(0, 1, 260)';
        th = 2*pi*7*t;
        path = [c(1) + 0.05*cos(th), c(2) + 0.05*sin(th), -0.30 + 0.42*t];
        [V, F] = makeTube(path, 0.009, 8);
        EV_Model.(sprintf('Coilover_Spring_%d', idx)) = newActor(V, F, C.spring, 0);
        [V, F] = makeTube([c(1) c(2) -0.30; c(1) c(2) 0.16], 0.016, 12);
        EV_Model.(sprintf('Coilover_Rod_%d', idx)) = newActor(V, F, C.alu, 0);
    end
end
changeLog{end+1} = 'Added Coilover_Spring_1..4 and Coilover_Rod_1..4 (red coil springs on the shocks)';

% 5c. Battery modules + HV label on top of the existing BatteryPack
bp = EV_Model.BatteryPack;
bpw = bsxfun(@times, bp.Vertices, bp.Scale);
lo = min(bpw, [], 1) + bp.Translation;  hi = max(bpw, [], 1) + bp.Translation;
nx = 5; ny = 2; g = 0.025;
dx = (hi(1)-lo(1) - (nx+1)*g)/nx;  dy = (hi(2)-lo(2) - (ny+1)*g)/ny;
V = []; F = [];
for i = 1:nx
    for j = 1:ny
        cx = lo(1) + g + dx/2 + (i-1)*(dx+g);
        cy = lo(2) + g + dy/2 + (j-1)*(dy+g);
        [bv, bf] = makeBox([dx dy 0.035], [cx cy hi(3)+0.0175]);
        [V, F] = addMesh(V, F, bv, bf);
    end
end
EV_Model.BatteryModules = newActor(V, F, C.module, 0);
EV_Model.BatteryPack.Color = [0.04 0.10 0.28];          % darker casing so modules stand out
lc = [mean([lo(1) hi(1)]) + 0.05, 0, hi(3) + 0.036];
[V1, F1] = makeTri(0.16, lc + [0 0 0.001]);
[V2, F2] = makeTri(0.12, lc + [-0.006 0 0.002]);
[V3, F3] = makeTri(0.09, lc + [-0.009 0 0.003]);
EV_Model.Battery_HV_Label_Yellow = newActor([V1; V3], [F1; F3 + size(V1,1)], [1.0 0.82 0.0], 0);
EV_Model.Battery_HV_Label_Black  = newActor(V2, F2, [0.02 0.02 0.02], 0);
changeLog{end+1} = 'Added BatteryModules (5x2 modules on top of BatteryPack) and Battery_HV_Label_*; BatteryPack casing colour darkened';

% 5d. Orange HV cables: battery -> inverter -> motor
inv = EV_Model.EV_Inverter.Translation;
mot = EV_Model.TransverseMotor.Translation;
k = 0;
for sy = [1 -1]
    k = k + 1;
    pts = [inv(1)+0.28, sy*0.10, inv(3)+0.03;
           inv(1)+0.45, sy*0.30, 0.22;
           -0.40,       sy*0.36, 0.24;
            0.60,       sy*0.36, 0.24;
           mot(1)-0.32, sy*0.24, mot(3)+0.02;
           mot(1)-0.16, sy*0.18, mot(3)];
    [V, F] = makeTube(smoothPath(pts, 80), 0.017, 10);
    EV_Model.(sprintf('HV_Cable_Motor_%d', k)) = newActor(V, F, C.hv, 0);
    pts = [lo(1)+0.02, sy*0.40, 0.02;
           lo(1)-0.12, sy*0.32, 0.05;
           inv(1)+0.28, sy*0.18, inv(3)];
    [V, F] = makeTube(smoothPath(pts, 30), 0.017, 10);
    EV_Model.(sprintf('HV_Cable_Battery_%d', k)) = newActor(V, F, C.hv, 0);
end
changeLog{end+1} = 'Added HV_Cable_Motor_1/2 and HV_Cable_Battery_1/2 (orange high-voltage cables)';

% 5e. Motor cooling fins (motor axis is along Y)
V = []; F = [];
for y = -0.24:0.04:0.24
    [rv, rf] = makeRing(0.150, 0.172, 0.012, 40);        % ring in local XY, axis Z
    rv = rv(:, [1 3 2]);  rv(:,2) = rv(:,2) + y;          % axis -> Y
    rf = rf(:, [1 3 2]);                                  % keep outward winding
    [V, F] = addMesh(V, F, bsxfun(@plus, rv, mot), rf);
end
EV_Model.Motor_CoolingFins = newActor(V, F, C.alu, 0);

% 5f. Inverter heatsink fins
ia = EV_Model.EV_Inverter;
iw = bsxfun(@times, ia.Vertices, ia.Scale);
ilo = min(iw, [], 1) + ia.Translation;  ihi = max(iw, [], 1) + ia.Translation;
V = []; F = [];
for y = linspace(ilo(2)+0.03, ihi(2)-0.03, 9)
    [bv, bf] = makeBox([ihi(1)-ilo(1)-0.04, 0.012, 0.045], [mean([ilo(1) ihi(1)]) y ihi(3)+0.0225]);
    [V, F] = addMesh(V, F, bv, bf);
end
EV_Model.Inverter_Heatsink = newActor(V, F, C.alu, 0);
changeLog{end+1} = 'Added Motor_CoolingFins and Inverter_Heatsink';

% 5g. Light bars (front DRL, rear tail light), placed on the body surface
[V, F] = makeTube(body.drlL, 0.012, 10);  [V2, F2] = makeTube(body.drlR, 0.012, 10);
EV_Model.EV_DRL_Front = newActor([V; V2], [F; F2 + size(V,1)], C.drl, 0);
[V, F] = makeTube(body.tail, 0.012, 10);
EV_Model.EV_TailLight_Rear = newActor(V, F, C.tail, 0);
changeLog{end+1} = 'Added EV_DRL_Front and EV_TailLight_Rear light bars';

% 5h. Edge-glow outline of the body and arches (hologram look)
V = []; F = [];
for k = 1:numel(body.glowPaths)
    [tv, tf] = makeTube(body.glowPaths{k}, 0.0055, 6);
    [V, F] = addMesh(V, F, tv, tf);
end
for k = 1:size(fNames, 1)
    [tv, tf] = makeTube(archEdge(fNames{k,2}, fNames{k,3}, P), 0.006, 6);
    [V, F] = addMesh(V, F, tv, tf);
end
EV_Model.EV_Body_EdgeGlow = newActor(V, F, C.glow, 0.10);
changeLog{end+1} = 'Added EV_Body_EdgeGlow (glowing outline of body lines and wheel arches)';

% ------------------------------------------------------------------
% Checks and save
% ------------------------------------------------------------------
newNames = fieldnames(EV_Model);
missing = setdiff(origNames, newNames);
if ~isempty(missing)
    error('Build_EV_Model_v2:missing', 'Original actors missing: %s', strjoin(missing', ', '));
end
for k = 1:numel(newNames)
    a = EV_Model.(newNames{k});
    if any(a.Faces(:) < 0) || any(a.Faces(:) > size(a.Vertices,1) - 1)
        error('Build_EV_Model_v2:faces', 'Bad face indices in %s', newNames{k});
    end
end
fprintf('All %d original actors preserved; %d actors in v2 (%d added).\n', ...
    numel(origNames), numel(newNames), numel(newNames) - numel(origNames));
for k = 1:numel(changeLog), fprintf('  %s\n', changeLog{k}); end

EV_Model_v2_ChangeLog = changeLog(:); %#ok<NASGU>
if exist('OCTAVE_VERSION', 'builtin')
    save(dstFile, 'EV_Model', 'EV_Model_v2_ChangeLog', '-v7');
else
    save(dstFile, 'EV_Model', 'EV_Model_v2_ChangeLog', '-v7.3');
end
fprintf('Saved %s\n', dstFile);
end

% ======================================================================
%                          Local functions
% ======================================================================
function M = keepLegacy(M, nm)
lg = ['Legacy_' nm];
if ~isfield(M, lg)
    M.(lg) = M.(nm);
    M.(lg).Hidden = true;
end
end

function a = newActor(V, F, col, alpha)
if nargin == 0, V = zeros(0,3); F = zeros(0,3); col = [1 1 1]; alpha = 0; end
a = struct('Vertices', V, 'Faces', F - 1, 'Color', col, 'Transparency', alpha, ...
    'Translation', [0 0 0], 'Rotation', [0 0 0], 'Scale', [1 1 1], 'Hidden', false);
if nargin == 0, a.Faces = zeros(0,3); end
end

function [V, F] = addMesh(V, F, v, f)
F = [F; f + size(V,1)];
V = [V; v];
end

function [V, F] = makeBox(sz, c)
h = sz/2;
V = [-1 -1 -1; 1 -1 -1; 1 1 -1; -1 1 -1; -1 -1 1; 1 -1 1; 1 1 1; -1 1 1];
V = bsxfun(@plus, bsxfun(@times, V, h), c);
F = [1 3 2; 1 4 3; 5 6 7; 5 7 8; 1 2 6; 1 6 5; 2 3 7; 2 7 6; 3 4 8; 3 8 7; 4 1 5; 4 5 8];
end

function [V, F] = makeTri(s, c)
% flat equilateral triangle in the XY plane, pointing to +X
ang = [0 2*pi/3 4*pi/3]';
V = [c(1) + s*0.58*cos(ang), c(2) + s*0.58*sin(ang), c(3)*ones(3,1)];
F = [1 2 3];
end

function [V, F] = makeRing(r1, r2, t, n)
% annulus (ring) of thickness t around local Z
th = linspace(0, 2*pi, n+1)'; th(end) = [];
ci = [cos(th) sin(th)];
V = [r1*ci, -t/2*ones(n,1); r2*ci, -t/2*ones(n,1); r1*ci, t/2*ones(n,1); r2*ci, t/2*ones(n,1)];
F = [];
for i = 1:n
    j = mod(i, n) + 1;
    a1 = i; b1 = j; a2 = n+i; b2 = n+j; a3 = 2*n+i; b3 = 2*n+j; a4 = 3*n+i; b4 = 3*n+j;
    F = [F; a2 b2 b4; a2 b4 a4; a1 a3 b3; a1 b3 b1; a1 b1 b2; a1 b2 a2; a3 a4 b4; a3 b4 b3]; %#ok<AGROW>
end
end

function [V, F] = makeTube(path, r, n)
% tube of radius r along an Nx3 polyline, with end caps
N = size(path, 1);
T = zeros(N, 3);
T(2:N-1,:) = path(3:N,:) - path(1:N-2,:);
T(1,:) = path(2,:) - path(1,:);  T(N,:) = path(N,:) - path(N-1,:);
T = bsxfun(@rdivide, T, sqrt(sum(T.^2, 2)) + eps);
ref = [0 0 1]; if abs(T(1,:)*ref') > 0.9, ref = [1 0 0]; end
Nv = cross(T(1,:), ref); Nv = Nv / norm(Nv);
th = linspace(0, 2*pi, n+1); th(end) = [];
V = zeros(N*n, 3);
for i = 1:N
    if i > 1                                           % parallel transport
        Nv = Nv - (Nv*T(i,:)')*T(i,:); Nv = Nv / (norm(Nv) + eps);
    end
    B = cross(T(i,:), Nv);
    V((i-1)*n+(1:n), :) = bsxfun(@plus, path(i,:), r*(cos(th')*Nv + sin(th')*B));
end
F = zeros(2*(N-1)*n, 3); c = 0;
for i = 1:N-1
    for j = 1:n
        jn = mod(j, n) + 1;
        a = (i-1)*n + j; b = (i-1)*n + jn; a2 = i*n + j; b2 = i*n + jn;
        c = c + 1; F(c,:) = [a b b2];
        c = c + 1; F(c,:) = [a b2 a2];
    end
end
V = [V; path(1,:); path(N,:)];
c1 = N*n + 1; c2 = N*n + 2;
cap1 = [c1*ones(n,1), (2:n+1)', (1:n)']; cap1(end,2) = 1;
cap2 = [c2*ones(n,1), (N-1)*n + (1:n)', (N-1)*n + [2:n 1]'];
F = [F; cap1; cap2];
end

function P2 = smoothPath(P, n)
t = [0; cumsum(sqrt(sum(diff(P).^2, 2)))];
ti = linspace(0, t(end), n)';
P2 = [interp1(t, P(:,1), ti, 'pchip'), interp1(t, P(:,2), ti, 'pchip'), interp1(t, P(:,3), ti, 'pchip')];
end

function [V, F] = makeRim(R, zOff)
% 10-spoke alloy rim in local XY (wheel axis = local Z), offset to the tyre face
V = []; F = [];
[v, f] = makeRing(R - 0.028, R, 0.03, 60);     [V, F] = addMesh(V, F, v, f);   % rim lip
[v, f] = makeRing(0.0, 0.065, 0.035, 30);      [V, F] = addMesh(V, F, v, f);   % hub
ns = 10;
for k = 1:ns
    th = 2*pi*(k-1)/ns;
    L = R - 0.028 - 0.055;  c = (0.055 + L/2 + 0.01);
    [v, f] = makeBox([L 0.026 0.022], [c 0 0]);
    tw = 0.12;                                          % slight twist look
    Rz = [cos(th+tw) -sin(th+tw) 0; sin(th+tw) cos(th+tw) 0; 0 0 1];
    [V, F] = addMesh(V, F, (Rz * v')', f);
end
V(:,3) = V(:,3) + zOff;
end

function [V, F] = makeArch(xc, side, P)
% wheel-arch band around the wheel (in XZ), extruded across the tyre width
th = linspace(deg2rad(-8), deg2rad(188), 48)';
r1 = P.wheelR + 0.045;  r2 = P.wheelR + 0.115;
y1 = side*0.80;  y2 = side*1.185;
n = numel(th);
ci = [cos(th) sin(th)];
p1 = [xc + r1*ci(:,1), P.wheelZ + r1*ci(:,2)];      % inner arc
p2 = [xc + r2*ci(:,1), P.wheelZ + r2*ci(:,2)];      % outer arc
% outer edge flares out slightly at the bottom of the arch
flare = 0.03*(1 - sin(max(th, 0)));
V = [p1(:,1), y1*ones(n,1), p1(:,2);
     p2(:,1), y1*ones(n,1), p2(:,2);
     p1(:,1), y2*ones(n,1) + side*flare, p1(:,2);
     p2(:,1), y2*ones(n,1) + side*flare, p2(:,2)];
F = [];
for i = 1:n-1
    a1 = i; b1 = i+1; a2 = n+i; b2 = n+i+1; a3 = 2*n+i; b3 = 2*n+i+1; a4 = 3*n+i; b4 = 3*n+i+1;
    F = [F; a1 b1 b3; a1 b3 a3; a2 a4 b4; a2 b4 b2; a3 b3 b4; a3 b4 a4; a1 a2 b2; a1 b2 b1]; %#ok<AGROW>
end
F = [F; 1 3*n+1 n+1; 1 2*n+1 3*n+1; n 2*n 4*n; n 4*n 3*n];
end

function E = archEdge(xc, side, P)
th = linspace(deg2rad(-8), deg2rad(188), 48)';
r2 = P.wheelR + 0.115;
flare = 0.03*(1 - sin(max(th, 0)));
E = [xc + r2*cos(th), side*1.185 + side*flare + side*0.004, P.wheelZ + r2*sin(th)];
end

function [V, F, info] = makeBody(P)
% Lofted fastback EV shell: superellipse cross-sections along X.
xs   = [ 2.22  2.14  1.95  1.60  1.20  0.85  0.35 -0.25 -0.80 -1.30 -1.75 -2.05 -2.20];
ztop = [ 0.00  0.20  0.40  0.50  0.56  0.64  0.84  0.86  0.78  0.62  0.50  0.44  0.30];
zbot = [-0.30 -0.44 -0.50 -0.51 -0.51 -0.51 -0.51 -0.51 -0.51 -0.51 -0.50 -0.45 -0.30];
wid  = [ 0.60  0.86  0.99  1.05  1.06  1.07  1.08  1.08  1.08  1.07  1.04  0.94  0.70];
nX = 70;  nR = 56;
x = linspace(xs(1), xs(end), nX)';
zt = interp1(xs, ztop, x, 'pchip');  zb = interp1(xs, zbot, x, 'pchip');
w  = interp1(xs, wid,  x, 'pchip');
zbelt = min(zt - 0.04, 0.42);                      % shoulder / belt height
t = linspace(0, 2*pi, nR+1)'; t(end) = [];         % 0 = bottom centre, pi = top
V = zeros(nX*nR, 3);
for i = 1:nX
    zc = (zt(i) + zb(i))/2;  h = (zt(i) - zb(i))/2;
    e = 2/4.2;                                      % superellipse exponent
    yy = w(i) * sign(sin(t)) .* abs(sin(t)).^e;
    zz = zc - h * sign(cos(t)) .* abs(cos(t)).^e;
    up = max(zz - zbelt(i), 0) / max(zt(i) - zbelt(i), 1e-3);
    yy = yy .* (1 - 0.30*up.^1.4);                  % tumblehome (greenhouse)
    V((i-1)*nR + (1:nR), :) = [x(i)*ones(nR,1), yy, zz];
end
F = zeros(2*(nX-1)*nR, 3); c = 0;
for i = 1:nX-1
    for j = 1:nR
        jn = mod(j, nR) + 1;
        a = (i-1)*nR + j; b = (i-1)*nR + jn; a2 = i*nR + j; b2 = i*nR + jn;
        c = c + 1; F(c,:) = [a a2 b2];
        c = c + 1; F(c,:) = [a b2 b];
    end
end
cf = mean(V(1:nR,:), 1);  cr = mean(V((nX-1)*nR + (1:nR), :), 1);
V = [V; cf; cr];
iF = nX*nR + 1;  iR = nX*nR + 2;
F = [F; [iF*ones(nR,1), [2:nR 1]', (1:nR)']];
F = [F; [iR*ones(nR,1), (nX-1)*nR + (1:nR)', (nX-1)*nR + [2:nR 1]']];

% ---- feature lines for the edge glow (body sliced at fixed heights) ----
info.glowPaths = {};
for side = [1 -1]
    info.glowPaths{end+1} = levelLine(V, nX, nR, x, side,  0.36, zt > 0.44);   % belt line
    info.glowPaths{end+1} = levelLine(V, nX, nR, x, side, -0.06, true(nX,1));  % body crease
    info.glowPaths{end+1} = levelLine(V, nX, nR, x, side, -0.40, x > -1.95 & x < 2.0);  % sill
    % side-window outline (greenhouse)
    cab = x > -1.45 & x < 0.95 & zt > 0.62;
    base = levelLine(V, nX, nR, x, side, 0.44, cab);
    topz = zt - 0.075;
    top  = levelLine(V, nX, nR, x, side, topz, cab);
    if size(base,1) > 2 && size(top,1) > 2
        info.glowPaths{end+1} = [base; flipud(top); base(1,:)];
    end
end
rows = (1:nX)';
info.glowPaths{end+1} = outward(V((rows-1)*nR + round(nR/2) + 1, :));   % roof centre line
info.glowPaths = cellfun(@outward, info.glowPaths, 'UniformOutput', false);

% ---- light bars on the body surface ----
zDRL = 0.00;  zTail = 0.20;
info.drlL = surfaceBar(V, nX, nR, x, 1, zDRL, 0.20, 0.78, +1);
info.drlR = surfaceBar(V, nX, nR, x, -1, zDRL, 0.20, 0.78, +1);
info.tail = surfaceBar(V, nX, nR, x, 0, zTail, 0.0, 0.85, -1);
end

function L = levelLine(V, nX, nR, x, side, zq, mask)
% Points where the body surface on one side (side=+1 left, -1 right)
% crosses height zq. zq may be a scalar or one value per section.
if isscalar(zq), zq = zq*ones(nX,1); end
L = zeros(0,3);
for i = find(mask(:))'
    ring = V((i-1)*nR + (1:nR), :);
    if side > 0, sel = 1:floor(nR/2)+1; else, sel = [floor(nR/2)+1:nR 1]; end
    r = ring(sel, :);
    for j = 1:size(r,1)-1
        z1 = r(j,3) - zq(i); z2 = r(j+1,3) - zq(i);
        if z1 == 0 || z1*z2 < 0
            f = z1 / (z1 - z2);
            L(end+1, :) = [x(i), r(j,2) + f*(r(j+1,2) - r(j,2)), zq(i)]; %#ok<AGROW>
            break
        end
    end
end
end

function Q = outward(Q)
% push a surface curve slightly outward from the car's centre line
d = Q; d(:,1) = 0; d(:,3) = d(:,3) - 0.15;
n = sqrt(sum(d.^2, 2)) + eps;
Q = Q + 0.006 * bsxfun(@rdivide, d, n);
end

function B = surfaceBar(V, nX, nR, x, side, zq, y0, y1, endSign)
% Points on the body's front (endSign=+1) or rear (-1) surface at height zq
if side == 0, ys = linspace(-y1, y1, 40)'; else, ys = side*linspace(y0, y1, 20)'; end
B = zeros(numel(ys), 3);
if endSign > 0, order = 1:nX; else, order = nX:-1:1; end
for k = 1:numel(ys)
    for i = order
        ring = V((i-1)*nR + (1:nR), :);
        sel = abs(ring(:,3) - zq) < 0.12 & sign(ring(:,2)) == sign(ys(k) + eps);
        if any(sel) && max(abs(ring(sel,2))) >= abs(ys(k))
            B(k,:) = [x(i) + endSign*0.012, ys(k), zq];
            break
        end
    end
end
end
