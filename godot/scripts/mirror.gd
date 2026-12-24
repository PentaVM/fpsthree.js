extends SubViewport
## The wet ground's mirror: the yard drawn from under the ground by a camera
## at the main camera's reflection in the ground plane. The ground shader
## projects each point through this camera to find what it reflects, then
## smears it into the long vertical streaks wet tarmac makes of lights.
## All it shows is seen through that: a tenth of the picture's height and more, stirred by the rain.
## So it is drawn at half the width and height, its far things in few triangles, and the yard in a
## form of its own that has no more to it than comes through (tools/bake_mirror.gd).

var cam: Camera3D
var ground: ShaderMaterial
var scale_k := 1.0

func setup(world: Node3D, k: float, e: Environment) -> void:
	ground = world.ground_mat
	scale_k = k
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_DISABLED
	mesh_lod_threshold = 3.0
	use_taa = false
	use_hdr_2d = true # what it shows is light, not a picture
	positional_shadow_atlas_size = 0
	cam = Camera3D.new()
	# the ground and the sea (layer 2) stay out; the player's body, which his own eyes do not see (layer 11), is in
	cam.cull_mask = 1 | (1 << 10) | Floods.PROXY | Floods.PLAIN | Floods.MIRRORED
	cam.environment = e
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	# the yard's still pieces, as it needs them (tools/bake_mirror.gd)
	var yard: Node3D = preload("res://world/mirror.scn").instantiate()
	add_child(yard)
	var letters: Texture2D = null # (the lines' names on the containers' sides)
	for g in world.get_children():
		if g is MultiMeshInstance3D and g.material_override is ShaderMaterial and g.material_override.get_shader_parameter("atlas"):
			letters = g.material_override.get_shader_parameter("atlas")
			break
	for g: GeometryInstance3D in yard.get_children():
		if not g.material_override.has_meta("fed"):
			g.material_override.set_meta("fed", true)
			g.material_override.set_shader_parameter("atlas", letters)
			Lit.feed(g.material_override)
	ground.set_shader_parameter("mirror_tex", get_texture())

## Off: a dry yard gives nothing back, and nothing is drawn for it.
func on(yes: bool) -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if yes else SubViewport.UPDATE_DISABLED
	ground.set_shader_parameter("mirror_on", float(yes))
	set_process(yes)

func _process(_dt: float) -> void:
	var main := get_parent().get_viewport().get_camera_3d()
	if main == null or ground == null:
		return
	var vs := Vector2((Eye.I.size if Eye.I else get_window().size).min(get_window().size))
	var want := Vector2i(maxi(64, int(vs.x * scale_k)), maxi(36, int(vs.y * scale_k)))
	if size != want:
		size = want
	var t := main.global_transform
	var p := t.origin
	var f := -t.basis.z
	var rp := Vector3(p.x, -p.y, p.z)
	var rf := Vector3(f.x, -f.y, f.z)
	# a little wider than the main view: the ripples push the lookups past its edge
	cam.fov = minf(main.fov * 1.15, 150.0)
	cam.near = 0.1
	cam.far = main.far
	if absf(rf.normalized().y) > 0.98:
		rf += Vector3(0.0, 0.0, 0.05)
	cam.look_at_from_position(rp, rp + rf, Vector3.UP)
	var vp := cam.get_camera_projection() * Projection(cam.global_transform.affine_inverse())
	ground.set_shader_parameter("mirror_vp", vp)
