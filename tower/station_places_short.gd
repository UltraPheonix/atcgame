extends RefCounted
## The desks that still have five separate screens (tools/make_station_desk.py before the two glasses); goes when the last of them has changed.
## The curved desks of the stations: where they stand, in the frame of the tower. A place is [origin, x, y, z axis] as 12 numbers.
const TOP := 0.7
const EYE := 1.46
const DESKS := {"GND": [-1.6, 50.0, -5.52, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0], "DEL": [-4.4689, 50.0, -3.3375, 0.7071, 0.0, -0.7071, 0.0, 1.0, 0.0, 0.7071, 0.0, 0.7071], "APP": [0.0, 45.5, -4.76, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]}
## which screen of the game stands where on the desk
const SCREENS := {"GND": {"voice": "voice_gnd", "planes": "strips_gnd", "large": "asde_gnd", "second": "gates_gnd", "talk": "command_gnd", "bar_l": "bar_gnd_l", "bar": "bar_gnd", "bar_r": "bar_gnd_r"}, "DEL": {"voice": "voice_del", "planes": "strips_del", "large": "delivery", "second": "departures_del", "talk": "command_del", "bar_l": "bar_del_l", "bar": "bar_del", "bar_r": "bar_del_r"}, "APP": {"voice": "voice_app", "planes": "strips_app", "large": "radar_app", "second": "order_app", "talk": "command_app", "bar_l": "bar_app_l", "bar": "bar_app", "bar_r": "bar_app_r"}}
## the bare metal under the voice panel, 0.36 x 0.10 m, in the frame of the desk; y runs up the slope, z comes out of the metal
const PLATE := [-0.6778, 0.75, -0.3, 0.7431, 0.0, -0.6691, -0.5547, 0.5592, -0.6161, 0.3742, 0.829, 0.4156]
## the middle of the slope between two faces, above the speakers: the clock and the lamps; z comes out of the metal
const CORNERS := {"L": [-0.4082, 1.0524, -0.9076, 0.9336, 0.0, -0.3584, -0.2258, 0.7765, -0.5883, 0.2783, 0.6301, 0.7249], "R": [0.4082, 1.0524, -0.9076, 0.9336, 0.0, 0.3584, 0.2258, 0.7765, -0.5883, -0.2783, 0.6301, 0.7249]}
## solid parts: size, place
const BOXES := [[[0.740, 0.640, 0.030], [-0.7139, 0.9295, -0.5567, 0.7431, 0.0, -0.6691, -0.4477, 0.7431, -0.4973, 0.4973, 0.6691, 0.5523]], [[0.740, 0.660, 0.260], [-0.6795, 0.33, -0.5185, 0.7431, 0.0, -0.6691, 0.0, 1.0, 0.0, 0.6691, 0.0, 0.7431]], [[0.640, 0.640, 0.030], [0.0, 0.9295, -0.8514, 1.0, 0.0, 0.0, 0.0, 0.7431, -0.6691, 0.0, 0.6691, 0.7431]], [[0.640, 0.660, 0.260], [0.0, 0.33, -0.8, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]], [[0.740, 0.640, 0.030], [0.7139, 0.9295, -0.5567, 0.7431, 0.0, 0.6691, 0.4477, 0.7431, -0.4973, -0.4973, 0.6691, 0.5523]], [[0.740, 0.660, 0.260], [0.6795, 0.33, -0.5185, 0.7431, 0.0, 0.6691, 0.0, 1.0, 0.0, -0.6691, 0.0, 0.7431]]]

static func at(a: Array) -> Transform3D: return Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))
