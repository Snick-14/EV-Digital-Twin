# EV Digital Twin

A physics-based digital twin of an electric vehicle, built in MATLAB as a 3-member team project:
the powertrain (motor, inverter, gearbox, regenerative braking), the battery (SOC, SOH, temperature)
and energy optimization are joined through one data interface and shown on a live 3D dashboard.

![Dashboard](docs/dashboard.jpg)

## Results
- Powertrain model: 32 of 32 automated checks pass
- NEDC drive cycle: 121.1 Wh/km over 10.8 km, 460 Wh recovered by regenerative braking
- 0–100 km/h in 7.89 s, simulated top speed 160.9 km/h
- Dashboard run: 11.5 % energy saving from regenerative braking (485 → 429 Wh/km)

## Project layout
| Folder | Contents |
|---|---|
| `Powertrain/` | Motor, inverter and gearbox model, NEDC drive cycle, Simulink subsystem builder, tests |
| `Parameters/` | `Common_Parameters.m`, shared vehicle parameters |
| `Integration/` | Data interface between the modules, contract checks, `Run_EV_Digital_Twin.m` |
| `Dashboard/` | App Designer dashboard, 3D EV model, integration data |
| `docs/` | Screenshots and test figures |

## How to run (MATLAB R2026b)
```matlab
cd EV_Digital_Twin          % the repository folder
Verify_EV_Digital_Twin      % powertrain tests, integration, 3D model build
cd Dashboard
EV_Digital_Twin_Dashboard_v2
```
Simulink is optional: without it the Simulink comparison test is skipped.

## Figures
| | |
|---|---|
| ![](docs/figures/01_drive_cycle.png) | ![](docs/figures/04_power_flow.png) |
| ![](docs/figures/05_torque_speed_envelope.png) | ![](docs/figures/08_acceleration_performance.png) |
