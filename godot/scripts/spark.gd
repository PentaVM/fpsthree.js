class_name Spark
extends Node3D
## What flares and goes: a shot, a blast. No lamp of the engine's: the materials sum it themselves
## (shaders/spark.gdshaderinc, told by lit.gd), with nothing drawn again for its shadow and no new
## program asked of the card at the first shot in each place.

var light_color := Color.WHITE
var light_energy := 0.0
var omni_range := 9.0
var omni_attenuation := 1.6 # (the materials know that one alone)
var held := 1.0 # how much of it what is before the eye's own nose gets

## What stands between it and the eye hides from the eye what it lights beyond: nothing past that wall is lit.
func walled() -> void:
	remove_meta("cut")
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	if c == null:
		return
	var a := global_position
	var way := c.global_position - a
	if way.length() < 1.0:
		return
	var hit := Phys.ray(self, a, a + way, Phys.WORLD)
	if hit.is_empty():
		return
	var n: Vector3 = (hit["normal"] as Vector3)
	if n.dot(way) > 0.0:
		n = -n
	set_meta("cut", Vector4(-n.x, -n.y, -n.z, (-n).dot(hit["position"]) + 0.05))
