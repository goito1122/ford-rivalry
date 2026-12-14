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


func _should_chunk_mesh(mesh_name: String, mesh: Mesh) -> bool:
	if mesh == null:
		return false
	var sz: Vector3 = mesh.get_aabb().size
	if maxf(sz.x, sz.z) < 120.0:
		return false
	for prefix in [
		"Mountain_Pine",
		"Terrain_Dirt",
		"Track_Guardrails",
		"Track_Markings",
		"Track_Streetlights",
		"Roadside_Boulders",
		"Track_Gravel",
		"Track_Asphalt",
		"Downtown_Neon",
	]:
		if mesh_name.begins_with(prefix):
			return true
	return false


func _split_mesh_into_grid(mi: MeshInstance3D, parent_node: Node, grid_n: int = 3) -> int:
	var src_mesh: Mesh = mi.mesh
	var aabb: AABB = src_mesh.get_aabb()
	var mn: Vector3 = aabb.position
	var sz: Vector3 = aabb.size
	var inv_x: float = float(grid_n) / maxf(sz.x, 1.0)
	var inv_z: float = float(grid_n) / maxf(sz.z, 1.0)
	var num_cells: int = grid_n * grid_n
	var cell_meshes: Array[ArrayMesh] = []
	cell_meshes.resize(num_cells)
	var cell_has_data: PackedByteArray = PackedByteArray()
	cell_has_data.resize(num_cells)

	for s in range(src_mesh.get_surface_count()):
		if src_mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays: Array = src_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var raw_idx = arrays[Mesh.ARRAY_INDEX]
		if verts.is_empty() or raw_idx == null:
			continue
		var indices: PackedInt32Array = raw_idx
		if indices.size() < 3:
			continue
		var mat: Material = src_mesh.surface_get_material(s)
		var buckets: Array = []
		buckets.resize(num_cells)
		for c in range(num_cells):
			buckets[c] = PackedInt32Array()

		var tri_count: int = indices.size() / 3
		for t in range(tri_count):
			var i0: int = indices[t * 3]
			var i1: int = indices[t * 3 + 1]
			var i2: int = indices[t * 3 + 2]
			var ctr: Vector3 = (verts[i0] + verts[i1] + verts[i2]) * (1.0 / 3.0)
			var gx: int = clampi(int(floor((ctr.x - mn.x) * inv_x)), 0, grid_n - 1)
			var gz: int = clampi(int(floor((ctr.z - mn.z) * inv_z)), 0, grid_n - 1)
			var cid: int = gx + gz * grid_n
			var b: PackedInt32Array = buckets[cid]
			b.append(i0)
			b.append(i1)
			b.append(i2)

		var norms = arrays[Mesh.ARRAY_NORMAL]
		var tangs = arrays[Mesh.ARRAY_TANGENT]
		var cols = arrays[Mesh.ARRAY_COLOR]
		var uvs = arrays[Mesh.ARRAY_TEX_UV]
		var uv2s = arrays[Mesh.ARRAY_TEX_UV2]

		for cid in range(num_cells):
			var tri_idx: PackedInt32Array = buckets[cid]
			if tri_idx.is_empty():
				continue
			var remap: PackedInt32Array = PackedInt32Array()
			remap.resize(verts.size())
			remap.fill(-1)
			var new_verts := PackedVector3Array()
			var new_norms := PackedVector3Array()
			var new_tangs := PackedFloat32Array()
			var new_cols := PackedColorArray()
			var new_uvs := PackedVector2Array()
			var new_uv2s := PackedVector2Array()
			var new_idx := PackedInt32Array()
			new_idx.resize(tri_idx.size())
			for k in range(tri_idx.size()):
				var ov: int = tri_idx[k]
				var nv: int = remap[ov]
				if nv == -1:
					nv = new_verts.size()
					remap[ov] = nv
					new_verts.append(verts[ov])
					if norms != null and norms.size() == verts.size():
						new_norms.append(norms[ov])
					if tangs != null and tangs.size() == verts.size() * 4:
						var tb: int = ov * 4
						new_tangs.append(tangs[tb])
						new_tangs.append(tangs[tb + 1])
						new_tangs.append(tangs[tb + 2])
						new_tangs.append(tangs[tb + 3])
					if cols != null and cols.size() == verts.size():
						new_cols.append(cols[ov])
					if uvs != null and uvs.size() == verts.size():
						new_uvs.append(uvs[ov])
					if uv2s != null and uv2s.size() == verts.size():
						new_uv2s.append(uv2s[ov])
				new_idx[k] = nv

			var new_arr := []
			new_arr.resize(Mesh.ARRAY_MAX)
			new_arr[Mesh.ARRAY_VERTEX] = new_verts
			if not new_norms.is_empty():
				new_arr[Mesh.ARRAY_NORMAL] = new_norms
			if not new_tangs.is_empty():
				new_arr[Mesh.ARRAY_TANGENT] = new_tangs
			if not new_cols.is_empty():
				new_arr[Mesh.ARRAY_COLOR] = new_cols
			if not new_uvs.is_empty():
				new_arr[Mesh.ARRAY_TEX_UV] = new_uvs
			if not new_uv2s.is_empty():
				new_arr[Mesh.ARRAY_TEX_UV2] = new_uv2s
			new_arr[Mesh.ARRAY_INDEX] = new_idx

			var am: ArrayMesh = cell_meshes[cid]
			if am == null:
				am = ArrayMesh.new()
				cell_meshes[cid] = am
			var s_idx: int = am.get_surface_count()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
			if mat:
				am.surface_set_material(s_idx, mat)
			cell_has_data[cid] = 1

	var created: int = 0
	var vis_dist: float = 0.0
	if mi.name.begins_with("Mountain_Pine") or mi.name.begins_with("Roadside_Boulders"):
		vis_dist = 250.0
	for cid in range(num_cells):
		if cell_has_data[cid] == 0:
			continue
		var chunk_mi := MeshInstance3D.new()
		chunk_mi.name = "%s_C%d" % [mi.name, cid]
		chunk_mi.mesh = cell_meshes[cid]
		chunk_mi.transform = mi.transform
		chunk_mi.cast_shadow = mi.cast_shadow
		if vis_dist > 0.0:
			chunk_mi.visibility_range_end = vis_dist
		parent_node.add_child(chunk_mi)
		created += 1
	return created


func _bake_node(node: Node) -> void:
	var children_snapshot: Array[Node] = node.get_children()
	for child in children_snapshot:
		if child is MeshInstance3D:
			var n: String = child.name
			if not n.begins_with("Track_Gantry") and not n.begins_with("Track_Rock_Tunnel"):
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var surf_tag: String = ""
			if n.begins_with("Track_Asphalt"):
				surf_tag = "ASPHALT"
			elif n.begins_with("Track_Ramps"):
				surf_tag = "RAMP"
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

			if _should_chunk_mesh(n, child.mesh):
				var num_chunks: int = _split_mesh_into_grid(child, node, 3)
				if num_chunks > 0:
					child.mesh = null
		_bake_node(child)
