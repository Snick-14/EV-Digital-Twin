function [time_s, speed_mps] = EV_Drive_Cycle(cycleName, dt)
%EV_DRIVE_CYCLE  Generate a standard driving cycle.
%   [time_s, speed_mps] = EV_Drive_Cycle('NEDC', 1)
%   cycleName : 'NEDC' (1180 s, ~11.0 km), 'ECE15' (195 s, urban),
%               'EUDC' (400 s, extra-urban), or a .csv / .mat file name
%               with two columns [time_s, speed_kmh]. Use the file option
%               for WLTP or FTP-75 data if the team has those.
%   dt        : sample time in seconds (default 1)
%   Outputs are column vectors. time_s is in seconds and speed_mps in m/s.

if nargin < 1 || isempty(cycleName), cycleName = 'NEDC'; end
if nargin < 2 || isempty(dt),        dt = 1;            end

switch upper(cycleName)
    case 'ECE15'
        [tk, vk] = ece15();
    case 'EUDC'
        [tk, vk] = eudc();
    case 'NEDC'
        [t1, v1] = ece15();
        tk = t1; vk = v1;
        for k = 1:3                       % 4 x ECE-15
            tk = [tk; tk(end) + t1(2:end)]; %#ok<AGROW>
            vk = [vk; v1(2:end)];           %#ok<AGROW>
        end
        [t2, v2] = eudc();                % + EUDC
        tk = [tk; tk(end) + t2(2:end)];
        vk = [vk; v2(2:end)];
    otherwise                             % user-supplied file
        if exist(cycleName, 'file') ~= 2
            error('EV_Drive_Cycle:unknown', 'Unknown cycle or missing file: %s', cycleName);
        end
        [~, ~, ext] = fileparts(cycleName);
        if strcmpi(ext, '.mat')
            S = load(cycleName); fn = fieldnames(S); data = S.(fn{1});
        else
            data = readmatrix(cycleName);
        end
        tk = data(:,1); vk = data(:,2);
end

time_s    = (0:dt:tk(end)).';
speed_mps = interp1(tk, vk, time_s, 'linear') / 3.6;   % km/h -> m/s
speed_mps = max(speed_mps, 0);
end

% ---- ECE-15 urban cycle: break points [time s, speed km/h] ----
function [t, v] = ece15()
bp = [  0 0;  11 0;  15 15;  23 15;  28 0;  49 0;  61 32;  85 32;
       96 0; 117 0; 143 50; 155 50; 163 35; 176 35; 188 0; 195 0];
t = bp(:,1); v = bp(:,2);
end

% ---- EUDC extra-urban cycle: break points [time s, speed km/h] ----
function [t, v] = eudc()
bp = [  0 0;  20 0;  61 70; 111 70; 119 50; 188 50; 201 70; 251 70;
      286 100; 316 100; 336 120; 346 120; 380 0; 400 0];
t = bp(:,1); v = bp(:,2);
end
