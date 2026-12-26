class_name WorldData
extends Resource
## Baked land around the airport: meshes and instance buffers. Written by world/bake_world.gd, read by world/scenery.gd.
@export var meshes := {}      ## name -> ArrayMesh
@export var buffers := {}     ## name -> PackedFloat32Array (MultiMesh layout)
@export var info := {}        ## name -> {n, stride, chunks}, plus "lighthouse", "turbines", "paths"
