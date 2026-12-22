extends RefCounted
## Four original settlements, physically joined by the coastal road network.
## Terrain grading and layout share the same records, avoiding sunken roads.
const TOWNS := [
	{"name":"Lindenfeld","center":Vector2(-520,-1040),"height":20.0,"xs":[-104.0,-32.0,37.0,105.0],"zs":[-88.0,-22.0,50.0,91.0],"kind":"village","entry":Vector2(-552,-949),"spawn":Vector2(-552,-1010),"yaw":0.0},
	{"name":"Falkenstadt","center":Vector2(490,-1030),"height":25.0,"xs":[-132.0,-60.0,0.0,66.0,132.0],"zs":[-112.0,-48.0,20.0,90.0],"kind":"city","entry":Vector2(490,-940),"spawn":Vector2(490,-1000),"yaw":0.0},
	{"name":"Seeblick","center":Vector2(1270,340),"height":15.0,"xs":[-88.0,-22.0,48.0,100.0],"zs":[-90.0,-20.0,55.0],"kind":"coast","entry":Vector2(1182,320),"spawn":Vector2(1210,320),"yaw":PI/2},
	{"name":"Auenried","center":Vector2(-1260,310),"height":12.0,"xs":[-110.0,-38.0,30.0,90.0],"zs":[-82.0,-10.0,62.0],"kind":"rural","entry":Vector2(-1170,300),"spawn":Vector2(-1200,300),"yaw":PI/2}
]
const CONNECTORS := [
	{"name":"Lindenfelder Allee","width":5.4,"points":[Vector2(-563,-565),Vector2(-575,-740),Vector2(-550,-850),Vector2(-552,-949)]},
	{"name":"Falkenstadt Landstraße","width":6.2,"points":[Vector2(380,-620),Vector2(430,-751),Vector2(484,-844),Vector2(490,-940)]},
	{"name":"Nordland-Verbindung","width":5.5,"points":[Vector2(-415,-1062),Vector2(-240,-1085),Vector2(-45,-1135),Vector2(185,-1070),Vector2(358,-1010)]},
	{"name":"Seeblick Küstenallee","width":5.7,"points":[Vector2(786,290),Vector2(932,335),Vector2(1080,357),Vector2(1182,320)]},
	{"name":"Auenrieder Landstraße","width":5.2,"points":[Vector2(-798,212),Vector2(-943,250),Vector2(-1035,284),Vector2(-1170,300)]}
]
const HALF:=5.4
const BOUNDS:=Rect2(Vector2(-1440,-1440),Vector2(2880,2400))
const JUNCTIONS:=[Vector2(-563,-565),Vector2(380,-620),Vector2(786,290),Vector2(-798,212),
	Vector2(-552,-949),Vector2(490,-940),Vector2(-415,-1062),Vector2(358,-1010),Vector2(1182,320),Vector2(-1170,300)]

static func grade(x:float,z:float,natural:float)->float:
	if absf(x)<1050 and z> -835:
		return natural
	for t in TOWNS:
		var c:Vector2=t.center
		var distance:=maxf(maxf(t.xs[0]-x+c.x,x-c.x-t.xs[-1]),maxf(t.zs[0]-z+c.y,z-c.y-t.zs[-1]))
		if distance<85:
			return lerpf(float(t.height),natural,smoothstep(12.0,85.0,distance))
	return natural

static func in_settlement(p:Vector2,padding:=0.0)->bool:
	for t in TOWNS:
		var q:Vector2=p-t.center
		if q.x>=t.xs[0]-padding and q.x<=t.xs[-1]+padding and q.y>=t.zs[0]-padding and q.y<=t.zs[-1]+padding:
			return true
	return false

static func near_junction(p:Vector2)->bool:
	for q in JUNCTIONS:
		if p.distance_squared_to(q)<34.0*34.0:
			return true
	return false

static func closest_region(p:Vector2,radius:float)->int:
	var index:=-1
	var best:=radius*radius
	for i in range(TOWNS.size()):
		var distance:=p.distance_squared_to(TOWNS[i].center)
		if distance<best:
			index=i
			best=distance
	return index

static func traffic_loop(index:int,reversed:bool)->Dictionary:
	var t:Dictionary=TOWNS[index]
	var c:Vector2=t.center
	var points:=PackedVector2Array([c+Vector2(t.xs[0],t.zs[0]),c+Vector2(t.xs[-1],t.zs[0]),c+Vector2(t.xs[-1],t.zs[-1]),c+Vector2(t.xs[0],t.zs[-1])])
	if reversed:
		points.reverse()
	return preload("res://scripts/street_traffic.gd").build_route(points)

func build(world,stream:bool)->void:
	for t in TOWNS:
		await _town(world,t,stream)
		world.landmarks.append({"name":t.name,"point":t.spawn,"yaw":t.yaw})
		print("REGIONAL TOWN ",t.name," streets=",t.xs.size()+t.zs.size()," blocks=",(t.xs.size()-1)*(t.zs.size()-1))

func _town(w,t:Dictionary,stream:bool)->void:
	var c:Vector2=t.center
	var y:float=t.height
	var xs:Array=t.xs
	var zs:Array=t.zs
	var x0:float=c.x+xs[0]
	var x1:float=c.x+xs[-1]
	var z0:float=c.y+zs[0]
	var z1:float=c.y+zs[-1]
	var mid_x:float=(x0+x1)*0.5
	# Horizontal roads own the intersections; vertical strips terminate at
	# their edges. The navigation graph has explicit continuous centerlines.
	for z_local in zs:
		var z:float=c.y+z_local
		w._solid(Vector3(mid_x,y+0.026,z),Vector3(x1-x0+2*HALF,0.052,2*HALF),w.asphalt)
		w.map_lines.append(PackedVector2Array([Vector2(x0-HALF,z),Vector2(x1+HALF,z)]))
		for xi in range(xs.size()-1):
			_marks(w,Vector3(c.x+xs[xi],y,z),Vector3(c.x+xs[xi+1],y,z))
	for x_local in xs:
		var x:float=c.x+x_local
		w.map_lines.append(PackedVector2Array([Vector2(x,z0-HALF),Vector2(x,z1+HALF)]))
		for zi in range(zs.size()-1):
			var a:float=c.y+zs[zi]
			var b:float=c.y+zs[zi+1]
			w._solid(Vector3(x,y+0.025,(a+b)*0.5),Vector3(2*HALF,0.05,b-a-2*HALF),w.asphalt)
			_marks(w,Vector3(x,y,a),Vector3(x,y,b))
	# Two pedestrian crossings per town at the central junction, set back
	# from the conflicting roadway. Shared paint batch, no collision geometry.
	var junction:=Vector2(c.x+xs[1],c.y+zs[1])
	for side in [-1,1]:
		var crossing:=Vector3(junction.x,y+0.058,junction.y+side*(HALF+1.9))
		for k in range(-4,5):
			w._box(crossing+Vector3(k*1.03,0,0),Vector3(0.52,0.013,2.0),w.paint)
		w._box(crossing+Vector3(side*2.7,0,side*1.55),Vector3(4.7,0.014,0.15),w.paint)
	# Distinct zoning per settlement and varied blocks rather than uniform
	# skyscraper grids. Detailed authored buildings use the existing LOD pool.
	for ix in range(xs.size()-1):
		for iz in range(zs.size()-1):
			var width:float=xs[ix+1]-xs[ix]-2*HALF
			var depth:float=zs[iz+1]-zs[iz]-2*HALF
			var p:=Vector3(c.x+(xs[ix]+xs[ix+1])*0.5,y,c.y+(zs[iz]+zs[iz+1])*0.5)
			var plaza:bool=ix==1 and iz==1
			var parking:bool=ix==0 and iz==0 and t.kind in ["city","coast"]
			w._solid(p+Vector3.UP*0.085,Vector3(width-0.8,0.17,depth-0.8),w.concrete if t.kind in ["city","coast"] else w.grass)
			# Continuous pavement inside the plot boundaries. Residential
			# gardens retain grass; the pedestrian edge is paved.
			if t.kind in ["village","rural"]:
				for side in [-1,1]:
					w._box(p+Vector3(side*(width*0.5-1.3),0.178,0),Vector3(1.8,0.016,depth-0.8),w.concrete)
					w._box(p+Vector3(0,0.178,side*(depth*0.5-1.3)),Vector3(width-4.4,0.016,1.8),w.concrete)
			if plaza:
				_town_square(w,p,t)
			elif parking:
				w._lot(p)
			elif t.kind=="rural" or t.kind=="village":
				# Two small houses with real spacing, private gardens and a drive.
				for side in [-1,1]:
					var home:=p+Vector3(side*width*0.22,0,-1.5)
					w._building(home,minf(18,width*0.37),minf(20,depth*0.55),2,posmod(ix+iz+side,5),"residential")
					w._box(home+Vector3(0,0.19,depth*0.36),Vector3(3.0,0.025,depth*0.22),w.concrete)
				w._tree(p+Vector3(0,0,depth*0.34))
			else:
				var zone:="financial" if t.kind=="city" and ix>=2 else "oldtown"
				if t.kind=="coast":
					zone="mixed" if (ix+iz)%2==0 else "oldtown"
				var stories:=4+(ix+iz)%3 if zone=="financial" else 2+(ix+iz)%2
				w._building(p,minf(width-12,31),minf(depth-12,31),stories,posmod(ix*2+iz,5),zone)
			# Lamps and trees remain on the plot, away from carriageways.
			for side in [-1,1]:
				w._lamp(p+Vector3(side*(width*0.5-2),0,side*(depth*0.5-2)))
				if not plaza and not parking:
					w._tree(p+Vector3(side*(width*0.5-4),0,-side*(depth*0.5-4)))
			if stream:
				await w.get_tree().process_frame
	# Named entrance signs and shelter on the broad pavement, with physical supports.
	var e:Vector2=t.entry
	var outward:=Vector2.DOWN if absf(e.y-z1)<1 else (Vector2.LEFT if absf(e.x-x0)<1 else Vector2.RIGHT)
	# A German-style yellow town entrance board with a dark frame, visible
	# from the arriving lane. Move it out of *all* planned road corridors.
	var at:=e+outward*11.0+outward.orthogonal()*8.5
	var yaw:=atan2(outward.x,outward.y)
	for offset in [8.5,10.5,12.5,14.5]:
		at=e+outward*11.0+outward.orthogonal()*offset
		if w.road_clearance.clear(at,Vector2(2.6,0.6),yaw):
			break
	if not w.road_clearance.clear(at,Vector2(2.6,0.6),yaw):
		return
	var sign_p:=Vector3(at.x,w.terrain_surface(at.x,at.y),at.y)
	var direction:=Vector3(sin(yaw),0,cos(yaw))
	var yellow:Material=w._mat("e5b837",0.55)
	var black:Material=w._mat("272a28",0.60)
	w._box(sign_p+Vector3.UP*1.25,Vector3(0.11,2.5,0.11),w.metal)
	w._obstacle(sign_p+Vector3.UP*1.25,Vector3(0.13,2.5,0.13))
	w._box(sign_p+Vector3.UP*2.17,Vector3(2.4,0.91,0.10),black,yaw)
	w._box(sign_p+Vector3.UP*2.17+direction*0.052,Vector3(2.30,0.81,0.018),yellow,yaw)
	w._sign(sign_p+Vector3.UP*2.24+direction*0.066,yaw,str(t.name),0.30,Color("202522"))
	w._sign(sign_p+Vector3.UP*1.92+direction*0.066,yaw,"Gemeinde Nordhafen",0.12,Color("202522"))

func _marks(w,a:Vector3,b:Vector3)->void:
	var d:=b-a
	var length:=d.length()
	var direction:=d.normalized()
	var yaw:=atan2(direction.x,direction.z)
	var right:=Vector3(direction.z,0,-direction.x)
	for k in range(ceili(length/12.0)):
		var offset:=float(k)*12.0+10.0
		if offset>length-8.0:
			continue
		w._box(a+direction*offset+Vector3.UP*0.061,Vector3(0.13,0.015,4.0),w.paint,yaw)
	for side in [-1,1]:
		var at:=a+d*0.5+right*float(side)*5.12
		w._box(at+Vector3.UP*0.061,Vector3(0.12,0.015,maxf(0.5,length-12.0)),w.paint,yaw)

func _town_square(w,p:Vector3,t:Dictionary)->void:
	# A recognisable central place built from shared existing materials.
	w._public_square(p,false)
	var color:Material=w._mat("c7bfa9",0.75)
	var trim:Material=w._mat("426762",0.68,0.12)
	if t.kind=="city":
		w._solid(p+Vector3.UP*5.7,Vector3(5.5,11.4,5.5),color)
		w._box(p+Vector3.UP*11.55,Vector3(6.5,0.3,6.5),w.metal)
		w._sign(p+Vector3(0,9.3,2.8),0,"F",1.3)
	elif t.kind=="village":
		w._solid(p+Vector3.UP*4.4,Vector3(4.5,8.8,4.5),w.brick)
		w._box(p+Vector3.UP*9.1,Vector3(5.1,0.55,5.1),w.roof)
		w._sign(p+Vector3(0,7.3,2.29),0,"XII",1.1)
	else:
		w._solid(p+Vector3.UP*0.5,Vector3(3.5,1.0,3.5),w.concrete)
		w._solid(p+Vector3.UP*2.4,Vector3(0.8,3.2,0.8),trim)
		w._box(p+Vector3.UP*4.1,Vector3(2.4,0.24,2.4),color)
		w._sign(p+Vector3(0,3.5,0.5),0,str(t.name).to_upper(),0.42)
