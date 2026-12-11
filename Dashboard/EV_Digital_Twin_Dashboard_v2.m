classdef EV_Digital_Twin_Dashboard_v2 < matlab.apps.AppBase
%EV_DIGITAL_TWIN_DASHBOARD_V2  EV digital-twin dashboard with the live 3D EV model.
%
%   Run from the Dashboard folder:   >> EV_Digital_Twin_Dashboard_v2
%
%   Layout (dark "hologram" style, like the reference image):
%     header  : title, drive mode, regen and simulation status, time
%     left    : battery monitoring (SOC, SOH, temperature, voltage, current)
%     centre  : rotatable 3D EV digital twin (EV_Complete_3D_Model_v2.mat)
%               with view buttons, body-glass toggle and drive-cycle playback
%     right   : powertrain monitoring (motor rpm, torque, power, speed,
%               motor and inverter efficiency)
%     bottom  : SOC history, battery power (baseline vs optimized), energy KPIs
%
%   Data: Dashboard_Integration_Data.mat (variable res) from Members 2 and 3.
%   During playback the wheels turn, the body glow turns green when
%   regenerating and blue when driving, the battery modules show SOC, and
%   the HV cables brighten with battery power.
%
%   Written as a programmatic app (same AppBase class as App Designer
%   apps). The original EV_Digital_Twin_Dashboard.mlapp is not changed.
%   Component names from the original app are kept (Gauge, Gauge_2,
%   Gauge_3, Label..Label_4, SOCTrendAxes, ENERGYSAVINGLabel, LeftPanel,
%   RightPanel, DVEHICLEDIGITALTWINPanel).

    % ---------------- components ----------------
    properties (Access = public)
        UIFigure                   matlab.ui.Figure
        MainGrid                   matlab.ui.container.GridLayout
        HeaderGrid                 matlab.ui.container.GridLayout
        TitleLabel                 matlab.ui.control.Label
        SubtitleLabel              matlab.ui.control.Label
        ModeLabel                  matlab.ui.control.Label
        ModeLamp                   matlab.ui.control.Lamp
        StatusLabel                matlab.ui.control.Label
        StatusLamp                 matlab.ui.control.Lamp
        TimeLabel                  matlab.ui.control.Label
        BodyGrid                   matlab.ui.container.GridLayout
        % left: battery
        LeftPanel                  matlab.ui.container.Panel
        BATTERYSOCLabel            matlab.ui.control.Label
        Gauge                      matlab.ui.control.Gauge
        GaugeLabel                 matlab.ui.control.Label
        BATTERYSOHLabel            matlab.ui.control.Label
        Gauge_3                    matlab.ui.control.Gauge
        Gauge_3Label               matlab.ui.control.Label
        BATTERYTEMPCLabel          matlab.ui.control.Label
        Gauge_2                    matlab.ui.control.LinearGauge
        Gauge_2Label               matlab.ui.control.Label
        VoltageValue               matlab.ui.control.Label
        CurrentValue               matlab.ui.control.Label
        % centre: 3D twin
        DVEHICLEDIGITALTWINPanel   matlab.ui.container.Panel
        ModelAxes                  matlab.ui.control.UIAxes
        Image                      matlab.ui.control.Image
        IsoButton                  matlab.ui.control.Button
        FrontButton                matlab.ui.control.Button
        SideButton                 matlab.ui.control.Button
        TopButton                  matlab.ui.control.Button
        GlassButton                matlab.ui.control.StateButton
        PlayButton                 matlab.ui.control.StateButton
        TimeSlider                 matlab.ui.control.Slider
        % right: powertrain
        RightPanel                 matlab.ui.container.Panel
        POWERTRAINMONITORINGLabel  matlab.ui.control.Label
        RPMGauge                   matlab.ui.control.Gauge
        MOTORRPMrpmLabel           matlab.ui.control.Label
        Label                      matlab.ui.control.Label
        MOTORTORQUENmLabel         matlab.ui.control.Label
        Label_2                    matlab.ui.control.Label
        MOTORPOWERkWLabel          matlab.ui.control.Label
        Label_3                    matlab.ui.control.Label
        VEHICLESPPEDkmhLabel       matlab.ui.control.Label
        Label_4                    matlab.ui.control.Label
        MotorEffValue              matlab.ui.control.Label
        InverterEffValue           matlab.ui.control.Label
        % bottom
        BottomGrid                 matlab.ui.container.GridLayout
        SOCTrendAxes               matlab.ui.control.UIAxes
        PowerAxes                  matlab.ui.control.UIAxes
        KPIPanel                   matlab.ui.container.Panel
        ENERGYSAVINGLabel          matlab.ui.control.Label
        RecoveredValue             matlab.ui.control.Label
        WhkmValue                  matlab.ui.control.Label
        DistanceValue              matlab.ui.control.Label
    end

    % ---------------- state ----------------
    properties (Access = private)
        AppFolder   char
        S           struct            % dashboard signals (EV_Dashboard_Signals)
        Model       struct            % EV_Model actors
        H           struct            % patch handles from Render_EV_Model
        Spin        struct            % wheel spin data
        Idx         double = 1        % current sample
        PlayTimer                     % timer for playback
        SocCursor
        PowCursor
        ModelOK     logical = false
    end

    properties (Constant, Access = private)
        BG     = [0.012 0.018 0.035]
        PANEL  = [0.020 0.038 0.085]
        TILE   = [0.035 0.065 0.135]
        CYAN   = [0.00 0.85 1.00]
        TEXT   = [0.90 0.96 1.00]
        DIM    = [0.55 0.70 0.85]
        GREEN  = [0.25 1.00 0.55]
        ORANGE = [1.00 0.55 0.10]
        DEFAULT_VIEW = [125 21]
    end

    % =====================================================================
    methods (Access = private)

        function startupFcn(app)
            % ---- data ----
            dataFile = fullfile(app.AppFolder, 'Dashboard_Integration_Data_v2.mat');   % from Run_EV_Digital_Twin
            if ~exist(dataFile, 'file')
                dataFile = fullfile(app.AppFolder, 'Dashboard_Integration_Data.mat');
            end
            d = load(dataFile, 'res');
            prm = struct('wheelRadius', 0.32, 'gearRatio', 9);
            try                                      % use project parameters if on the path
                p = Common_Parameters();
                prm.wheelRadius = p.vehicle.wheelRadius;
                prm.gearRatio   = p.motor.gearRatio;
            catch
            end
            app.S = EV_Dashboard_Signals(d.res, prm);
            n = numel(app.S.time_s);

            % ---- 3D model ----
            app.loadAndRenderModel();

            % ---- static charts ----
            app.drawCharts();

            % ---- KPIs ----
            app.ENERGYSAVINGLabel.Text = sprintf('%.2f %%', app.S.energy_saving_pct);
            app.RecoveredValue.Text = sprintf('Recovered by regen:  %.0f Wh', app.S.recovered_Wh);
            app.WhkmValue.Text = sprintf('Consumption:  %.0f  \x2192  %.0f Wh/km', ...
                app.S.whkm_baseline, app.S.whkm_optimized);
            app.DistanceValue.Text = sprintf('Distance:  %.1f km   |   Duration:  %.0f s', ...
                app.S.distance_km, app.S.time_s(end));
            if app.S.converged
                app.StatusLabel.Text = 'INTEGRATION: CONVERGED';
                app.StatusLamp.Color = app.GREEN;
            else
                app.StatusLabel.Text = 'INTEGRATION: CHECK';
                app.StatusLamp.Color = app.ORANGE;
            end

            % ---- slider and first frame (show the final state like the original app) ----
            app.TimeSlider.Limits = [1 max(n, 2)];
            app.TimeSlider.MajorTicks = round(linspace(1, n, 4));
            app.TimeSlider.MajorTickLabels = arrayfun(@(i) sprintf('%gs', app.S.time_s(i)), ...
                round(linspace(1, n, 4)), 'UniformOutput', false);
            app.updateAt(n);

            % console summary, as in the original app
            fprintf('\n===== EV DIGITAL TWIN DASHBOARD v2 =====\n');
            fprintf('Battery SOC: %.2f %%\n', app.S.soc_pct(end));
            fprintf('Battery SOH: %.2f %%\n', app.S.soh_pct(end));
            fprintf('Battery Temperature: %.2f C\n', app.S.temp_C(end));
            fprintf('Energy Saving: %.2f %%\n', app.S.energy_saving_pct);
            fprintf('Data file: %s\nPowertrain values: %s\n', dataFile, app.S.source);
        end

        % -----------------------------------------------------------------
        function loadAndRenderModel(app)
            v2File   = fullfile(app.AppFolder, 'EV_Complete_3D_Model_v2.mat');
            origFile = fullfile(app.AppFolder, 'EV_Complete_3D_Model.mat');
            try
                if ~exist(v2File, 'file')
                    Build_EV_Model_v2(origFile, v2File);
                end
                m = load(v2File, 'EV_Model');
                app.Model = m.EV_Model;
                app.H = Render_EV_Model(app.Model, app.ModelAxes, 'View', app.DEFAULT_VIEW, 'Studio', false);
                app.ModelAxes.BackgroundColor = app.BG;
                try
                    app.ModelAxes.Interactions = [rotateInteraction zoomInteraction];
                catch
                end
                app.prepareSpin();
                app.ModelOK = true;
                app.Image.Visible = 'off';
            catch ME
                warning('EV_Dashboard:model', '3D model not shown: %s', ME.message);
                app.ModelAxes.Visible = 'off';
                img = fullfile(app.AppFolder, 'EV_3D_Dashboard_v2.png');
                if ~exist(img, 'file'), img = fullfile(app.AppFolder, 'EV_Dashboard_3D_Render.png'); end
                if exist(img, 'file'), app.Image.ImageSource = img; app.Image.Visible = 'on'; end
            end
        end

        function prepareSpin(app)
            % wheel, rim, brake disc and hub patches rotate about their wheel centre
            wheels = {'FrontLeftWheel','FrontRightWheel','RearLeftWheel','RearRightWheel'};
            centres = zeros(numel(wheels), 3);
            for k = 1:numel(wheels)
                centres(k,:) = app.Model.(wheels{k}).Translation(:)';
            end
            names = fieldnames(app.H);
            sel = false(size(names));
            for k = 1:numel(names)
                nm = names{k};
                sel(k) = ~isempty(regexp(nm, '^(FrontLeft|FrontRight|RearLeft|RearRight)Wheel(_Rim)?$', 'once')) ...
                      || ~isempty(regexp(nm, '^(BrakeDisc|WheelHub)_\d+$', 'once'));
            end
            names = names(sel);
            sp = struct('h', {}, 'base', {}, 'c', {});
            for k = 1:numel(names)
                h = app.H.(names{k});
                V = h.Vertices;
                c0 = mean(V, 1);
                [~, w] = min(sum(bsxfun(@minus, centres(:,[1 3]), c0([1 3])).^2, 2));
                c = [centres(w,1), 0, centres(w,3)];
                sp(end+1) = struct('h', h, 'base', bsxfun(@minus, V, c), 'c', c); %#ok<AGROW>
            end
            app.Spin = struct('parts', sp, 'theta', 0);
        end

        function spinWheels(app, dTheta)
            if ~app.ModelOK || isempty(app.Spin.parts), return; end
            app.Spin.theta = mod(app.Spin.theta + dTheta, 2*pi);
            th = app.Spin.theta;
            R = [cos(th) 0 sin(th); 0 1 0; -sin(th) 0 cos(th)];   % about +Y (rolling forward)
            for k = 1:numel(app.Spin.parts)
                p = app.Spin.parts(k);
                if isvalid(p.h)
                    p.h.Vertices = bsxfun(@plus, (R * p.base')', p.c);
                end
            end
        end

        % -----------------------------------------------------------------
        function drawCharts(app)
            s = app.S;
            ax = app.SOCTrendAxes;
            styleAxes(app, ax);
            plot(ax, s.time_s, s.soc_pct, 'LineWidth', 2, 'Color', app.CYAN);
            title(ax, 'BATTERY SOC HISTORY', 'Color', app.CYAN);
            xlabel(ax, 'Time (s)'); ylabel(ax, 'SOC (%)');
            lo = floor(min(s.soc_pct) - 1); hi = ceil(max(s.soc_pct) + 1);
            ylim(ax, [max(lo, 0) min(hi, 100)]);
            xlim(ax, [s.time_s(1) s.time_s(end)]);
            app.SocCursor = xline(ax, s.time_s(end), 'Color', [0.85 0.92 1], 'LineWidth', 1);

            ax = app.PowerAxes;
            styleAxes(app, ax);
            hold(ax, 'on');
            plot(ax, s.time_s, s.P_baseline_kW, 'LineWidth', 1.4, 'Color', [0.55 0.60 0.70]);
            plot(ax, s.time_s, s.P_optimized_kW, 'LineWidth', 1.8, 'Color', app.CYAN);
            area(ax, s.time_s, -s.regen_power_kW, 'FaceColor', app.GREEN, 'FaceAlpha', 0.35, 'EdgeColor', 'none');
            yline(ax, 0, 'Color', [0.35 0.45 0.55]);
            hold(ax, 'off');
            title(ax, 'BATTERY POWER  (+ discharge / - regen)', 'Color', app.CYAN);
            xlabel(ax, 'Time (s)'); ylabel(ax, 'Power (kW)');
            xlim(ax, [s.time_s(1) s.time_s(end)]);
            lg = legend(ax, {'Baseline', 'Optimized', 'Regen'}, 'Location', 'northeast');
            lg.TextColor = app.TEXT; lg.Color = app.PANEL; lg.EdgeColor = [0.1 0.3 0.5]; lg.AutoUpdate = 'off';
            app.PowCursor = xline(ax, s.time_s(end), 'Color', [0.85 0.92 1], 'LineWidth', 1);
        end

        function styleAxes(app, ax)
            ax.Color = [0.025 0.045 0.085];
            ax.XColor = [0.8 0.9 1]; ax.YColor = [0.8 0.9 1];
            ax.GridColor = [0.2 0.4 0.6]; ax.GridAlpha = 0.35;
            ax.FontName = 'Arial'; ax.FontSize = 11;
            ax.BackgroundColor = app.PANEL;
            grid(ax, 'on'); box(ax, 'on');
        end

        % -----------------------------------------------------------------
        function updateAt(app, k)
            s = app.S;
            k = max(1, min(numel(s.time_s), round(k)));
            app.Idx = k;

            % battery
            app.Gauge.Value   = min(max(s.soc_pct(k), 0), 100);
            app.GaugeLabel.Text = sprintf('%.2f %%', s.soc_pct(k));
            app.Gauge_3.Value = min(max(s.soh_pct(k), 0), 100);
            app.Gauge_3Label.Text = sprintf('%.2f %%', s.soh_pct(k));
            app.Gauge_2.Value = min(max(s.temp_C(k), app.Gauge_2.Limits(1)), app.Gauge_2.Limits(2));
            app.Gauge_2Label.Text = sprintf('%.2f %sC', s.temp_C(k), char(176));
            app.VoltageValue.Text = sprintf('%.1f V', s.voltage_V(k));
            app.CurrentValue.Text = sprintf('%+.1f A', s.current_A(k));
            if s.current_A(k) < 0, app.CurrentValue.FontColor = app.GREEN;
            else, app.CurrentValue.FontColor = app.TEXT; end

            % powertrain
            app.RPMGauge.Value = min(max(s.motor_rpm(k), 0), app.RPMGauge.Limits(2));
            app.Label.Text   = sprintf('%.0f', s.motor_rpm(k));
            app.Label_2.Text = sprintf('%.1f', s.motor_torque_Nm(k));
            app.Label_3.Text = sprintf('%.1f', s.motor_power_kW(k));
            app.Label_4.Text = sprintf('%.1f', s.speed_kmh(k));
            neg = s.motor_power_kW(k) < 0;
            app.Label_2.FontColor = ifelse(neg, app.GREEN, app.CYAN);
            app.Label_3.FontColor = ifelse(neg, app.GREEN, app.CYAN);
            app.MotorEffValue.Text    = sprintf('Motor efficiency:  %.1f %%', s.motor_eff_pct(k));
            app.InverterEffValue.Text = sprintf('Inverter efficiency:  %.1f %%', s.inverter_eff_pct(k));

            % header
            switch s.mode(k)
                case -1, app.ModeLabel.Text = 'MODE: REGENERATIVE BRAKING'; app.ModeLamp.Color = app.GREEN;
                case  1, app.ModeLabel.Text = 'MODE: TRACTION';             app.ModeLamp.Color = app.CYAN;
                otherwise, app.ModeLabel.Text = 'MODE: COAST';              app.ModeLamp.Color = app.DIM;
            end
            app.TimeLabel.Text = sprintf('t = %.0f s', s.time_s(k));
            if abs(app.TimeSlider.Value - k) > 0.5, app.TimeSlider.Value = k; end
            if ~isempty(app.SocCursor) && isvalid(app.SocCursor), app.SocCursor.Value = s.time_s(k); end
            if ~isempty(app.PowCursor) && isvalid(app.PowCursor), app.PowCursor.Value = s.time_s(k); end

            % 3D model reacts to the state
            if app.ModelOK
                if s.mode(k) < 0, glow = app.GREEN; else, glow = [0.45 0.85 1.00]; end
                setColor(app, 'EV_Body_EdgeGlow', glow);
                socF = min(max((s.soc_pct(k) - 20) / 80, 0), 1);
                setColor(app, 'BatteryModules', [0.10 0.25 0.60] + socF*[0.04 0.17 0.40]);
                pf = min(abs(s.batt_power_kW(k)) / 40, 1);
                cab = [1.00 0.30 0.02] + pf*[0 0.25 0.08];
                if s.batt_power_kW(k) < 0, cab = [0.30 1.00 0.45]; end
                for c = {'HV_Cable_Motor_1','HV_Cable_Motor_2','HV_Cable_Battery_1','HV_Cable_Battery_2'}
                    setColor(app, c{1}, cab);
                end
            end
        end

        function setColor(app, nm, col)
            if ~isfield(app.H, nm) || ~isvalid(app.H.(nm)), return; end
            h = app.H.(nm);
            if strcmp(h.FaceColor, 'interp')
                h.FaceVertexCData = repmat(col, size(h.Vertices, 1), 1);
            else
                h.FaceColor = col;
            end
        end

        % ------------------------- callbacks ----------------------------
        function onView(app, v)
            if app.ModelOK, view(app.ModelAxes, v(1), v(2)); end
        end

        function onGlass(app, ~)
            if ~app.ModelOK, return; end
            vis = app.GlassButton.Value;
            for nm = {'EV_Redesigned_Body', 'EV_Body_EdgeGlow'}
                if isfield(app.H, nm{1}), app.H.(nm{1}).Visible = vis; end
            end
            if vis, app.GlassButton.Text = 'Body: ON'; else, app.GlassButton.Text = 'Body: OFF'; end
        end

        function onSlider(app, event)
            app.updateAt(event.Value);
        end

        function onPlay(app, ~)
            if app.PlayButton.Value
                app.PlayButton.Text = 'Pause';
                if app.Idx >= numel(app.S.time_s), app.updateAt(1); end
                if isempty(app.PlayTimer) || ~isvalid(app.PlayTimer)
                    app.PlayTimer = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.06, ...
                        'BusyMode', 'drop', 'TimerFcn', @(~, ~) app.tick());
                end
                start(app.PlayTimer);
            else
                app.PlayButton.Text = 'Play drive cycle';
                app.stopTimer();
            end
        end

        function tick(app)
            if ~isvalid(app) || isempty(app.UIFigure) || ~isvalid(app.UIFigure), return; end
            n = numel(app.S.time_s);
            k = app.Idx + 2;                                    % 2 samples per frame
            if k > n
                app.PlayButton.Value = false; app.PlayButton.Text = 'Play drive cycle';
                app.stopTimer(); return
            end
            app.updateAt(k);
            app.spinWheels(0.012 * app.S.wheel_radps(k));       % visual spin rate
            drawnow limitrate
        end

        function stopTimer(app)
            if ~isempty(app.PlayTimer) && isvalid(app.PlayTimer)
                stop(app.PlayTimer);
            end
        end

        function onClose(app, ~)
            delete(app);
        end

        % ---------------------- component creation ----------------------
        function createComponents(app)
            app.UIFigure = uifigure('Visible', 'off');
            app.UIFigure.Color = app.BG;
            app.UIFigure.Position = [60 60 1500 900];
            app.UIFigure.Name = 'EV Digital Twin Dashboard';
            app.UIFigure.CloseRequestFcn = createCallbackFcn(app, @onClose, true);

            app.MainGrid = uigridlayout(app.UIFigure, [3 1]);
            app.MainGrid.RowHeight = {62, '1x', 250};
            app.MainGrid.Padding = [10 10 10 10];
            app.MainGrid.RowSpacing = 8;
            app.MainGrid.BackgroundColor = app.BG;

            % ---------- header ----------
            app.HeaderGrid = uigridlayout(app.MainGrid, [2 7]);
            app.HeaderGrid.Layout.Row = 1;
            app.HeaderGrid.ColumnWidth = {'1x', 16, 250, 16, 230, 110, 10};
            app.HeaderGrid.RowHeight = {'1x', 18};
            app.HeaderGrid.Padding = [12 4 12 4];
            app.HeaderGrid.RowSpacing = 0;
            app.HeaderGrid.BackgroundColor = app.PANEL;
            app.TitleLabel = mkLabel(app, app.HeaderGrid, 'EV DIGITAL TWIN', 24, app.CYAN, 'bold');
            app.TitleLabel.Layout.Row = 1; app.TitleLabel.Layout.Column = 1;
            app.SubtitleLabel = mkLabel(app, app.HeaderGrid, ...
                'Physics-based powertrain efficiency and battery health monitoring', 11, app.DIM, 'normal');
            app.SubtitleLabel.Layout.Row = 2; app.SubtitleLabel.Layout.Column = 1;
            app.ModeLamp = uilamp(app.HeaderGrid); app.ModeLamp.Layout.Row = [1 2]; app.ModeLamp.Layout.Column = 2;
            app.ModeLabel = mkLabel(app, app.HeaderGrid, 'MODE: -', 13, app.TEXT, 'bold');
            app.ModeLabel.Layout.Row = [1 2]; app.ModeLabel.Layout.Column = 3;
            app.StatusLamp = uilamp(app.HeaderGrid); app.StatusLamp.Layout.Row = [1 2]; app.StatusLamp.Layout.Column = 4;
            app.StatusLabel = mkLabel(app, app.HeaderGrid, 'INTEGRATION', 13, app.TEXT, 'bold');
            app.StatusLabel.Layout.Row = [1 2]; app.StatusLabel.Layout.Column = 5;
            app.TimeLabel = mkLabel(app, app.HeaderGrid, 't = 0 s', 16, app.CYAN, 'bold');
            app.TimeLabel.Layout.Row = [1 2]; app.TimeLabel.Layout.Column = 6;
            app.TimeLabel.HorizontalAlignment = 'right';

            % ---------- body: left / centre / right ----------
            app.BodyGrid = uigridlayout(app.MainGrid, [1 3]);
            app.BodyGrid.Layout.Row = 2;
            app.BodyGrid.ColumnWidth = {270, '1x', 270};
            app.BodyGrid.Padding = [0 0 0 0];
            app.BodyGrid.ColumnSpacing = 8;
            app.BodyGrid.BackgroundColor = app.BG;

            % left: battery
            app.LeftPanel = mkPanel(app, app.BodyGrid, 'BATTERY MONITORING');
            app.LeftPanel.Layout.Column = 1;
            g = uigridlayout(app.LeftPanel, [9 2]);
            g.RowHeight = {22, '1x', 22, 22, '1x', 22, 22, 50, 46};
            g.ColumnWidth = {'1x', '1x'};
            g.BackgroundColor = app.PANEL; g.RowSpacing = 4; g.Padding = [10 8 10 8];
            app.BATTERYSOCLabel = mkLabel(app, g, 'BATTERY SOC (%)', 13, app.CYAN, 'bold', 1, [1 2]);
            app.Gauge = mkGauge(app, g, 'circular', [0 100], 2, [1 2]);
            app.Gauge.ScaleColors = {[1 0.3 0.25], [1 0.75 0.1], app.CYAN};
            app.Gauge.ScaleColorLimits = [0 20; 20 40; 40 100];
            app.GaugeLabel = mkLabel(app, g, '-', 14, app.TEXT, 'bold', 3, [1 2]);
            app.GaugeLabel.HorizontalAlignment = 'center';
            app.BATTERYSOHLabel = mkLabel(app, g, 'BATTERY SOH (%)', 13, app.CYAN, 'bold', 4, [1 2]);
            app.Gauge_3 = mkGauge(app, g, 'circular', [0 100], 5, [1 2]);
            app.Gauge_3.ScaleColors = {[1 0.3 0.25], [1 0.75 0.1], app.GREEN};
            app.Gauge_3.ScaleColorLimits = [0 70; 70 80; 80 100];
            app.Gauge_3Label = mkLabel(app, g, '-', 14, app.TEXT, 'bold', 6, [1 2]);
            app.Gauge_3Label.HorizontalAlignment = 'center';
            app.BATTERYTEMPCLabel = mkLabel(app, g, sprintf('TEMP (%sC)', char(176)), 13, app.CYAN, 'bold', 7, 1);
            app.Gauge_2Label = mkLabel(app, g, '-', 14, app.TEXT, 'bold', 7, 2);
            app.Gauge_2Label.HorizontalAlignment = 'right';
            app.Gauge_2 = mkGauge(app, g, 'linear', [0 60], 8, [1 2]);
            app.Gauge_2.MajorTicks = 0:10:60;
            app.Gauge_2.ScaleColors = {app.CYAN, [1 0.75 0.1], [1 0.3 0.25]};
            app.Gauge_2.ScaleColorLimits = [0 40; 40 50; 50 60];
            app.VoltageValue = mkTileValue(app, g, 'VOLTAGE', 9, 1);
            app.CurrentValue = mkTileValue(app, g, 'CURRENT', 9, 2);

            % centre: 3D twin
            app.DVEHICLEDIGITALTWINPanel = mkPanel(app, app.BodyGrid, '3D VEHICLE DIGITAL TWIN');
            app.DVEHICLEDIGITALTWINPanel.Layout.Column = 2;
            g = uigridlayout(app.DVEHICLEDIGITALTWINPanel, [2 7]);
            g.RowHeight = {'1x', 34};
            g.ColumnWidth = {54, 60, 54, 50, 90, 130, '1x'};
            g.BackgroundColor = app.BG; g.Padding = [4 4 4 6]; g.ColumnSpacing = 6;
            app.ModelAxes = uiaxes(g);
            app.ModelAxes.Layout.Row = 1; app.ModelAxes.Layout.Column = [1 7];
            app.ModelAxes.BackgroundColor = app.BG; app.ModelAxes.Color = app.BG;
            app.ModelAxes.XColor = 'none'; app.ModelAxes.YColor = 'none'; app.ModelAxes.ZColor = 'none';
            app.Image = uiimage(g);
            app.Image.Layout.Row = 1; app.Image.Layout.Column = [1 7];
            app.Image.Visible = 'off';
            app.IsoButton   = mkButton(app, g, 'Iso',   1, @(~, ~) app.onView(app.DEFAULT_VIEW));
            app.FrontButton = mkButton(app, g, 'Front', 2, @(~, ~) app.onView([90 6]));
            app.SideButton  = mkButton(app, g, 'Side',  3, @(~, ~) app.onView([180 4]));
            app.TopButton   = mkButton(app, g, 'Top',   4, @(~, ~) app.onView([0 90]));
            app.GlassButton = uibutton(g, 'state', 'Text', 'Body: ON', 'Value', true);
            app.GlassButton.Layout.Row = 2; app.GlassButton.Layout.Column = 5;
            styleButton(app, app.GlassButton);
            app.GlassButton.ValueChangedFcn = createCallbackFcn(app, @onGlass, true);
            app.PlayButton = uibutton(g, 'state', 'Text', 'Play drive cycle', 'Value', false);
            app.PlayButton.Layout.Row = 2; app.PlayButton.Layout.Column = 6;
            styleButton(app, app.PlayButton);
            app.PlayButton.ValueChangedFcn = createCallbackFcn(app, @onPlay, true);
            app.TimeSlider = uislider(g);
            app.TimeSlider.Layout.Row = 2; app.TimeSlider.Layout.Column = 7;
            app.TimeSlider.FontColor = app.DIM;
            app.TimeSlider.ValueChangingFcn = createCallbackFcn(app, @onSlider, true);
            app.TimeSlider.ValueChangedFcn  = createCallbackFcn(app, @onSlider, true);

            % right: powertrain
            app.RightPanel = mkPanel(app, app.BodyGrid, 'POWERTRAIN MONITORING');
            app.RightPanel.Layout.Column = 3;
            g = uigridlayout(app.RightPanel, [8 2]);
            g.RowHeight = {22, '1.4x', 22, 54, 54, 54, 22, 22};
            g.ColumnWidth = {'1x', '1x'};
            g.BackgroundColor = app.PANEL; g.RowSpacing = 6; g.Padding = [10 8 10 8];
            app.POWERTRAINMONITORINGLabel = mkLabel(app, g, 'MOTOR SPEED', 13, app.CYAN, 'bold', 1, [1 2]);
            app.RPMGauge = mkGauge(app, g, 'circular', [0 12000], 2, [1 2]);
            app.RPMGauge.MajorTicks = 0:2000:12000;
            app.RPMGauge.MajorTickLabels = {'0','2k','4k','6k','8k','10k','12k'};
            app.RPMGauge.ScaleColors = {app.CYAN, [1 0.75 0.1], [1 0.3 0.25]};
            app.RPMGauge.ScaleColorLimits = [0 9000; 9000 10500; 10500 12000];
            app.MOTORRPMrpmLabel = mkLabel(app, g, 'MOTOR RPM (rpm)', 12, app.DIM, 'bold', 3, 1);
            app.Label = mkLabel(app, g, '0', 18, app.CYAN, 'bold', 3, 2);
            app.Label.HorizontalAlignment = 'right';
            [app.MOTORTORQUENmLabel, app.Label_2] = mkTile(app, g, 'TORQUE (Nm)', 4, [1 2]);
            [app.MOTORPOWERkWLabel,  app.Label_3] = mkTile(app, g, 'POWER (kW)', 5, [1 2]);
            [app.VEHICLESPPEDkmhLabel, app.Label_4] = mkTile(app, g, 'SPEED (km/h)', 6, [1 2]);
            app.MotorEffValue    = mkLabel(app, g, 'Motor efficiency: -', 12, app.TEXT, 'normal', 7, [1 2]);
            app.InverterEffValue = mkLabel(app, g, 'Inverter efficiency: -', 12, app.TEXT, 'normal', 8, [1 2]);

            % ---------- bottom ----------
            app.BottomGrid = uigridlayout(app.MainGrid, [1 3]);
            app.BottomGrid.Layout.Row = 3;
            app.BottomGrid.ColumnWidth = {'1x', '1.2x', 330};
            app.BottomGrid.Padding = [0 0 0 0]; app.BottomGrid.ColumnSpacing = 8;
            app.BottomGrid.BackgroundColor = app.BG;
            app.SOCTrendAxes = uiaxes(app.BottomGrid); app.SOCTrendAxes.Layout.Column = 1;
            app.PowerAxes    = uiaxes(app.BottomGrid); app.PowerAxes.Layout.Column = 2;
            app.KPIPanel = mkPanel(app, app.BottomGrid, 'ENERGY SAVING');
            app.KPIPanel.Layout.Column = 3;
            g = uigridlayout(app.KPIPanel, [4 1]);
            g.RowHeight = {'1.6x', '1x', '1x', '1x'};
            g.BackgroundColor = app.PANEL; g.Padding = [12 6 12 8];
            app.ENERGYSAVINGLabel = mkLabel(app, g, '-', 38, app.GREEN, 'bold', 1, 1);
            app.ENERGYSAVINGLabel.HorizontalAlignment = 'center';
            app.RecoveredValue = mkLabel(app, g, '-', 13, app.TEXT, 'normal', 2, 1);
            app.WhkmValue      = mkLabel(app, g, '-', 13, app.TEXT, 'normal', 3, 1);
            app.DistanceValue  = mkLabel(app, g, '-', 12, app.DIM, 'normal', 4, 1);

            app.UIFigure.Visible = 'on';
        end

        % ------------------------ small builders ------------------------
        function L = mkLabel(app, parent, txt, sz, col, wt, row, column)
            L = uilabel(parent);
            L.Text = txt; L.FontName = 'Arial'; L.FontSize = sz;
            L.FontColor = col; L.FontWeight = wt;
            if nargin >= 7, L.Layout.Row = row; end
            if nargin >= 8, L.Layout.Column = column; end
            L.BackgroundColor = 'none';
        end

        function P = mkPanel(app, parent, ttl)
            P = uipanel(parent);
            P.Title = ttl;
            P.FontName = 'Arial'; P.FontSize = 13; P.FontWeight = 'bold';
            P.ForegroundColor = app.CYAN;
            P.BackgroundColor = app.PANEL;
            P.BorderColor = [0.051 0.349 0.549];
            P.HighlightColor = [0.051 0.349 0.549];
        end

        function G = mkGauge(app, parent, style, lim, row, column)
            G = uigauge(parent, style);
            G.Limits = lim;
            G.BackgroundColor = app.TILE;
            G.FontName = 'Arial'; G.FontColor = app.TEXT;
            G.Layout.Row = row; G.Layout.Column = column;
        end

        function [T, V] = mkTile(app, parent, ttl, row, column)
            p = uipanel(parent);
            p.Layout.Row = row; p.Layout.Column = column;
            p.BackgroundColor = app.TILE; p.BorderColor = [0.05 0.25 0.45];
            g = uigridlayout(p, [1 2]);
            g.ColumnWidth = {'1.4x', '1x'}; g.Padding = [8 2 8 2];
            g.BackgroundColor = app.TILE;
            T = mkLabel(app, g, ttl, 12, app.DIM, 'bold', 1, 1);
            V = mkLabel(app, g, '0', 22, app.CYAN, 'bold', 1, 2);
            V.HorizontalAlignment = 'right';
        end

        function V = mkTileValue(app, parent, ttl, row, column)
            p = uipanel(parent);
            p.Layout.Row = row; p.Layout.Column = column;
            p.BackgroundColor = app.TILE; p.BorderColor = [0.05 0.25 0.45];
            g = uigridlayout(p, [2 1]);
            g.RowHeight = {14, '1x'}; g.Padding = [6 2 6 2]; g.RowSpacing = 0;
            g.BackgroundColor = app.TILE;
            mkLabel(app, g, ttl, 10, app.DIM, 'bold', 1, 1);
            V = mkLabel(app, g, '-', 15, app.TEXT, 'bold', 2, 1);
        end

        function B = mkButton(app, parent, txt, column, cb)
            B = uibutton(parent, 'push', 'Text', txt);
            B.Layout.Row = 2; B.Layout.Column = column;
            B.ButtonPushedFcn = cb;
            styleButton(app, B);
        end

        function styleButton(app, B)
            B.BackgroundColor = app.TILE;
            B.FontColor = app.CYAN;
            B.FontName = 'Arial'; B.FontWeight = 'bold';
        end
    end

    % =====================================================================
    methods (Access = public)

        function app = EV_Digital_Twin_Dashboard_v2
            app.AppFolder = fileparts(mfilename('fullpath'));
            createComponents(app)
            registerApp(app, app.UIFigure)
            runStartupFcn(app, @startupFcn)
            if nargout == 0
                clear app
            end
        end

        function delete(app)
            if ~isempty(app.PlayTimer) && isvalid(app.PlayTimer)
                stop(app.PlayTimer); delete(app.PlayTimer);
            end
            delete(app.UIFigure)
        end
    end
end

function out = ifelse(c, a, b)
if c, out = a; else, out = b; end
end
