class_name CabLife
extends Node3D
## What moves by itself in the cab without anybody touching it: the hands of the two round clocks beside the name on the oak wall (local time and UTC).

const HANDS := [[0.0085, 0.066, 0.0014], [0.0060, 0.100, 0.0014], [0.0020, 0.112, 0.0008]]      ## width, length, thickness: hour, minute, second
var _clocks: Array = []              ## [spot, hours to add, [hands]]
var _last := -1

func setup(tower: Node3D) -> CabLife:
	for d: Array in [["cab_clock_local", 0], ["cab_clock_utc", AtisBuilder.UTC_OFFSET]]:
		if not TowerLayout.SPOTS.has(d[0]): continue
		var at: Transform3D = tower._spot(d[0]); var hands := []; var level: Vector3 = tower.light_at(at.origin + at.basis.z * 0.5)
		for k in 3:
			var h := MeshInstance3D.new(); var m := BoxMesh.new(); m.size = Vector3(HANDS[k][0], HANDS[k][1], HANDS[k][2]); h.mesh = m; h.material_override = tower.mats.get_mat("red" if k == 2 else "rubber", false)
			var pin := Node3D.new(); pin.transform = at; add_child(pin); h.position = Vector3(0, m.size.y * 0.40, 0.002 + 0.003 * k); h.layers = 2; h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.set_instance_shader_parameter("level", level); pin.add_child(h); hands.append(pin)
		_clocks.append([at, d[1], hands])
	return self

func _process(_delta: float) -> void:
	var s := int(Sim.hour * 3600.0)
	if s == _last: return
	_last = s
	for c: Array in _clocks:
		var h := fposmod(Sim.hour + float(c[1]), 24.0)
		for k in 3: (c[2][k] as Node3D).basis = (c[0] as Transform3D).basis * Basis(Vector3.BACK, -TAU * [fposmod(h, 12.0) / 12.0, fposmod(h, 1.0), float(s % 60) / 60.0][k])
