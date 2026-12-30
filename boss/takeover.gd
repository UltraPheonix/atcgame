class_name BossTakeover
extends RefCounted
## One key at the desk puts the boss into the chair of another station, and brings him back to where he was. The person of that station stands beside him meanwhile and
## takes the chair again afterwards. The brain keeps the book (BossBrain.take / give_back), this moves the player.
##   press(station)          there, or back when he has it already        hold(station)   takes it and stays: he speaks to those planes from the desk of the boss
##   who_has(person) -> id   the station of this person, "" = none

const OF_ROLE := {"technician": "TECH", "airfield": "FIELD", "electrician": "TECH", "snow": "FIELD", "ramp": "GATES"}
## screens at which one works there, the first that hangs in this tower counts
const WORK_AT := {"TECH": ["sys_power", "mon_power", "console"], "FIELD": ["airport", "mon_airport", "lighting"], "GATES": ["gates_gnd", "ramp_map"]}

static var place := {}                   ## {station, yaw, pitch, incident, question, person, focus}: where he was at the desk; {} = he is there
static var stay := {}                    ## stations he holds without leaving the desk
static var _t := 0.0

static func b() -> BossBrain: return BossMode.brain
static func who_has(id: String) -> String:
	if b() == null or not b().staff.p.has(id): return ""
	var x: Dictionary = b().staff.p[id]; if x.desk != "": return x.desk
	if str(x.place).begins_with("beside:") and str(x.place).trim_prefix("beside:") in b().holding: return str(x.place).trim_prefix("beside:")
	return OF_ROLE.get(x.role, "")
static func name_of(s: String) -> String: return BossBrain.STATIONS[s][0] if BossBrain.STATIONS.has(s) else s
static func _player() -> Node: return Game.player if is_instance_valid(Game.player) else null
static func _hand() -> BossHand: return BossDeskTop.it.hand if is_instance_valid(BossDeskTop.it) else null

static func press(s: String) -> Dictionary:
	if b() == null: return {"ok": false, "text": BossHand.NOBODY}
	if s == "": return b().no("There is no chair to take there.")
	if s in b().holding: return back(s)
	var r := b().take(s); if r.ok: _leave_for(s)
	return r
static func hold(s: String) -> Dictionary:
	if b() == null or s == "": return press(s)
	if s in b().holding: return back(s)
	var r := b().take(s); if r.ok: stay[s] = true
	return r
static func back(s := "") -> Dictionary:
	if b() == null: return {"ok": false, "text": BossHand.NOBODY}
	var r := b().give_back(s); for k in stay.keys(): if s == "" or k == s: stay.erase(k)
	if not place.is_empty() and (s == "" or place.station == s): _return()
	return r

static func _leave_for(s: String) -> void:
	var h := _hand(); var p := _player(); place = {"station": s, "yaw": 0.0, "pitch": 0.0, "incident": h.incident_id if h != null else 0, "question": h.question_id if h != null else 0, "person": h.person if h != null else "", "age": 0.0, "sat": false, "focus": ""}
	if p == null or not is_instance_valid(Game.tower): return
	place.yaw = p.yaw; place.pitch = p.pitch
	if WORK_AT.has(s):
		if s == "TECH" and h != null and not h.incident().is_empty(): b().mend(h.incident().id)
		for id: String in WORK_AT[s]: if Game.tower.panels.has(id): place.focus = id; p.focus_panel(id); return
		place = {}; stay[s] = true; return                             # no such desk in this tower: he works it from here
	p.go_to_position(StringName(s)); var c: Node = Game.tower.chairs.get(StringName(s)); if c != null: _sit_soon(p, c)
static func _sit_soon(p: Node, c: Node) -> void:
	for k in 40:
		await p.get_tree().process_frame
		if not is_instance_valid(p) or not is_instance_valid(c) or place.is_empty(): return
		if not p._gliding: break
	if p.seated == null: p.sit(c)
	if not place.is_empty(): place.sat = true
static func _return() -> void:
	var at := place; place = {}; var p := _player(); var h := _hand()
	if h != null:
		if at.person != "": h.take("person", at.person)
		if at.incident != 0 and b() != null and b().incidents.get_one(at.incident).get("state", "closed") != "closed": h.take("incident", at.incident)
		elif at.question != 0: h.take("question", at.question)
	if p == null or not is_instance_valid(Game.tower) or not Game.tower.chairs.has(&"BOSS"): return
	p.unfocus(); p.go_to_position(&"BOSS"); await p.get_tree().process_frame
	for k in 60:
		if not is_instance_valid(p) or not p._gliding: break
		await p.get_tree().process_frame
	if is_instance_valid(p) and p.seated == null: p.sit(Game.tower.chairs[&"BOSS"])
	for k in 60:
		if not is_instance_valid(p) or not p._gliding: break
		await p.get_tree().process_frame
	if is_instance_valid(p) and p.seated != null: p.yaw = at.yaw; p.pitch = at.pitch

## What happens to the chairs without this desk: he got up at the other station, or he sat down there by himself, or its person took it back
static func tick(dt: float) -> void:
	_t -= dt; if _t > 0.0 or b() == null: return
	_t = 0.25; var p := _player()
	for d: String in ["DEL", "GND", "TWR", "APP"]:
		var mine := Game.is_player(StringName(d))
		if mine and not d in b().holding: b().take(d)
		elif not mine and d in b().holding: b().give_back(d); stay.erase(d); if place.get("station", "") == d: _return()
	if not place.is_empty(): place.age += 0.25
	if place.is_empty() or p == null or float(place.age) < 2.5: return
	var gone: bool = p.focused_panel_id == "" if place.focus != "" else place.sat and p.seated == null
	if gone: back(place.station)
static func reset() -> void: place = {}; stay = {}
