extends SceneTree
## Pre-bakes circuit GLBs with static trimesh colliders & guardrail walls into binary .scn files
## so WebGL2/WASM never stalls building ConcavePolygonShape3D BVHs at runtime.

const TRACK_SPECS := [
	{
		"src": "res://assets/models/sunset_circuit.glb",
		"dst": "res://scenes/tracks/sunset_circuit_baked.scn",
	},
	{
		"src": "res://assets/models/neon_harbor_circuit.glb",
		"dst": "res://scenes/tracks/neon_harbor_circuit_baked.scn",
	},
]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/tracks"))
	for spec in TRACK_SPECS:
		var t0 := Time.get_ticks_msec()
		var src_scene := load(spec["src"]) as PackedScene
		if not src_scene:
			push_error("Failed to load " + spec["src"])
			quit(1)
			return
		var root := src_scene.instantiate() as Node3D
		# Unlink sub-scene ownership so every child & baked collider packs cleanly into one .scn
		_clear_scene_file_paths(root)
		_bake_node(root)
		root.set_meta("baked_colliders", true)
		_assign_owner(root, root)

		var packed := PackedScene.new()
		var err := packed.pack(root)
		if err != OK:
			push_error("Pack failed for %s: %d" % [spec["dst"], err])
			quit(1)
			return
		err = ResourceSaver.save(packed, spec["dst"])
		if err != OK:
			push_error("Save failed for %s: %d" % [spec["dst"], err])
			quit(1)
			return
		root.free()
		print("BAKED_OK ", spec["dst"], " in ", Time.get_ticks_msec() - t0, " ms")
	quit(0)


func _clear_scene_file_paths(node: Node) -> void:
	for child in node.get_children():
		child.scene_file_path = ""
		_clear_scene_file_paths(child)


func _assign_owner(node: Node, root_owner: Node) -> void:
	for child in node.get_children():
		child.owner = root_owner
		_assign_owner(child, root_owner)


func _bake_node(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var n: String = child.name
			if not n.begins_with("Track_Gantry") and not n.begins_with("Track_Rock_Tunnel"):
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var surf_tag: String = ""
			if n.begins_with("Track_Asphalt"):
				surf_tag = "ASPHALT"
			elif n.begins_with("Track_Gravel"):
				surf_tag = "GRAVEL"
			elif n.begins_with("Terrain_Dirt"):
				surf_tag = "DIRT"
			elif (
				n.begins_with("Track_Guardrails")
				or n.begins_with("Track_Rock_Tunnel")
				or n.begins_with("Track_Gantry")
				or n.begins_with("Roadside_Boulders")
			):
				surf_tag = "WALL"

			if surf_tag != "":
				var before_count: int = child.get_child_count()
				if n.begins_with("Track_Guardrails") and child.mesh:
					var raw_faces: PackedVector3Array = child.mesh.get_faces()
					var tall_faces := PackedVector3Array()
					tall_faces.resize(raw_faces.size() * 2)
					var raw_sz: int = raw_faces.size()
					for f_i in range(raw_sz):
						var v: Vector3 = raw_faces[f_i]
						tall_faces[f_i] = v
						tall_faces[raw_sz + f_i] = v + Vector3(0.0, 1.25, 0.0)
					var sb_g := StaticBody3D.new()
					sb_g.name = "GuardrailSolidWall"
					sb_g.set_meta("surface", "WALL")
					var wall_pm := PhysicsMaterial.new()
					wall_pm.friction = 0.02
					wall_pm.bounce = 0.22
					sb_g.physics_material_override = wall_pm
					var cs_g := CollisionShape3D.new()
					cs_g.name = "CollisionShape3D"
					var shape_g := ConcavePolygonShape3D.new()
					shape_g.set_faces(tall_faces)
					shape_g.backface_collision = true
					cs_g.shape = shape_g
					sb_g.add_child(cs_g)
					child.add_child(sb_g)
				else:
					child.create_trimesh_collision()
					if child.get_child_count() > before_count:
						var sb := child.get_child(child.get_child_count() - 1)
						sb.set_meta("surface", surf_tag)
						for sc in sb.get_children():
							if sc is CollisionShape3D and sc.shape is ConcavePolygonShape3D:
								(sc.shape as ConcavePolygonShape3D).backface_collision = true
						if surf_tag == "WALL" and sb is StaticBody3D:
							var wall_pm := PhysicsMaterial.new()
							wall_pm.friction = 0.02
							wall_pm.bounce = 0.22
							sb.physics_material_override = wall_pm

			if n.begins_with("Terrain_Dirt") and child.mesh:
				for s in range(child.mesh.get_surface_count()):
					var mat: Material = child.mesh.surface_get_material(s)
					if mat is StandardMaterial3D:
						mat.vertex_color_use_as_albedo = true
		_bake_node(child)
