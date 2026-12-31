class_name SysScreens
extends RefCounted
## Power and data behind every PanelScreen: dark without electricity, a real start-up when it returns, "no signal" while its computer is
## down. Only undoes what it did itself, so screens that somebody else switched off or crashed stay as they are.

const CALM_HZ := 12.0                    ## pictures a second of a starting screen nobody is using

var sys: TowerSystems
var _mine := {}                          ## panel id -> "dark" | "no_signal": what I did to it
var _boot := {}                          ## panel id -> s until it starts again
var _keep := {}                          ## panel id -> {feed, hz_max} before I touched it
var _noise := 0.0
var _noise_t := 0.0
var _noisy := false
var _specks := false
var _next := 0
var _due := 0

func _init(s: TowerSystems) -> void: sys = s

func panels() -> Dictionary: return Game.tower.panels if Game.tower != null else {}

func reset() -> void:
	for id in panels():
		var p: PanelScreen = panels()[id]
		if _mine.has(id) or _boot.has(id): p.machine.run()
		_restore(id, p); p.set_fault(0.0)
	_due = 0; _mine.clear(); _boot.clear(); _noise_t = 0.0; _noisy = false

## A cold start begins in the dark: no picture may flash up first.
func all_now() -> void: for id in panels(): _check(id)

## Something changed: look at every screen within the next eight pictures (never all in one, that would be felt).
func refresh() -> void: _due = panels().size()

func _check(id: String) -> void:
	var p: PanelScreen = panels()[id]; var m := p.machine; var s: Dictionary = sys.startup.screen(id, sys.b.screen(id))
	match s.state:
		"dark":
			_boot.erase(id)
			if not m.dark(): _hold(id, p); m.turn_off(); _mine[id] = "dark"
		"no_signal":
			if _mine.get(id, "") == "dark" and m.dark(): _start(id)
			elif m.state == Machine.S.RUN or (m.state == Machine.S.NO_SIGNAL and m.feed != s.feed): _hold(id, p); m.feed = s.feed; m.lose_signal(0.0); _mine[id] = "no_signal"
		_:
			if _mine.get(id, "") == "dark":
				if m.dark(): _start(id)
				elif m.state == Machine.S.RUN: _done(id, p)
			elif _mine.get(id, "") == "no_signal":
				if m.state == Machine.S.NO_SIGNAL: m.run()
				_done(id, p)

func _start(id: String) -> void:
	if not _boot.has(id): _boot[id] = 0.15 + fposmod(hash(id) * 0.013, 1.3)      # they never all come on in the same instant

func _hold(id: String, p: PanelScreen) -> void:
	if not _keep.has(id): _keep[id] = {"feed": p.machine.feed, "hz_max": p.hz_max}

func _restore(id: String, p: PanelScreen) -> void:
	if _keep.has(id): p.machine.feed = _keep[id].feed; p.hz_max = _keep[id].hz_max; _keep.erase(id)

func _done(id: String, p: PanelScreen) -> void: _mine.erase(id); _restore(id, p)

## A short disturbance of the picture on everything that is lit. k 0..1
func flicker(k: float, seconds: float) -> void:
	_noise = maxf(k, _noise if _noise_t > 0.0 else 0.0); _noise_t = maxf(_noise_t, seconds)

func tick(delta: float) -> void:
	var all := panels(); if all.is_empty(): return
	for id in _boot.keys():
		_boot[id] -= delta
		if _boot[id] <= 0.0: _boot.erase(id); all[id].machine.boot()
	for id in _keep: all[id].hz_max = _keep[id].hz_max if all[id].focused or all[id].hovered else CALM_HZ
	# one screen a frame looks after itself, in case nobody told us
	var ids := all.keys(); var share := ceili(ids.size() / 8.0)
	for i in clampi(_due, 1, share): _next = (_next + 1) % ids.size(); _check(ids[_next])
	_due = maxi(0, _due - share)
	if _noise_t > 0.0:
		_noise_t -= delta; _noisy = true
		for id in all: all[id].set_fault(_noise * randf_range(0.35, 1.0))
	elif _noisy:
		_noisy = false
		for id in all: all[id].set_fault(0.0)
	else: _radar_noise(all)

## A badly set radar receiver: specks on the scopes until somebody turns the gain (systems/startup)
func _radar_noise(all: Dictionary) -> void:
	var k: float = sys.startup.radar_noise()
	if k <= 0.0 and not _specks: return
	_specks = k > 0.0
	for id in all: if "radar" in Building.needs(id) or id == "work_app": all[id].set_fault(k * randf_range(0.7, 1.0))

## "ok" | "dark" | "starting" | "no_signal" | other machine states, as the player sees it
func shows(id: String) -> String:
	var m: Machine = panels()[id].machine
	return {Machine.S.RUN: "ok", Machine.S.OFF: "dark", Machine.S.BOOT: "starting", Machine.S.SIGN_ON: "starting", Machine.S.NO_SIGNAL: "no_signal"}.get(m.state, "busy")
