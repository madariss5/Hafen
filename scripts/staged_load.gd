extends RefCounted
## Never call load_threaded_get before the resource is ready. Keep the
## main thread free for rendering and input even on a slow Android filesystem.

static func resource(tree:SceneTree,path:String,type_hint:String,timeout_ms:=30000)->Resource:
	if not ResourceLoader.exists(path,type_hint):
		return null
	var error:=ResourceLoader.load_threaded_request(path,type_hint,false)
	if error!=OK and error!=ERR_BUSY:
		return null
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<deadline:
		var status:=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			return ResourceLoader.load_threaded_get(path)
		if status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		await tree.process_frame
	push_warning("HAFEN_LOAD_TIMEOUT "+path)
	return null
