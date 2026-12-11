# EV Digital Twin Dashboard v2 (with the 3D EV model)

**Tested in MATLAB R2026b (MATLAB Online):** the model build (2.1 s), the 3D view, and the dashboard (starts in about 1-3 s) all work. Drive-cycle playback runs the full 600 s with no errors. See `Dashboard_v2_screenshot.jpg` and `3D_Model_v2_screenshot.jpg`.

## Run (MATLAB R2026b)
1. Copy these files into `EV_Digital_Twin_Final/Dashboard/`, next to `EV_Complete_3D_Model.mat` and `Dashboard_Integration_Data.mat`.
   Important: if you already have older copies of these files open in the MATLAB editor, close them before copying. Overwriting an open file can leave it empty (0 bytes).
2. In MATLAB:
```matlab
cd('EV_Digital_Twin_Final/Dashboard')
EV_Digital_Twin_Dashboard_v2
```
The first start builds `EV_Complete_3D_Model_v2.mat` from your original model, which takes a few seconds.

## Layout
- **Header:** title, drive mode (traction / regenerative braking), integration status, time.
- **Left (battery):** SOC and SOH gauges, temperature gauge, voltage and current.
- **Centre:** the live 3D EV digital twin. Rotate and zoom with the mouse. Buttons: Iso / Front / Side / Top views, Body ON/OFF (shows the chassis), and **Play drive cycle**. The time slider scrubs through the 600 s run.
- **Right (powertrain):** motor RPM gauge, motor torque, motor power, vehicle speed, motor and inverter efficiency.
- **Bottom:** SOC history, battery power (baseline vs optimized, regen shaded), and energy-saving KPIs.

During playback the wheels turn and the body glow turns green while regenerating. The battery modules show SOC, and the HV cables brighten with battery power. All gauges and the chart cursors follow the time slider.

## Files
| File | Purpose |
|---|---|
| `EV_Digital_Twin_Dashboard_v2.m` | The dashboard app (programmatic App Designer-style class) |
| `EV_Dashboard_Signals.m` | Turns `res` into dashboard signals (km/h, rpm, torque, power, mode) |
| `Build_EV_Model_v2.m`, `Render_EV_Model.m` | Upgraded 3D model and renderer |
| `Show_EV_Model_v2.m`, `Create_EV_Render_PNG_v2.m` | Standalone 3D view and PNG export |
| `Dashboard_v2_screenshot.jpg`, `3D_Model_v2_screenshot.jpg` | Screenshots from the test run |

## Notes and assumptions
- The original `EV_Digital_Twin_Dashboard.mlapp` is not changed. An `.mlapp` can only be written by App Designer, so v2 is a code-based app built on the same `matlab.apps.AppBase` class. Component names from the original are kept: `Gauge` (SOC), `Gauge_3` (SOH), `Gauge_2` (temperature), `Label`..`Label_4` (rpm, torque, power, speed), `SOCTrendAxes`, `ENERGYSAVINGLabel`, `LeftPanel`, `RightPanel`, `DVEHICLEDIGITALTWINPanel`.
- `res.out.speed` is taken as m/s (Integration_Interface: `vehicle_speed_mps`) and shown in km/h.
- Motor RPM uses wheel radius 0.32 m and gear ratio 9 from `Common_Parameters.m` (read automatically if it is on the MATLAB path).
- Motor shaft power = DC traction power − inverter loss − motor loss. Regen torque is from `res.out.regen_torque`. Negative values mean regenerating.
- In the original app, the RPM / torque / power / speed labels were never filled in (they always showed 0). v2 fills them in.
- If the 3D model cannot be loaded, the centre panel falls back to the PNG render.

## Troubleshooting
- **"Unrecognized function or variable"**: the current folder must be `EV_Digital_Twin_Final/Dashboard`.
- **MATLAB stays "Busy" and nothing opens**: check that `Build_EV_Model_v2.m` and `Render_EV_Model.m` are not 0 bytes (`dir *.m`). If they are, copy them again from the zip.
- **The window is larger than the screen**: maximise it, or set `app.UIFigure.Position = [50 50 1300 800];`.
