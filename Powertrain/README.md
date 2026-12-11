# Member 1: EV Powertrain Modelling

The EV Digital Twin module for vehicle dynamics, driving cycle, motor torque/RPM/power and inverter losses.

## Files

| File | Purpose |
|---|---|
| `EV_Powertrain_Model.m` | **Main function.** Runs the powertrain over a full drive cycle and returns an `out` struct |
| `EV_Powertrain_Step.m` | Core physics for one time step. Shared by MATLAB and Simulink, so both give identical results |
| `EV_Powertrain_Params.m` | All parameters (one place to edit) |
| `EV_Drive_Cycle.m` | Generates NEDC / ECE-15 / EUDC, or loads a `[time_s, speed_kmh]` CSV/MAT (e.g. WLTP) |
| `build_Powertrain_Subsystem.m` | Builds `Powertrain_Subsystem.slx` automatically. An existing `.slx` is backed up, never deleted |
| `Powertrain_Subsystem.slx` | Simulink subsystem plus test harness (created by the build script) |
| `test_EV_Powertrain.m` | Test script: runs all tests, saves PNGs and `Powertrain_Test_Results.mat` |
| `figures/*.png` | Generated graphs |
| `Powertrain_Test_Results.mat` | Test results |

## How to run

```matlab
cd EV_Powertrain_Module
test_EV_Powertrain          % runs everything, builds the .slx, saves PNG + .mat
```
The test script does **not** run `clear` or `close all`. Your workspace variables and figures are left alone. It only replaces its own figures (tagged `EV_PT_test`) on a re-run.

Quick use:
```matlab
[t, v] = EV_Drive_Cycle('NEDC', 1);
out = EV_Powertrain_Model(t, v);              % defaults: flat road, 400 V
out = EV_Powertrain_Model(t, v, EV_Powertrain_Params(), 0, V_batt);  % V_batt: [N x 1] from Member 2, one value per sample
```

Rebuilding the Simulink model:
```matlab
build_Powertrain_Subsystem          % renames an existing .slx to Powertrain_Subsystem_backup_<date>.slx first
build_Powertrain_Subsystem('ask')   % asks before replacing; answer N to cancel
```
Requirements: MATLAB R2019b or newer. Simulink is needed for the `.slx` (it uses a MATLAB Function block).

## Integration interface (v1.1)

This is the contract with Members 2 and 3. Field names, units and signs below will not change without a version bump.

**Sign convention (everywhere, MATLAB and Simulink):** positive = traction / battery **discharge**; negative = regenerative braking / battery **charge**. Friction-brake torque is always ≤ 0.

### Inputs

| Name | Unit | Size | Description |
|---|---|---|---|
| `time_s` | s | N×1 | Time vector |
| `speed_mps` | m/s | N×1 | Vehicle speed (drive cycle) |
| `grade_rad` | rad | scalar or N×1 | Road grade (default 0) |
| `V_dc_V` | V | scalar or **N×1** | Battery terminal voltage **from Member 2, one value per sample** (default 400 V, the nominal voltage in Common_Parameters.m). Must be finite and > 0. A vector of the wrong length is rejected with an error |

In Simulink, the `Powertrain` subsystem has these inports: `speed_mps`, `accel_mps2`, `grade_rad`, `V_dc_V`. In the test harness `V_dc_V` comes from a **From Workspace** block (`sim_Vdc = [time_s, V_dc_V]`), so it can change at every step.

### Outputs

Simulink outport numbers are in brackets. Ports 1–8 keep their original order, so existing wiring still works.

| Name | Unit | Meaning | Used by |
|---|---|---|---|
| `motor_torque_Nm` [1] | Nm | **Achievable** (delivered) motor torque | Dashboard, Member 3 |
| `motor_rpm` [2] | rpm | Motor speed | Dashboard, Member 3 |
| `P_mech_W` [3] | W | Motor shaft power (`T·ω`) | Member 3 |
| `P_motor_loss_W` [4] | W | Motor losses (≥ 0) | Member 3 (baseline) |
| `P_inv_loss_W` [5] | W | Inverter losses (≥ 0) | Member 3 (baseline) |
| `P_dc_W` [6] | W | **Battery load power**: + discharge, − charge | **Member 2** |
| `I_dc_A` [7] | A | **Battery current** = `P_dc / V_dc`: + discharge, − charge | **Member 2** |
| `F_trac_N` [8] | N | **Requested** tractive force (same as `F_trac_req_N`, kept for compatibility) | Dashboard |
| `T_motor_req_Nm` [9] | Nm | **Requested** motor torque (before limits) | Dashboard, Member 3 |
| `F_trac_ach_N` [10] | N | **Achievable** tractive force at the wheels (motor + friction brakes) | Dashboard |
| `T_regen_Nm` [11] | Nm | Regenerative torque at the motor shaft (≤ 0) | Dashboard, Member 2 |
| `T_brake_fric_Nm` [12] | Nm | Friction-brake torque at the wheels (≤ 0) | Dashboard |
| `torque_limited` [13] | 0/1 | 1 if traction **or** regen torque is saturated | Dashboard |
| `regen_limited` [14] | 0/1 | 1 if regen torque is saturated (friction brakes cover the rest) | Dashboard |

Extra MATLAB-only fields: `F_trac_req_N`, `F_motor_ach_N` (motor-only part of the achievable force), `T_wheel_Nm`, `T_wheel_ach_Nm`, `T_regen_wheel_Nm` (regen torque at the wheel), `drive_limited`, `accel_mps2`, `F_roll_N`, `F_aero_N`, `F_grade_N`, `F_acc_N`, `eta_motor`, `eta_inv`, `V_dc_V`, `distance_m`, `E_dc_cum_Wh`. Scalars: `total_distance_km`, `E_dc_Wh`, `E_traction_Wh`, `E_regen_Wh`, `E_fric_brake_Wh`, `E_motor_loss_Wh`, `E_inv_loss_Wh`, `consumption_Wh_per_km`, `n_drive_limited`, `n_regen_limited`, `sign_convention`, `interface_version`.

**Requested vs achievable:**
- *Traction:* if the cycle asks for more than the motor can give, `T_motor_req_Nm > motor_torque_Nm`, `F_trac_ach_N < F_trac_N`, and `drive_limited = torque_limited = 1`.
- *Braking:* the motor gives up to the regen limit (`T_regen_Nm`). Any remaining braking goes to the friction brakes (`T_brake_fric_Nm`), so `F_trac_ach_N = F_trac_N` and `regen_limited = torque_limited = 1`.

## Equations

**Vehicle dynamics (road load)**
- Rolling: `F_roll = m·g·Crr·cos(θ)`
- Aerodynamic: `F_aero = ½·ρ·Cd·A·v²`
- Grade: `F_grade = m·g·sin(θ)`
- Inertia: `F_acc = k_rot·m·a`, where `a = dv/dt` (central difference)
- Total: `F_trac = F_roll + F_aero + F_grade + F_acc`

**Wheel to motor**
- `T_wheel = F_trac·r_w`, `ω_m = v·G/r_w`, `rpm = ω_m·60/(2π)`
- Motoring: `T_m = T_wheel/(G·η_gear)`. Braking: `T_m = T_wheel·η_gear/G`
- Drive limit: `T_m ≤ min(T_max, P_max/ω_m)` (constant torque, then constant power)
- Regen limit: `|T_m| ≤ min(T_regen_max, P_regen_max/ω_m)·min(1, v/v_regen_min)`. The rest of the braking torque goes to the friction brakes: `T_brake_fric = T_wheel − T_m·G/η_gear` (≤ 0)
- Saturation flags: `drive_limited = T_req > T_drive_lim`, `regen_limited = T_req < −T_regen_lim`, `torque_limited = drive_limited OR regen_limited`
- Achievable wheel torque: `T_m·G·η_gear` (motoring) or `T_m·G/η_gear + T_brake_fric` (braking). `F_trac_ach = T_wheel_ach / r_w`
- `P_mech = T_m·ω_m`

**Motor losses:** `P_motor_loss = k_cu·T² + k_fe·ω + k_wind·ω³ + P_m0`

**Inverter losses (3-phase, 6 switches)**
- Phase current: `I_ph = |T_m|/Kt`
- Conduction: `P_cond = 3·R_cond·I_ph²`
- Switching: `P_sw = 6·f_sw·E_sw_ref·(I_ph/I_ref)·(V_dc/V_ref)`
- `P_inv_loss = P_cond + P_sw + P_inv0`

**DC side:** `P_dc = P_mech + P_motor_loss + P_inv_loss`, `I_dc = P_dc / V_dc`

## Parameters (`EV_Powertrain_Params.m`)

> **Source: `Parameters/Common_Parameters.m`, the project specification.** The vehicle, motor, drivetrain and battery-voltage values are copied as plain numbers, so the file stays usable inside the Simulink block. `test_EV_Powertrain` checks that all 13 shared values still match `Common_Parameters.m` (test "Parameters match Common_Parameters.m"). If the project spec changes, update both files, or the test fails. Values marked `[MODULE]` in the file are Member 1 modelling assumptions that `Common_Parameters.m` does not define.


| Parameter | Value | Unit |
|---|---|---|
| `m_veh` | 1900 | kg |
| `k_rot` | 1.05 | – |
| `Crr` | 0.010 | – |
| `Cd` / `A_front` | 0.28 / 2.30 | – / m² |
| `r_wheel` | 0.32 | m |
| `G_ratio` / `eta_gear` | 9 / 0.96 | – |
| `T_max` / `P_max` / `rpm_max` | 300 / 150 000 / 12 000 | Nm / W / rpm |
| `T_regen_max` / `P_regen_max` | 200 [MODULE] / 32 000 (80 A max charge current × 400 V) | Nm / W |
| `Kt` | 0.80 | Nm/A |
| `k_cu`, `k_fe`, `k_wind`, `P_m0` | 0.02, 1.5, 1e-6, 100 | see file |
| `V_dc_nom` | 400 | V |
| `f_sw`, `E_sw_ref`, `R_cond`, `P_inv0` | 10 kHz, 20 mJ, 1.5 mΩ, 30 W | see file |

## Typical results (NEDC, flat road, 400 V, project parameters)
About 10.8 km, 121 Wh/km at the DC bus, 460 Wh regenerated, peak motor torque 84 Nm, peak motor speed about 8,950 rpm, peak DC power 42.9 kW, and 0–100 km/h in 7.9 s. No traction saturation on NEDC. Regen hits its limit in 25 samples (the 32 kW battery charge limit at high speed, and the low-speed fade-out), and the friction brakes cover the rest.

## Tests (`test_EV_Powertrain.m`)

| Group | What is checked |
|---|---|
| NEDC | Finite outputs, distance, torque/speed limits, plausible Wh/km, losses ≥ 0, no traction saturation, regen + friction = requested braking force |
| Sign convention | `P_dc` and `I_dc` always have the same sign; traction gives +, strong regen gives −; regen and friction torque ≤ 0 |
| Performance | Full-throttle 0–100 km/h |
| Constant speed | 60 km/h flat vs 5 % grade, road load matches a hand calculation |
| **Regen braking** | Hard stop 100→0 km/h at 3 m/s²: regen saturation detected and flagged in `torque_limited`, friction brakes used, braking force fully met, battery charged |
| **Traction saturation** | 6 m/s² demand: `drive_limited` set, achievable < requested force and torque |
| **Battery voltage input** | V_dc ramp 400→300 V per sample: used at each step, `I_dc = P_dc/V_dc`, mechanical side unchanged, wrong-length input rejected |
| **Simulink vs MATLAB** | NEDC with a varying V_dc, and the hard-brake case. Errors are reported **separately for traction and regen**, plus friction torque and the `regen_limited` flag |

## Changes in v1.1 (review corrections)

1. Parameters now follow the project specification in `Common_Parameters.m` (1,900 kg, 0.32 m wheels, 9:1, 300 Nm / 150 kW / 12,000 rpm, 400 V), with an automatic consistency test.
2. `torque_limited` now detects regen saturation as well as traction saturation. Added separate `drive_limited` and `regen_limited` flags.
3. New outputs for requested vs achievable force and torque: `F_trac_req_N`, `F_trac_ach_N`, `T_motor_req_Nm`.
4. Regen and friction braking are kept separate: `T_regen_Nm` / `T_regen_wheel_Nm` vs `T_brake_fric_Nm`, plus `E_fric_brake_Wh`.
5. Per-sample battery voltage is validated in MATLAB. In Simulink, V_dc is now a time series (From Workspace) instead of a constant.
6. The integration interface is documented (table above), with `interface_version = '1.1'`. Simulink ports 1–8 are unchanged and ports 9–14 are new.
7. Sign convention is stated in the code and README and checked by tests.
8. The Simulink comparison now covers traction and regen braking separately, with a varying voltage.
9. Removed `clear; close all; clc;` from the test script.
10. `build_Powertrain_Subsystem` backs up an existing `.slx` (or asks first with `'ask'`) instead of deleting it.


## Assumptions
1. Longitudinal dynamics only. No tyre slip, no lateral dynamics, and the vehicle is modelled as a point mass.
2. A single-speed gearbox with constant efficiency.
3. The motor loss model is analytical (coefficients, not a measured map). **Member 3 can replace it with an efficiency map** by editing section 5 of `EV_Powertrain_Step.m`, as long as the output names stay the same.
4. The inverter model is an averaged loss model with no switching dynamics. Switching loss scales linearly with current and voltage.
5. The drive cycle is followed exactly (backward-facing model). The `torque_limited` flag marks samples where the motor cannot deliver the requested torque.
6. Auxiliary loads (HVAC, 12 V) are not included. Add them at integration if needed.
7. Constant air density, flat road unless a grade is given, and no wind.
8. NEDC is built from its official break-point table, with the ECE-15 gear-shift micro-steps simplified, so the distance is about 10.8 km instead of 11.0 km.
