extends SceneTree
## Offline: bake a map's navigation mesh and dump it for spot placement.
##   -- <glb> <[scale,rotY,x,y,z]> <out.res> <out.json>
func _init():
	var a := OS.get_cmdline_user_args()
	var m: Node3D = load(a[0]).instantiate()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(m)
	var c: Array = str_to_var(a[1])
	m.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(c[1])).scaled(Vector3.ONE * c[0]), Vector3(c[2], c[3], c[4]))
	printerr("waiting"); await process_frame; printerr("frame ok")
	MapTools.add_collision(holder)
	var t := Time.get_ticks_msec()
	var nm := MapTools.bake(holder)
	print("baked in %dms: %d verts %d polys" % [Time.get_ticks_msec() - t, nm.get_vertices().size(), nm.get_polygon_count()])
	ResourceSaver.save(nm, a[2], ResourceSaver.FLAG_COMPRESS)
	var polys := []
	for i in nm.get_polygon_count():
		polys.append(Array(nm.get_polygon(i)))
	var verts := []
	for v in nm.get_vertices():
		verts.append([v.x, v.y, v.z])
	var f := FileAccess.open(a[3], FileAccess.WRITE)
	f.store_string(JSON.stringify({"verts": verts, "polys": polys}))
	quit()
