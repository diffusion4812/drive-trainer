class_name TrqLims extends Object

# --- Inputs: Command Flags ---
var adj_const_ref_trq_off_req: bool = false
var adj_const_ref_trq_lim_opn_req: bool = false
var adj_const_ref_trq_lim_req: bool = false
var adj_ext_ref_trq_lim_req: bool = false
var adj_ext_ref_ten_trq_lim_req: bool = false
var adj_const_ref_ten_trq_lim_req: bool = false

# --- Inputs: Physical & Reference Values ---
var drv_peak_ovl_trq: float = 100.0
var const_ref_trq_lim: float = 50.0
var ext_ref_trq_lim_max: float = 80.0
var ext_ref_trq_lim_min: float = -80.0

var ext_ref_str_ten_abs: float = 0.0      # [kN]
var const_ref_ten_trq_lim: float = 0.0    # [kN]
var add_ref_str_ten_abs: float = 0.0      # [kN]
var add_ref_trq_for_strp: float = 0.0     # [kNm]

var act_dia_mm: float = 500.0
var gear_ratio: float = 1.0
var act_mot_trq: float = 0.0
var ref_trq_fric: float = 0.0            # Friction from table/calc

var drv_is_a_roll: bool = false
var tn_ctrl_or_ov_spd_in_neg_dir: bool = false

# --- Internal State ---
var _prev_trq_off_req: bool = false
var _prev_trq_opn_req: bool = false
var _current_ramped_limit: float = 0.0

# --- Outputs ---
var ref_trq_drv_min: float = 0.0
var ref_trq_drv_max: float = 0.0
var ref_trq_is_zero: bool = false

func update(ramp_speed: float, dt: float) -> void:
    # 1. Base Torque Limit Selection (Simple Torque)
    var t_ref_trq_lim: float = 0.0
    if adj_const_ref_trq_off_req:
        t_ref_trq_lim = 0.0
    elif adj_const_ref_trq_lim_opn_req:
        t_ref_trq_lim = drv_peak_ovl_trq
    elif adj_const_ref_trq_lim_req:
        t_ref_trq_lim = const_ref_trq_lim
    elif adj_ext_ref_trq_lim_req:
        t_ref_trq_lim = ext_ref_trq_lim_max
    else:
        t_ref_trq_lim = drv_peak_ovl_trq

    # 2. Tension Reference Calculation
    var t_ref_tn_trq_lim_kn: float = 0.0
    if adj_ext_ref_ten_trq_lim_req:
        t_ref_tn_trq_lim_kn = ext_ref_str_ten_abs
    elif adj_const_ref_ten_trq_lim_req:
        t_ref_tn_trq_lim_kn = const_ref_ten_trq_lim
    else:
        t_ref_tn_trq_lim_kn = max(ext_ref_str_ten_abs, const_ref_ten_trq_lim)

    # Convert Tension [kN] to Torque [kNm]
    var ref_abs_str_tens = t_ref_tn_trq_lim_kn + add_ref_str_ten_abs
    var t_ref_tn_trq_w_add = (act_dia_mm / 2000.0) * ref_abs_str_tens
    var t_ref_tn_trq_final = (t_ref_tn_trq_w_add + add_ref_trq_for_strp) / gear_ratio

    # 3. Final Torque Target Selection
    var target_limit: float = 0.0
    var simple_req = adj_const_ref_trq_off_req or adj_const_ref_trq_lim_opn_req or adj_const_ref_trq_lim_req or adj_ext_ref_trq_lim_req
    var tension_req = adj_ext_ref_ten_trq_lim_req or adj_const_ref_ten_trq_lim_req

    if simple_req:
        target_limit = t_ref_trq_lim
    elif tension_req:
        target_limit = t_ref_tn_trq_final
    else:
        target_limit = t_ref_tn_trq_final if t_ref_tn_trq_final != 0.0 else t_ref_trq_lim

    # 4. Edge Detection & Ramp Logic
    var r_trig_off = adj_const_ref_trq_off_req and not _prev_trq_off_req
    var f_trig_opn = _prev_trq_opn_req and not adj_const_ref_trq_lim_opn_req
    
    if r_trig_off or f_trig_opn:
        # Reset ramp to actual motor torque or a specific target
        var rst_val = abs(act_mot_trq)
        if f_trig_opn:
            rst_val = max(rst_val, abs(target_limit))
        _current_ramped_limit = rst_val

    # Perform Linear Ramp
    _current_ramped_limit = move_toward(_current_ramped_limit, abs(target_limit), ramp_speed * dt)
    _current_ramped_limit = clamp(_current_ramped_limit, 0.0, drv_peak_ovl_trq)

    # Update state trackers
    _prev_trq_off_req = adj_const_ref_trq_off_req
    _prev_trq_opn_req = adj_const_ref_trq_lim_opn_req
    
    # Output Flags
    ref_trq_is_zero = (_current_ramped_limit == 0.0) and adj_const_ref_trq_off_req

    # 5. Limits and Friction Offset
    var t_min: float = 0.0
    var t_max: float = 0.0
    
    if adj_ext_ref_trq_lim_req:
        t_min = ext_ref_trq_lim_min
        t_max = ext_ref_trq_lim_max
    else:
        t_min = -_current_ramped_limit
        t_max = _current_ramped_limit

    var friction_offs = 0.0 if adj_const_ref_trq_off_req else ref_trq_fric
    
    # Sanity check friction offsets (ensure friction doesn't push limit past 0 incorrectly)
    var f_offs_max = friction_offs
    if t_max <= abs(friction_offs) and friction_offs < 0.0:
        f_offs_max = -friction_offs
        
    var f_offs_min = friction_offs
    if abs(t_min) <= abs(friction_offs) and friction_offs > 0.0:
        f_offs_min = -friction_offs

    var final_min = t_min + f_offs_min
    var final_max = t_max + f_offs_max

    # 6. Directional / Roll Specific Overrides
    if not drv_is_a_roll and tn_ctrl_or_ov_spd_in_neg_dir and not adj_const_ref_trq_off_req and not adj_const_ref_trq_lim_req:
        ref_trq_drv_max = max(abs(drv_peak_ovl_trq), 0.0)
    else:
        ref_trq_drv_max = max(final_max, 0.0)

    if not drv_is_a_roll and not tn_ctrl_or_ov_spd_in_neg_dir and not adj_const_ref_trq_off_req and not adj_const_ref_trq_lim_req:
        ref_trq_drv_min = min(-abs(drv_peak_ovl_trq), 0.0)
    else:
        ref_trq_drv_min = min(final_min, 0.0)
