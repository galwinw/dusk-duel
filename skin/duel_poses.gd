extends RefCounted
## Every key pose of the sword fighter, as data. Model space: x = the fighter's LEFT, y = up from the
## floor, z = forward (toward the opponent). The fighter is right-handed, right foot leading.
##
## A pose says where the body is, not what every bone does:
##   "@hips": pelvis offset from standing            "Hips" / "Spine" / "Chest" / "UpperChest" / "Neck" / "Head":
##   "@rfoot" / "@lfoot": ankle positions                Vector3(pitch, yaw, roll) in degrees about the model's axes
##   "@rtoe" / "@ltoe": where the toes point             (+pitch bows forward, +yaw turns to the left, +roll leans right)
##   "@rknee" / "@lknee": where the knee points
##   "@hilt": where the sword's guard is, "@blade": where the blade points, "@edge": where its edge faces
##   "@relbow" / "@lelbow": where the elbows point
##   "@lhand" (+ "@lpalm", "@lfingers"): the left hand leaves the sword and goes here
## DuelSkin solves legs and both arms by IK every frame, so the hands never leave the hilt.

# Feet as in kendo and kenjutsu: close, nearly parallel, right foot leading (about 0.4 m apart; measured kendo is 0.33).
const RF := Vector3(-0.10, 0.10, 0.19)
const LF := Vector3(0.10, 0.10, -0.17)
const RTOE := Vector3(-0.10, 0, 1)
const LTOE := Vector3(0.26, 0, 0.97)


static func body(hips: Vector3, yaw: float, pitch: float, chest_yaw: float, rfoot := RF, lfoot := LF,
		rtoe := RTOE, ltoe := LTOE, roll := 0.0) -> Dictionary:
	var turn := yaw + chest_yaw
	return {
		"@hips": hips, "Hips": Vector3(pitch * 0.45, yaw, roll * 0.5), "Spine": Vector3(pitch * 0.2, chest_yaw * 0.3, roll * 0.25),
		"Chest": Vector3(pitch * 0.2, chest_yaw * 0.4, roll * 0.25), "UpperChest": Vector3(pitch * 0.15, chest_yaw * 0.3, 0),
		"Neck": Vector3(-pitch * 0.3, -turn * 0.35, -roll * 0.4), "Head": Vector3(-pitch * 0.3, -turn * 0.5, -roll * 0.4),
		"@rfoot": rfoot, "@lfoot": lfoot, "@rtoe": rtoe, "@ltoe": ltoe,
		"@rknee": Vector3(rtoe.x - 0.12, 0, 1), "@lknee": Vector3(ltoe.x, 0, ltoe.z),
	}


static func sword(base: Dictionary, hilt: Vector3, blade: Vector3, more := {}) -> Dictionary:
	var out := base.duplicate()
	out["@hilt"] = hilt
	out["@blade"] = blade
	out.merge(more, true)
	return out


static func all() -> Dictionary:
	var p := {}
	var chest_hand := {"@lhand": Vector3(0.06, 1.22, 0.20), "@lpalm": Vector3(0, 0, -1), "@lfingers": Vector3(-1, 0.25, 0), "@lelbow": Vector3(0.8, -0.5, -0.2)}

	# --- ready
	p["guard"] = sword(body(Vector3(0, -0.10, 0.02), 18, 4, -8), Vector3(-0.03, 1.04, 0.36), Vector3(0.02, 0.40, 0.92))
	# The first moment of every cut: the same small sink and draw, whatever is coming.
	p["coil"] = sword(body(Vector3(0, -0.15, -0.01), 26, 6, -4), Vector3(-0.10, 1.07, 0.27), Vector3(0.0, 0.56, 0.83))
	p["block"] = sword(body(Vector3(0, -0.17, -0.03), 24, 6, -16, Vector3(-0.12, 0.10, 0.28), Vector3(0.17, 0.10, -0.26)),
		Vector3(0.06, 1.14, 0.36), Vector3(-0.62, 0.76, 0.16), {"@edge": Vector3(0, -0.2, 1)})
	p["block_hit"] = sword(body(Vector3(0, -0.21, -0.09), 28, 2, -18, Vector3(-0.12, 0.10, 0.26), Vector3(0.17, 0.10, -0.30)),
		Vector3(0.05, 1.12, 0.27), Vector3(-0.66, 0.72, 0.05), {"@edge": Vector3(0, -0.2, 1)})
	p["parry"] = sword(body(Vector3(0.02, -0.07, 0.06), 6, 0, 14, Vector3(-0.11, 0.10, 0.32)),
		Vector3(0.02, 1.22, 0.44), Vector3(0.58, 0.72, 0.38), {"@edge": Vector3(0.8, -0.5, 0.2)})
	p["parry_ready"] = sword(body(Vector3(0, -0.14, 0.0), 22, 6, -14), Vector3(-0.14, 1.10, 0.32), Vector3(-0.30, 0.62, 0.72))

	# --- thrust: draw to the ribs, then the whole body goes down the line of the blade
	p["thrust_load"] = sword(body(Vector3(0, -0.17, -0.07), 42, 6, 10, Vector3(-0.11, 0.10, 0.22)),
		Vector3(-0.21, 1.21, 0.10), Vector3(0.05, 0.02, 1.0), {"@relbow": Vector3(-0.7, -0.2, -0.7), "@lelbow": Vector3(0.5, -0.8, -0.3)})
	p["thrust_hit"] = sword(body(Vector3(0, -0.24, 0.26), 8, 16, -16, Vector3(-0.10, 0.10, 0.68), Vector3(0.16, 0.10, -0.20), RTOE, Vector3(0.75, 0, 0.66)),
		Vector3(-0.03, 1.19, 0.80), Vector3(0.0, 0.0, 1.0))
	p["thrust_follow"] = sword(body(Vector3(0, -0.27, 0.30), 4, 20, -18, Vector3(-0.10, 0.10, 0.70), Vector3(0.16, 0.10, -0.20), RTOE, Vector3(0.75, 0, 0.66)),
		Vector3(-0.03, 1.15, 0.84), Vector3(0.0, -0.03, 1.0))
	p["thrust_bounce"] = sword(body(Vector3(0, -0.16, 0.10), 16, 4, -6, Vector3(-0.10, 0.10, 0.50)),
		Vector3(-0.05, 1.20, 0.50), Vector3(0.35, 0.50, 0.80))

	# --- slash: wound to the right, cut flat across to the left
	p["slash_load"] = sword(body(Vector3(-0.02, -0.15, -0.03), -28, 4, -26, Vector3(-0.13, 0.10, 0.28), Vector3(0.16, 0.10, -0.22)),
		Vector3(-0.29, 1.29, 0.06), Vector3(-0.75, 0.22, -0.62), {"@edge": Vector3(-0.64, 0, 0.77), "@relbow": Vector3(-0.6, -0.3, -0.75)})
	p["slash_mid"] = sword(body(Vector3(0, -0.18, 0.10), 6, 8, 0, Vector3(-0.12, 0.10, 0.42), Vector3(0.16, 0.10, -0.24)),
		Vector3(-0.07, 1.25, 0.50), Vector3(-0.22, 0.02, 0.97), {"@edge": Vector3(1, 0, 0.22)})
	p["slash_hit"] = sword(body(Vector3(0.02, -0.20, 0.14), 34, 10, 20, Vector3(-0.12, 0.10, 0.46), Vector3(0.16, 0.10, -0.16)),
		Vector3(0.11, 1.22, 0.46), Vector3(0.72, -0.05, 0.69), {"@edge": Vector3(0.69, 0, -0.72)})
	p["slash_follow"] = sword(body(Vector3(0.03, -0.21, 0.14), 44, 10, 30, Vector3(-0.12, 0.10, 0.46), Vector3(0.16, 0.10, -0.16)),
		Vector3(0.25, 1.17, 0.28), Vector3(0.97, -0.14, 0.16), {"@edge": Vector3(0.16, 0, -0.97)})
	p["slash_bounce"] = sword(body(Vector3(0, -0.15, 0.06), 14, 4, -4, Vector3(-0.12, 0.10, 0.40)),
		Vector3(-0.02, 1.20, 0.42), Vector3(-0.30, 0.30, 0.90))

	# --- cleave: all the way up, then the whole weight comes down
	p["cleave_load"] = sword(body(Vector3(0, -0.05, -0.05), 12, -8, 0, Vector3(-0.11, 0.10, 0.24)),
		Vector3(-0.02, 1.80, 0.02), Vector3(0.0, 0.70, -0.71),
		{"@edge": Vector3(0, 0.71, 0.70), "@relbow": Vector3(-0.9, 0.15, 0.35), "@lelbow": Vector3(0.9, 0.15, 0.35)})
	p["cleave_mid"] = sword(body(Vector3(0, -0.10, 0.08), 8, 4, 0, Vector3(-0.11, 0.10, 0.40)),
		Vector3(-0.02, 1.62, 0.40), Vector3(0.0, 0.78, 0.62), {"@edge": Vector3(0, -0.62, 0.78), "@relbow": Vector3(-0.9, -0.2, 0.2), "@lelbow": Vector3(0.9, -0.2, 0.2)})
	p["cleave_hit"] = sword(body(Vector3(0, -0.32, 0.18), 6, 24, 0, Vector3(-0.11, 0.10, 0.54), Vector3(0.16, 0.10, -0.18)),
		Vector3(-0.02, 0.96, 0.56), Vector3(0.0, -0.30, 0.95), {"@edge": Vector3(0, -0.95, -0.30)})
	p["cleave_follow"] = sword(body(Vector3(0, -0.37, 0.20), 6, 30, 0, Vector3(-0.11, 0.10, 0.54), Vector3(0.16, 0.10, -0.18)),
		Vector3(-0.02, 0.80, 0.52), Vector3(0.04, -0.52, 0.85), {"@edge": Vector3(0, -0.85, -0.52)})
	p["cleave_bounce"] = sword(body(Vector3(0, -0.14, 0.06), 12, 0, 0, Vector3(-0.11, 0.10, 0.40)),
		Vector3(-0.02, 1.26, 0.42), Vector3(0.0, 0.66, 0.75))

	# --- being answered
	p["parried"] = sword(body(Vector3(0.02, -0.09, -0.12), -14, -12, -10, Vector3(-0.12, 0.10, 0.20), Vector3(0.18, 0.10, -0.34)),
		Vector3(-0.32, 1.44, 0.10), Vector3(-0.48, 0.82, 0.30), {"@lhand": Vector3(0.36, 1.12, 0.12), "@lpalm": Vector3(0, -0.3, 1), "@lfingers": Vector3(0.3, 0.9, 0)})
	p["stun_a"] = sword(body(Vector3(0.03, -0.13, -0.15), -20, -14, -8, Vector3(-0.12, 0.10, 0.06), Vector3(0.18, 0.10, -0.36)),
		Vector3(-0.38, 0.96, 0.10), Vector3(-0.30, -0.55, 0.78), chest_hand)
	p["stun_b"] = sword(body(Vector3(0.02, -0.26, -0.08), -8, 20, -4, Vector3(-0.12, 0.10, 0.20), Vector3(0.18, 0.10, -0.32)),
		Vector3(-0.32, 0.84, 0.22), Vector3(-0.12, -0.62, 0.78), chest_hand)
	p["broken"] = sword(body(Vector3(0.0, -0.12, -0.16), -6, -14, 0, Vector3(-0.14, 0.10, 0.14), Vector3(0.20, 0.10, -0.36)),
		Vector3(-0.42, 1.50, -0.02), Vector3(-0.55, 0.76, -0.35), {"@lhand": Vector3(0.46, 1.20, 0.04), "@lpalm": Vector3(0, -0.2, 1), "@lfingers": Vector3(0.5, 0.85, 0)})

	# --- getting out of the way (a low skimming hop; the feet do not touch)
	p["ev_left"] = sword(body(Vector3(0.05, -0.26, 0.0), 10, 8, -6, Vector3(-0.24, 0.17, 0.10), Vector3(0.34, 0.13, -0.06), RTOE, LTOE, -22),
		Vector3(-0.14, 0.98, 0.30), Vector3(-0.52, 0.30, 0.80))
	p["ev_right"] = sword(body(Vector3(-0.05, -0.26, 0.0), 26, 8, -6, Vector3(-0.34, 0.13, 0.06), Vector3(0.24, 0.17, -0.10), RTOE, LTOE, 22),
		Vector3(0.06, 0.98, 0.32), Vector3(0.52, 0.30, 0.80))
	p["ev_back"] = sword(body(Vector3(0, -0.20, -0.10), 18, -8, -6, Vector3(-0.11, 0.18, 0.36), Vector3(0.15, 0.14, -0.22)),
		Vector3(-0.03, 1.14, 0.40), Vector3(0.0, 0.62, 0.78))

	# --- the round is over
	p["kneel"] = sword(body(Vector3(0.0, -0.52, 0.0), 6, 26, 0, Vector3(-0.13, 0.10, 0.24), Vector3(0.15, 0.13, -0.40), RTOE, Vector3(0.1, -0.8, 0.6)),
		Vector3(-0.26, 0.93, 0.30), Vector3(0.04, -1.0, 0.10),
		{"@lknee": Vector3(0.15, -0.7, 0.7), "@lhand": Vector3(0.20, 0.62, 0.16), "@lpalm": Vector3(0, -1, 0), "@lfingers": Vector3(-0.3, 0, 1), "Head": Vector3(22, 0, 0)})
	p["win"] = sword(body(Vector3(0, -0.03, 0.0), 26, -2, -10, Vector3(-0.10, 0.10, 0.16), Vector3(0.15, 0.10, -0.16)),
		Vector3(-0.40, 0.95, 0.14), Vector3(-0.50, -0.62, 0.60), {"@lhand": Vector3(0.24, 1.00, 0.04), "@lpalm": Vector3(-1, 0, 0), "@lfingers": Vector3(0, -0.6, 0.8)})
	return p


## The pose names of each cut: [load, mid (or ""), hit, follow, bounce].
const CUTS := [
	["thrust_load", "", "thrust_hit", "thrust_follow", "thrust_bounce"],
	["slash_load", "slash_mid", "slash_hit", "slash_follow", "slash_bounce"],
	["cleave_load", "cleave_mid", "cleave_hit", "cleave_follow", "cleave_bounce"],
]
## How far in front of the fighter each cut's blade actually reaches (metres), for the lunge.
const VISUAL_REACH := [1.75, 1.40, 1.50]
