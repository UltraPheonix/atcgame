class_name WorldTone
extends RefCounted
## The tone curve of the whole picture (AgX, set up in world/world.gd) and its way back, on the CPU for tests and calculations.
## core/tone.gdshaderinc holds the same numbers for the screens: change both together (tests/light_test.gd compares them).

const EXPOSURE := 1.12
const CONTRAST := 1.25                    ## 1.5 crushed everything dark: 16,18,20 arrived as 1,3,5
const WHITE := 12.0
const SATURATION := 1.05
const MID := 0.18                         ## the engine's curve turns from toe to shoulder here
const PAPER := 0.74                       ## linear brightness of white on a monitor: 223 of 255, below what glows

const IN := [Vector3(0.544814746488245, 0.140416948464053, 0.0888104196149096), Vector3(0.373787398372697, 0.754137554567394, 0.178871756420858), Vector3(0.0813978551390581, 0.105445496968552, 0.732317823964232)]
const OUT := [Vector3(1.96488741169489, -0.299313364904742, -0.164352742528393), Vector3(-0.855988495690215, 1.32639796461980, -0.238183969428088), Vector3(-0.108898916004672, -0.0270845997150571, 1.40253671195648)]

static func _toe() -> float: return (1.0 / MID - 1.0) * pow(MID, CONTRAST)
static func _curve(x: float) -> float:
	if x < MID: var t := pow(maxf(x, 0.0), CONTRAST); return t / (t + _toe())
	var k := CONTRAST * (1.0 - MID); var s := k * (x - MID); var w := (WHITE - MID) * (WHITE - MID) / (1.0 - MID) * k
	return minf(1.0, MID + s * (1.0 + (x - MID) / w) / (1.0 + s / (1.0 - MID)))

## Light in the scene (linear) to the colour on the player's monitor, as the engine draws it.
static func shown(light: Color) -> Color:
	var v := Basis(IN[0], IN[1], IN[2]) * (Vector3(light.r, light.g, light.b).max(Vector3.ZERO) * EXPOSURE)
	v = (Basis(OUT[0], OUT[1], OUT[2]) * Vector3(_curve(v.x), _curve(v.y), _curve(v.z))).max(Vector3.ZERO)
	var c := Color(v.x, v.y, v.z).linear_to_srgb(); var m := (c.r + c.g + c.b) / 3.0
	return Color(clampf(m + (c.r - m) * SATURATION, 0, 1), clampf(m + (c.g - m) * SATURATION, 0, 1), clampf(m + (c.b - m) * SATURATION, 0, 1))

## The way back: the light a screen has to give off so that `c` (sRGB, as drawn) arrives on the player's monitor. Twin of untone() in core/tone.gdshaderinc.
static func light_for(c: Color) -> Color:
	var l := c.srgb_to_linear(); var top := minf(maxf(l.r, maxf(l.g, l.b)), 1.0); var p := 1.0 - (1.0 - PAPER) * top * top
	var s := Color(l.r * p, l.g * p, l.b * p).linear_to_srgb(); var m := (s.r + s.g + s.b) / 3.0
	s = Color(maxf(m + (s.r - m) / SATURATION, 0.0), maxf(m + (s.g - m) / SATURATION, 0.0), maxf(m + (s.b - m) / SATURATION, 0.0)).srgb_to_linear()
	var v := Basis(OUT[0], OUT[1], OUT[2]).inverse() * Vector3(s.r, s.g, s.b)
	v = Basis(IN[0], IN[1], IN[2]).inverse() * Vector3(_curve_back(v.x), _curve_back(v.y), _curve_back(v.z)); return Color(maxf(v.x, 0.0) / EXPOSURE, maxf(v.y, 0.0) / EXPOSURE, maxf(v.z, 0.0) / EXPOSURE)

static func _curve_back(y: float) -> float:          # the shoulder without its white point: less than one step of 255 in what screens use
	y = clampf(y, 0.0, 0.99)
	if y < MID: return pow(_toe() * y / (1.0 - y), 1.0 / CONTRAST)
	return MID + (y - MID) / (CONTRAST * (1.0 - MID) * (1.0 - (y - MID) / (1.0 - MID)))
