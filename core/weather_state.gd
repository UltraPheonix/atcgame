class_name WeatherState
extends RefCounted
## What the weather is doing right now. sim/weather.gd evolves it; world/, panels/ and radio/ read it.

var wind_dir := 270.0       ## degrees the wind blows FROM
var wind_kt := 8.0
var gust_kt := 0.0          ## 0 = no gusts
var vis_sm := 10.0          ## statute miles
var ceiling_ft := 12000.0   ## 99999 = none
var cover := 0.35           ## 0..1 cloud amount
var precip := "none"        ## none | rain | snow
var precip_rate := 0.0      ## 0..1
var thunder := false
var temp_c := 17.0
var dew_c := 9.0
var altimeter := 29.92
var rvr_ft := 6000.0        ## 6000 = more than 6000
var wetness := 0.0          ## 0..1 how wet the pavement is
var high := 0.0             ## 0..1 thin high cloud: a veil with a halo, the first sign of a warm front
var snow_mm := -1.0         ## snow lying on the grass, mm. -1 = nobody keeps account of it (ordinary shifts)
var preset := "fair"

const PRESETS := {
	"clear": {"wind_kt": 6.0, "vis_sm": 10.0, "ceiling_ft": 99999.0, "cover": 0.08, "temp_c": 21.0, "dew_c": 9.0, "altimeter": 30.08},
	"fair": {"wind_kt": 9.0, "vis_sm": 10.0, "ceiling_ft": 12000.0, "cover": 0.38, "temp_c": 18.0, "dew_c": 9.0, "altimeter": 30.01},
	"overcast": {"wind_kt": 11.0, "vis_sm": 7.0, "ceiling_ft": 3200.0, "cover": 0.92, "temp_c": 13.0, "dew_c": 9.0, "altimeter": 29.84},
	"rain": {"wind_kt": 14.0, "gust_kt": 21.0, "vis_sm": 3.0, "ceiling_ft": 1600.0, "cover": 1.0, "precip": "rain", "precip_rate": 0.55, "wetness": 1.0, "temp_c": 11.0, "dew_c": 10.0, "altimeter": 29.67},
	"fog": {"wind_kt": 3.0, "vis_sm": 0.5, "ceiling_ft": 200.0, "cover": 1.0, "wetness": 0.5, "rvr_ft": 2400.0, "temp_c": 8.0, "dew_c": 8.0, "altimeter": 30.11},
	"storm": {"wind_kt": 21.0, "gust_kt": 34.0, "vis_sm": 2.0, "ceiling_ft": 1200.0, "cover": 1.0, "precip": "rain", "precip_rate": 1.0, "wetness": 1.0, "thunder": true, "temp_c": 16.0, "dew_c": 15.0, "altimeter": 29.48},
}

static func from_preset(p: String) -> WeatherState:
	var w := WeatherState.new()
	w.preset = p
	for k in PRESETS.get(p, {}): w.set(k, PRESETS[p][k])
	return w

func is_vmc() -> bool:
	return vis_sm >= 3.0 and ceiling_ft >= 1000.0

## Vector the air moves TOWARDS, m/s, in world axes.
func wind_vec() -> Vector3:
	return Units.dir(wind_dir + 180.0) * wind_kt * Units.MS_PER_KT

## x = headwind (+) / tailwind (-), y = crosswind from the right (+), knots, for a runway heading.
func components(rwy_hdg: float) -> Vector2:
	var a := deg_to_rad(wind_dir - rwy_hdg)
	return Vector2(cos(a), sin(a)) * wind_kt

func wind_text() -> String:
	if wind_kt < 2.5: return "calm"
	return "%s at %d%s" % [Units.hdg3(snappedf(wind_dir, 10.0)), roundi(wind_kt), (" gusts %d" % roundi(gust_kt)) if gust_kt > wind_kt + 5.0 else ""]
