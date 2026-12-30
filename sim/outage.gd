class_name Outage
extends RefCounted
## What a dead machine in the tower does to the aircraft. The computers and cables belong to systems/building.gd; the traffic asks here, in words it understands:
##   no approach radar   Center sends half as many, the rest come 4 miles further apart
##   no flight data      clearances are written by hand, one in two and a half minutes
##   no ground radar     and nobody can see the taxiways: one aircraft moves at a time, and Center sends half as many
##   runway lights off   at night nobody lands; at full brightness on a clear night crews ask to turn them down
## A fault that is over within seconds (the second computer takes over) changes nothing.

const P := Aircraft.Phase
const SEEN := 10.0                       ## s it has to last before anybody changes plans
const BACK := 20.0                       ## s it has to work again before they believe it
const FURTHER := 4.0                     ## nm more between two landings without radar
const BY_HAND := 150.0                   ## s for one clearance without flight data
const WORDS := {
	"radar": ["The approach radar is out. Center sends half as many planes, and they come 8 miles apart.", "The approach radar works again. Center sends the planes as usual."],
	"flight": ["The flight data is gone. Delivery writes every clearance by hand, and that takes much longer.", "The flight data is back. Clearances go out as usual."],
	"surface": ["The ground radar is out, and the taxiways are in the fog. One plane moves at a time, and Center sends half as many.", "The ground radar is back. Planes may taxi as usual."]}

static var it: Outage = null

var sim
var out := {}                            ## job -> simulated time since when the traffic lives without it
var extra := 0.0                         ## nm, comes and goes slowly so that nobody has to turn away
var times := {}                          ## job -> s lost in this shift, for the report
var _for := {"radar": 0.0, "surface": 0.0, "flight": 0.0}       ## s it has been different from what `out` says
var _t := 0.0
var _bright := -1e9

func setup(s) -> void: sim = s; it = self; out.clear(); extra = 0.0; times.clear()

# ------------------------------------------------------------------ what the traffic asks
static func lost(job: String) -> bool: return it != null and it.sim != null and it.sim.modules.get("outage") == it and it.out.has(job)
static func spacing() -> float: return it.extra if it != null and it.sim != null and it.sim.modules.get("outage") == it else 0.0
static func by_hand() -> float: return BY_HAND if lost("flight") else 0.0
static func one_at_a_time() -> bool: return lost("surface")
static func half() -> bool: return lost("radar") or lost("surface")      ## Center sends half as many

# ------------------------------------------------------------------ running
## Does this job reach the people who need it?
func works(job: String) -> bool:
	var b: Building = Game.building
	if b == null: return true
	if b.server_for(job) == "": return job == "surface" and sim.wx.vis_sm >= 1.0      # on a clear day a look out of the window is enough
	if job == "radar": return b.links.radar and (Startup.it == null or Startup.it.b != b or Startup.it.radar_ok())
	return true

func step(dt: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = 1.0
	var tr: Variant = sim.modules.get("traffic")
	if tr is TrafficManager and tr.paused: return            # the tower is not open yet
	for job in _for:
		var ok := works(job)
		if not ok: times[job] = float(times.get(job, 0.0)) + 1.0
		if ok != out.has(job): _for[job] = 0.0; continue
		_for[job] += 1.0
		if _for[job] < (BACK if ok else SEEN): continue
		_for[job] = 0.0
		if ok: out.erase(job); sim.clear_alert("outage_" + job)
		else: out[job] = sim.time; sim.raise_alert("caution", "outage", WORDS[job][0], [], "outage_" + job)
		_tell(WORDS[job][int(ok)], "good" if ok else "warn")
	extra = move_toward(extra, FURTHER if out.has("radar") else 0.0, FURTHER / 120.0)
	_lights()

func _tell(text: String, kind: String) -> void:
	if BossMode.brain != null: return                         # there it is an incident with people who report it
	var tr: Variant = sim.modules.get("traffic")
	if tr is TrafficManager and tr.life != null: tr.life.note(text); tr.life.tell(text, kind)
	else: Bus.toast.emit(text, kind)

## The runway lights as somebody has set them by hand. No electricity is another matter (systems/systems.gd).
func _lights() -> void:
	if Game.lighting.is_empty() or Game.lighting.get("auto", true) or PanelCommon.night() < 0.5: return
	for ac: Aircraft in sim.aircraft:
		if ac.tags.has("dark_runway") and ac.phase != P.FINAL and ac.alt() > 1500.0: ac.tags.erase("dark_runway"); ac.tags.erase("event_go_around")
		if ac.phase != P.FINAL or not Airport.RWY.has(ac.approach_runway) or ac.emergency != "": continue
		var pair: String = Airport.RWY[ac.approach_runway].pair; var lv := int(Game.lighting.rwy.get(pair, 3)); var d: float = -Airport.rwy_local(ac.approach_runway, ac.pos).x / Units.M_PER_NM
		if lv == 0 and ac.pos.y < 110.0 and ac.pos.y > 12.0:
			ac.tags.dark_runway = true
			if AirportSystems.it != null and AirportSystems.it.f != null: AirportSystems.it.aids.around(ac, "the runway lights are off")
			elif sim.state_of(ac) != null: ac.tags.event_go_around = true; sim.flight.go_around(ac, sim.state_of(ac), "the runway lights are off")
		elif lv == 5 and sim.wx.vis_sm >= 5.0 and d > 1.5 and d < 4.0 and sim.time - _bright > 420.0:
			_bright = sim.time; Radio.pilot_call(ac, &"NO_BEAM", {"text": "the runway lights are very bright, could you turn them down, please"})

func report() -> Dictionary:
	var r := {}
	for job in times: if times[job] >= 60.0: r["without_" + job] = times[job]
	return r
