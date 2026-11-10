## Motor.gd ──────────────────────────────────────────────────────────────────
## Simplified three-phase AC induction motor.
##
## Electrical model (per-phase equivalent, steady-state-inspired):
##   • The drive supplies a torque-producing current  Iq  (A).
##   • A constant magnetising current  Id  maintains rated air-gap flux.
##   • Stator phase currents are reconstructed from the dq frame.
##   • Electromagnetic torque: Te = (3/2) · p · λ_r · Iq
##     where  λ_r = Lm · Id  (rotor flux linkage, simplified constant-flux).
##
## Mechanical model:
##   J · dω/dt = Te − T_load − B · ω
##
## Slip is tracked for display but does NOT feed back into the torque model
## (the drive's current loop already handles that coupling).
## ─────────────────────────────────────────────────────────────────────────
class_name Motor extends Node

# ── Nameplate ──────────────────────────────────────────────────────────────
var rated_speed_rpm : float = 1450.0   # Synchronous ≈ 1500 rpm, rated slip ≈ 3 %
var rated_torque_nm : float = 480.0
var pole_pairs      : int   = 2        # p

# ── Equivalent-circuit parameters ─────────────────────────────────────────
var lm              : float = 0.12     # Magnetising inductance (H)
var id_rated        : float = 8.0      # Rated magnetising (flux) current Id (A)
var inertia         : float = 0.06     # J  (kg·m²)
var friction        : float = 0.008    # B  (N·m·s/rad)

# ── State ──────────────────────────────────────────────────────────────────
var omega_r         : float = 0.0      # Rotor speed (rad/s)
var omega_s         : float = 0.0      # Stator frequency (rad/s) — set by drive
var theta_s         : float = 0.0      # Stator flux angle accumulator (rad)
var total_system_inertia : float = 0.0 # Motor + Reflected Load (kg·m²)

# ── Outputs ────────────────────────────────────────────────────────────────
var electromagnetic_torque : float = 0.0  # Te (N·m)
var slip                   : float = 0.0  # Fractional slip
var load_torque            : float = 0.0  # External load (N·m)

## Approximate three-phase stator currents [ia, ib, ic] (A)
var phase_currents : Vector3 = Vector3.ZERO

# ──────────────────────────────────────────────────────────────────────────
func get_speed_rpm()       -> float: return omega_r * 60.0 / TAU
func get_sync_speed_rpm()  -> float: return omega_s * 60.0 / TAU

## Drive calls this each tick to push the commanded stator frequency.
func set_stator_omega(ws: float) -> void:
	omega_s = ws

func set_load_torque(t_nm: float) -> void:
	load_torque = t_nm

func update_system_physics(reflected_j: float) -> void:
	# Combined inertia = Motor J + Reflected Gearbox/Load J
	total_system_inertia = inertia + reflected_j

## Advance one integration step.
## iq_a : torque-producing current supplied by drive (A)
func step(iq_a: float, dt: float) -> void:
	# ── Rotor flux linkage (simplified: Lm · Id_rated = const) ────────────
	var lambda_r : float = lm * id_rated

	# ── Electromagnetic torque  Te = (3/2)·p·λ_r·Iq ──────────────────────
	electromagnetic_torque = 1.5 * float(pole_pairs) * lambda_r * iq_a
	electromagnetic_torque = clamp(electromagnetic_torque,
								   -rated_torque_nm * 2.5,
									rated_torque_nm * 2.5)

	# ── Mechanical equation ───────────────────────────────────────────────
	# Use total_system_inertia instead of just motor 'inertia'
	var j_eff = total_system_inertia if total_system_inertia > 0 else inertia
	var alpha : float = (electromagnetic_torque - load_torque - friction * omega_r) / j_eff
	omega_r  += alpha * dt

	# ── Slip ──────────────────────────────────────────────────────────────
	slip = (omega_s - omega_r) / omega_s if (absf(omega_s) > 0.01) else 0.0

	# ── Stator flux angle ─────────────────────────────────────────────────
	theta_s   = fmod(theta_s + omega_s * dt, TAU)

	# ── Three-phase currents (dq → abc via inverse Park + Id component) ───
	# is = sqrt(Id² + Iq²) at angle theta_s (field-oriented)
	var id    : float = id_rated
	# ia = id·cos(θ) − iq·sin(θ),  rotated by 0 / −120° / +120°
	phase_currents = Vector3(
		id * cos(theta_s)             - iq_a * sin(theta_s),
		id * cos(theta_s - TAU / 3.0) - iq_a * sin(theta_s - TAU / 3.0),
		id * cos(theta_s + TAU / 3.0) - iq_a * sin(theta_s + TAU / 3.0)
	)

## Torque constant in N·m/A, consistent with step(): Te = 1.5 · p · Lm · Id · Iq
func get_kt() -> float:
	return 1.5 * float(pole_pairs) * lm * id_rated
