class_name BossVans
extends Node3D
## Outside the window: a technician or the electrician whom the brain has sent somewhere on the airport drives there in a van, stands beside it while he works, and drives home.
## Work on runways, lights and landing aids is shown by field/world already, the guard, the ramp and the fire crew by sim/vehicles; this is for everything else (fuel farm, terminal, bags, a stand).
## Only a picture: the van is where the brain has the person, no aircraft ever waits for it.

const ROLES := ["technician", "electrician"]
const FOOT := Vector3(22.0, 0, 60.0)     ## where the van of the tower stands, beside the service road
const EVERY := 0.25

var b: BossBrain
var vans := {}                           ## id -> {v, way, key, s, man, back}
var _t := 0.0

func _init(brain: BossBrain) -> void: b = brain; name = "Vans"
func _ready() -> void: top_level = true
func release() -> void: b = null; set_process(false)

static func home(id: String) -> Vector3: return FieldCrews.bay_pos(true, 5) if id == "electric" else FOOT + Vector3(5.5 * float(["bea", "olav", "extra_technician", "extra_electrician"].find(id)), 0, 0)
## Where the van stops for a place of the brain, INF = this one is not shown here
func stop_at(place: String, id: String) -> Vector3:
	if BossWorld.level(place) != 99 or place == "station": return home(id)
	if place.begins_with("runway") or place.begins_with("taxi") or place in ["field", "out"]: return Vector3.INF
	if place == "substation": return FieldCrews.target_place("feed")
	var p := BossWorld.pos(place); return Vector3(p.x + 7.0, 0, minf(p.z + 9.0, GroundVehicles.ROAD_Z + 4.0))

func _way(from: Vector3, to: Vector3) -> FieldKit.Way:
	var r := GroundVehicles.ROAD_Z; var way := signf(to.x - from.x); var pts: Array = [from, Vector3(from.x + (14.0 * way if absf(from.z - r) < 6.0 else 0.0), 0, r)]
	if absf(from.x - to.x) > 40.0: pts.append(Vector3(to.x - (16.0 * way if absf(to.z - r) < 6.0 else 0.0), 0, r))
	pts.append(to); return FieldKit.Way.new(Airport.smooth_path(pts, 9.0))

func _process(d: float) -> void:
	if b == null or Game.state != Game.State.SHIFT: return
	_t -= d; if _t <= 0.0: _t = EVERY; _look()
	for id: String in vans: _move(id, vans[id], d)

## Who is out, or on the way out or home
func _look() -> void:
	for id: String in b.staff.p:
		var x: Dictionary = b.staff.p[id]; if not x.role in ROLES or x.state in ["away", "aside"]: continue
		var to := stop_at(x.place, id); var from := stop_at(x.from, id); var key := "%s>%s" % [x.from, x.place]
		if x.state == "way" and x.way_s > 0.0 and to != Vector3.INF and from != Vector3.INF and from.distance_to(to) > 20.0 and int(x.task.get("job", 0)) == 0:
			var q := _van(id); if q.key != key: q.key = key; q.way = _way(from, to); q.s = -1.0
		elif x.state != "way" and to != Vector3.INF and to.distance_to(home(id)) > 1.0 and int(x.task.get("job", 0)) == 0:
			var q := _van(id); if q.way == null or q.way.p[-1].distance_to(to) > 1.0: q.key = key; q.way = _way(home(id), to); q.s = q.way.len          # loaded, or the evening began like this
		elif vans.has(id) and x.state != "way" and vans[id].way != null and vans[id].way.p[-1].distance_to(home(id)) > 1.0: vans[id].way = null; vans[id].v.visible = false; vans[id].man.visible = false

func _van(id: String) -> Dictionary:
	if vans.has(id): return vans[id]
	var v := FieldVehicle.new().setup("van"); add_child(v); var m := FieldVehicle.new().setup("kneeler"); add_child(m); m.visible = false; vans[id] = {"v": v, "man": m, "way": null, "key": "", "s": -1.0}
	return vans[id]

func _move(id: String, q: Dictionary, d: float) -> void:
	if q.way == null: return
	var x: Dictionary = b.staff.p[id]; var v: FieldVehicle = q.v; var way: FieldKit.Way = q.way; var goal := way.len
	if x.state == "way" and x.way_s > 0.0:                                  # the brain knows when he arrives; the walk to the van and the lift are part of it
		var speed := maxf(BossWorld.ROAD_KT, way.len / maxf(x.way_s - 6.0, 4.0)); goal = clampf((x.way_s - x.left_s) * speed if BossWorld.level(x.place) != 99 else way.len - x.left_s * speed, 0.0, way.len)
	q.s = goal if q.s < 0.0 or absf(goal - q.s) > 90.0 else lerpf(q.s, goal, 1.0 - exp(-d * 1.4)); v.place(way.pos(q.s), way.hdg(clampf(q.s, 1.0, way.len - 1.0)), d)
	var in_garage: bool = id == "electric" and v.pos.distance_to(home(id)) < 3.0; var works: bool = x.state == "work" and way.len - q.s < 1.0; var cam := get_viewport().get_camera_3d()
	v.px = FieldKit.pixels(cam, v.pos, 5.6); v.visible = not in_garage and v.px > 1.2; v.detail(v.px > 80.0); q.man.visible = works and v.px > 4.0
	if q.man.visible: var o := v.pos + Units.dir(v.heading) * 6.6; q.man.place(Vector3(o.x, -0.05, o.z), v.heading, 0.0)
	var on := 1.0 if works or absf(goal - q.s) > 0.5 else 0.0
	if v.visible: v.lamps(on * 0.8, on * 0.4, on * float(fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.2), on * 0.2)
