class_name CrowdBody
extends Resource
## One of the crowd's bodies as tools/bake_crowd.gd leaves it: its mesh, and every movement worked out for it
## (a texel for each row of each bone's matrix, a line of them for each thirtieth of a second).

@export var title := ""
@export var mesh: ArrayMesh
@export var poses: Image ## half floats, 3 x bones wide
@export var go := PackedFloat32Array() ## how far each frame has gone from its movement's first, metres
@export var rest := PackedVector3Array()
@export var cuts: Array = [] ## where a limb comes off: [middle, way out, the bone that stays, its number, the cut it hangs from]
@export var eyes := Vector3.ZERO
@export var leg := 0.9
@export var tall := 1.8
@export var clips := {} ## name: [first line, how many, does it go round, metres a round]
@export var hair := false
