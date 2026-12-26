class_name Aircraft
extends RefCounted
## One flight. Pure data + small helpers; sim/ mutates it, everything else only reads it.

enum Phase { PARKED, PUSHBACK, TAXI_OUT, HOLD_SHORT, LINED_UP, TAKEOFF_ROLL, CLIMB, ARRIVAL, FINAL, LANDING_ROLL, VACATING, TAXI_IN, GO_AROUND, ARRIVED, CRASHED }

# --- identity / flight plan
var id := 0
var callsign := ""            ## "MBA214" as shown on radar and strips
var spoken_callsign := ""     ## "Meridian two fourteen"
var airline := ""             ## 3-letter code, "" for GA
var flight_no := ""
var type := "A320"            ## key into AircraftTypes.T
var reg := ""
var is_arrival := false
var vfr := false
var origin := ""
var destination := ""
var dest_name := ""
var origin_name := ""
var route := ""               ## filed route text
var sid := ""                 ## departure procedure name
var star := ""                ## arrival procedure name
var fix := ""                 ## entry fix (arrival) / exit fix (departure)
var cruise_fl := 350
var sched_time := 0.0         ## sim seconds of scheduled push / landing
var stand := ""               ## stand id
var pax := 0
var voice := 0                ## stable voice index for the pilot
var plan_errors: Array = []   ## keys of strip data that Delivery has to fix

# --- state
var phase: Phase = Phase.PARKED
var pos := Vector3.ZERO       ## metres; y = height of the wheels above the airport surface
var heading := 0.0            ## degrees, nose direction
var track := 0.0              ## degrees, direction of travel
var ias := 0.0                ## knots
var gs := 0.0                 ## knots over the ground
var vs := 0.0                 ## ft/min
var pitch := 0.0              ## degrees nose up
var bank := 0.0               ## degrees, positive = right wing down
var on_ground := true
var steer := 0.0              ## nosewheel angle, degrees
var thrust := 0.0             ## 0..1 engine power (visual + sound)
var reverse := 0.0            ## 0..1 reverser deployment
var gear := 1.0               ## 1 = down
var flaps := 0.0              ## 0..1
var spoilers := 0.0           ## 0..1
var engines_on := false
var lights := {"nav": false, "beacon": false, "strobe": false, "landing": false, "taxi": false}
var fuel_min := 60.0          ## minutes of fuel remaining
var emergency := ""           ## "" | engine | medical | fuel | radio | gear | bird | hydraulic
var on_fire := false

# --- who is talking to it, and what has been cleared
var controller: StringName = &"DEL"   ## DEL GND TWR APP CTR (or "" before first contact)
var checked_in := false       ## has called on the current frequency
var request: StringName = &"" ## CLEARANCE PUSH TAXI TAKEOFF CROSS LANDING TAXI_IN CHECKIN HANDOFF or ""
var request_time := 0.0
var has_clearance := false    ## IFR clearance delivered and read back
var squawk := ""
var assigned_runway := ""     ## "27L"
var initial_alt := 5000
var asg_heading := -1.0       ## -1 = own navigation
var asg_turn := ""            ## "L" "R" ""
var asg_alt := -1.0           ## ft
var asg_speed := -1.0         ## kt, -1 = pilot's discretion
var direct_fix := ""
var approach_runway := ""     ## cleared for approach to this runway
var approach_kind := ""       ## "ILS" | "VIS"
var established := false
var cleared_land := false
var cleared_takeoff := false
var luaw := false
var taxi_nodes: Array = []    ## remaining Airport node ids
var taxi_path := PackedVector3Array() ## smoothed centreline actually followed
var hold_short: Array = []    ## runway pair ids / node ids it must hold short of
var holding := false          ## stopped, waiting for an instruction
var give_way_to := ""
var push_face := ""           ## "E" / "W"
var tags := {}                ## free-form scratch for sim modules

func perf() -> Dictionary:
	return AircraftTypes.get_type(type)

func alt() -> float:
	return Units.alt_ft(pos.y)

func wake() -> String:
	return perf().wake

func is_airborne() -> bool:
	return not on_ground

func transform() -> Transform3D:
	var b := Basis(Vector3.UP, Units.yaw(heading))
	b = b * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, -deg_to_rad(bank))
	return Transform3D(b, pos)

func phase_name() -> String:
	return ["Parked", "Pushback", "Taxi out", "Holding short", "Lined up", "Takeoff", "Climbing", "Inbound", "Final", "Landing roll", "Vacating", "Taxi in", "Go-around", "Arrived", "Crashed"][phase]
