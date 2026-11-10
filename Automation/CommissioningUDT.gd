class_name CommissioningUDT

static func get_full_schema() -> Dictionary:
	return {
		"InhibitCwGAndCmd": {"type": "Bool", "desc": "Overwrite CwG and CSI Command"},
		
		"CwG": {
			"type": "PlcDvcCwG",
			"fields": {
				"SupplyOk": {"type": "Bool", "desc": "Voltage supply disturbance-free"},
				"CnvOn": {"type": "Bool", "desc": "Switch-on supply equipment"},
				"CnvOff": {"type": "Bool", "desc": "Switch-off supply equipment"},
				"CnvOff2": {"type": "Bool", "desc": "OFF2, pulse disable, coast down"},
				"EmOff": {"type": "Bool", "desc": "Emergency-Off (OFF3, quick stop)"},
				"QStop": {"type": "Bool", "desc": "Quickstop for the group"},
				"StartRls": {"type": "Bool", "desc": "Start release"},
				"RunRls": {"type": "Bool", "desc": "Run release"},
				"Mode": {"type": "Byte", "desc": "Mode (2=DIS; 5=MANU; 8=AUTO...)"},
				"AutoStart": {"type": "Bool", "desc": "Start mode automatic"},
				"AutoStop": {"type": "Bool", "desc": "Stop mode automatic"},
				"ARunP": {"type": "Bool", "desc": "Auto run positive"},
				"ARunN": {"type": "Bool", "desc": "Auto run negative"},
				"AStop": {"type": "Bool", "desc": "Auto stop"},
				"MRunP": {"type": "Bool", "desc": "Manual run positive"},
				"MRunN": {"type": "Bool", "desc": "Manual run negative"},
				"MStop": {"type": "Bool", "desc": "Manual stop"},
				"Ack": {"type": "Bool", "desc": "Fault acknowledgement"},
				"FplLock": {"type": "Bool", "desc": "Lock faceplate operation"},
				"HMILocal": {"type": "Bool", "desc": "Operated from local HMI"},
				"CnctGrp": {"type": "Bool", "desc": "Connect object to group"},
				"DcntGrp": {"type": "Bool", "desc": "Disconnect object from group"},
				"HoldRun": {"type": "Bool", "desc": "Hold run on mode change"},
				"Bit35": {"type": "Bool", "desc": "Spare"},
				"Bit36": {"type": "Bool", "desc": "Spare"},
				"GroupID": {"type": "DWord", "desc": "ID of the group owner"}
			}
		},
		
		"Cmd": {
			"type": "DT_TrpDrvRoll_Command",
			"fields": {
				"Gen": {
					"type": "DT_Command_Gen",
					"fields": {
						"Pp": {"type": "Bool", "desc": "Positive"},
						"Pn": {"type": "Bool", "desc": "Negative"},
						"Stop": {"type": "Bool", "desc": "Stop"}
					}
				},
				"Inv": {
					"type": "DT_Command_Inv",
					"fields": {
						"SwOn": {"type": "Bool", "desc": "Switch On"},
						"SwOff": {"type": "Bool", "desc": "Switch Off"},
						"MdlTmpOn": {"type": "Bool", "desc": "Modulation Temp On"},
						"MdlPrmOn": {"type": "Bool", "desc": "Modulation Perm On"},
						"MdlOff": {"type": "Bool", "desc": "Modulation Off"},
						"EOff": {"type": "Bool", "desc": "Emergency Off"},
						"AuxOn": {"type": "Bool", "desc": "Auxiliary On"},
						"AuxOff": {"type": "Bool", "desc": "Auxiliary Off"}
					}
				},
				"TrpDrv": {
					"type": "DT_Command_TrpDrvRoll",
					"fields": {
						"Cmd": {
							"type": "DT_Command_TrpDrvRoll_CtrlDW",
							"fields": {
								"AdjRefTrqLimOpn": {"type": "Bool", "desc": "Adj Ref Torque Limit Open"},
								"AdjRefTrqOff": {"type": "Bool", "desc": "Adj Ref Torque Off"},
								"InvTrqIRst": {"type": "Bool", "desc": "Inverter Torque I Reset"},
								"TnCtrlOrOvSpdOn": {"type": "Bool", "desc": "Tension/Overspeed On"},
								"TnCtrlOrOvSpdOff": {"type": "Bool", "desc": "Tension/Overspeed Off"},
								"TnCtrlOrOvSpdInNegDir": {"type": "Bool", "desc": "Tension/Overspeed Neg Dir"},
								"TnCtrlOrOvSpdInPosDir": {"type": "Bool", "desc": "Tension/Overspeed Pos Dir"},
								"Spare8": {"type": "Bool", "desc": "Spare"},
								"Spare9": {"type": "Bool", "desc": "Spare"},
								"Spare10": {"type": "Bool", "desc": "Spare"},
								"Spare11": {"type": "Bool", "desc": "Spare"},
								"Spare12": {"type": "Bool", "desc": "Spare"},
								"Spare13": {"type": "Bool", "desc": "Spare"},
								"Spare14": {"type": "Bool", "desc": "Spare"},
								"Spare15": {"type": "Bool", "desc": "Spare"},
								"Spare16": {"type": "Bool", "desc": "Spare"}
							}
						},
						"ExtRefSpdRmpNo": {"type": "UDInt", "desc": "Ext Ref Speed Ramp No"},
						"ExtRefLinSpdLoc": {"type": "UDInt", "desc": "Ext Ref Linear Speed Loc"},
						"ExtRefLinSpdLeadFact": {"type": "Real", "desc": "Ext Ref Linear Speed Lead Factor"},
						"BypsUseOfSpdRlsCond": {"type": "Bool", "desc": "Bypass Speed Release Cond"}
					}
				},
				"LinSpd": { "type": "DT_Command_Ref", "fields": _get_ref_fields() },
				"RotSpd": { "type": "DT_Command_Ref", "fields": _get_ref_fields() },
				"TrqLim": { "type": "DT_Command_Ref", "fields": _get_ref_fields() },
				"TnTrqLim": { "type": "DT_Command_Ref", "fields": _get_ref_fields() }
			}
		},
		
		"OverwriteSpdRef": {"type": "Bool", "desc": "Overwrite inverter speed reference"},
		"SpdRef": {"type": "Real", "desc": "[rpm] UNRAMPED speed reference"},
		"OverwriteAddTrq": {"type": "Bool", "desc": "Overwrite additional torque limit"},
		"AddTrq": {"type": "Real", "desc": "[kNm] Additional torque limit"},
		"OverwriteSPCTrqLims": {"type": "Bool", "desc": "Overwrite SPC torque limits"},
		"SPCTrqLimPos": {"type": "Real", "desc": "[kNm] Positive SPC torque limit"},
		"SPCTrqLimNeg": {"type": "Real", "desc": "[kNm] Negative SPC torque limit"},
		"SPCTrqLims=FricTrq": {"type": "Bool", "desc": "Overwrite SPC with friction torque"},
		"ForceOFF3": {"type": "Bool", "desc": "Force converter OFF3 true"}
	}

static func _get_ref_fields() -> Dictionary:
	return {
		"AdjToRefVal": {"type": "Bool", "desc": "Adjust to Reference Value"},
		"AdjToExtRef": {"type": "Bool", "desc": "Adjust to External Reference"},
		"RefVal": {"type": "Real", "desc": "Reference Value"},
		"RefValAccUp": {"type": "Real", "desc": "Acceleration Up"},
		"RefValAccDn": {"type": "Real", "desc": "Acceleration Down"}
	}
