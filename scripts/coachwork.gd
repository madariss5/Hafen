extends RefCounted
# Cross sections use longitudinal metres, positive Z toward the headlights.
var batches:Dictionary={}
var estate:=false
var paint:StandardMaterial3D
var black:StandardMaterial3D
var glass:StandardMaterial3D
var chrome:StandardMaterial3D
var tail:StandardMaterial3D
var head:StandardMaterial3D
var alloy:StandardMaterial3D
var rubber:StandardMaterial3D

func finish(label:String,hex:String,metal:float,rough:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.resource_name=label
	m.albedo_color=Color(hex)
	m.metallic=metal
	m.roughness=rough
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

var forming_body:=true

func form(p:Vector3)->Vector3:
	if not forming_body or absf(p.z)<1.86:
		return p
	# Vary bumper projection across the fascia. Recess the sills and grille,
	# carry shoulder lines around the corners and roll the lip under the car.
	var t:=smoothstep(1.86,2.31,absf(p.z))
	var x:=absf(p.x)
	var front:=p.z>0
	var crown:=0.155*pow(x/0.85,2.6)
	var lower:=0.056*exp(-pow((p.y-0.372)/0.07,2))
	var lip:=0.051*exp(-pow((p.y-0.18)/0.12,2))
	var nose:=0.045*exp(-pow((p.y-0.62)/0.09,2))
	p.z+=signf(p.z)*t*(nose-crown-lower+lip)
	p.x*=1.0-t*(0.05+0.07*smoothstep(0.73,0.87,x))
	p.y+=t*(0.06*pow(x,2)-0.055 if front else 0.045*pow(x,2))
	return p

func quad(m:Material,a:Vector3,b:Vector3,c:Vector3,d:Vector3,out:Vector3)->void:
	if not batches.has(m):
		var tool:=SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(m)
		batches[m]=tool
	var t:SurfaceTool=batches[m]
	var flip:=(b-a).cross(c-a).dot(out)>0
	for p in ([a,c,b,a,d,c] if flip else [a,b,c,a,c,d]):
		t.add_vertex(form(p))

func bake(parent:Node3D)->void:
	var mesh:=ArrayMesh.new()
	for mat in batches:
		var t:SurfaceTool=batches[mat]
		t.generate_normals()
		t.index()
		t.commit(mesh)
	var obj:=MeshInstance3D.new()
	obj.mesh=mesh
	parent.add_child(obj)
	batches.clear()

func bar(m:Material,a:Vector3,b:Vector3,r:float,count:int=8)->void:
	var axis:=(b-a).normalized()
	var u:=axis.cross(Vector3.UP if absf(axis.y)<0.9 else Vector3.RIGHT).normalized()*r
	for j in range(count):
		var v:=u.rotated(axis,TAU*j/count)
		var w:=u.rotated(axis,TAU*(j+1)/count)
		quad(m,a+v,a+w,b+w,b+v,v+w)
		quad(m,b,b+v,b+w,b,axis)
		quad(m,a,a+w,a+v,a,-axis)

func pipe(a:Vector3,b:Vector3,r:float)->void:
	var direction:=(b-a).normalized()
	var u:=direction.cross(Vector3.UP).normalized()
	for i in range(32):
		var v:=u.rotated(direction,TAU*i/32)
		var w:=u.rotated(direction,TAU*(i+1)/32)
		quad(chrome,a+v*r,a+w*r,b+w*r,b+v*r,v+w)
		quad(chrome,b+v*r,b+w*r,b+w*(r-0.007),b+v*(r-0.007),direction)
		quad(black,b+v*(r-0.007),b+w*(r-0.007),a+w*(r-0.008),a+v*(r-0.008),-v-w)
	bar(black,a-direction*0.006,a, r-0.008,32)

func oval(m:Material,origin:Vector3,r:Vector3)->void:
	var shape:=SphereMesh.new()
	shape.radial_segments=18
	shape.rings=8
	var data:=shape.get_mesh_arrays()
	var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	for k in range(0,ids.size(),3):
		var a:=points[ids[k]]*Vector3(2,1,2)*r
		var b:=points[ids[k+1]]*Vector3(2,1,2)*r
		var c:=points[ids[k+2]]*Vector3(2,1,2)*r
		quad(m,origin+a,origin+b,origin+c,origin+c,a+b+c)

func width(z:float)->float:
	return 0.935+0.068*exp(-pow((absf(z)-1.4)*2.1,2))-0.11*pow(absf(z)/2.31,9)
func belt(z:float)->float:
	return 0.92-0.037*z-0.14*pow(maxf(z,0)/2.31,4)
func edge(z:float)->float:
	var dist:=absf(absf(z)-1.4)
	return 0.145 if dist>0.387 else 0.344+sqrt(maxf(0,0.15-dist*dist))
func body(z:float,s:float)->Array[Vector3]:
	var w:=width(z)
	var y:=belt(z)
	var h:=edge(z)
	var row:Array[Vector3]=[]
	for p in [Vector2(0,0.148),Vector2(w-0.16,h),Vector2(w-0.02,h),Vector2(w,lerpf(h,y,0.26)),Vector2(w-0.031,lerpf(h,y,0.55)),Vector2(w+0.005,y-0.066),Vector2(w-0.008,y-0.028),Vector2(w-0.045,y),Vector2(w-0.105,y+0.017),Vector2(w*0.68,y+0.03),Vector2(w*0.49,y+0.022),Vector2(0,y+0.042)]:
		row.append(Vector3(s*p.x,p.y,z))
	return row
func cabin(z:float,s:float)->Array[Vector3]:
	var level:=minf(clampf((1.04-z)/0.88,0,1),clampf((z+(2.19 if estate else 1.91))/(0.36 if estate else 1.10),0,1))
	var top:=lerpf(belt(z)+0.005,(1.51 if estate else 1.345)-0.045*pow(z+0.45,2),level)
	var low:=belt(z)
	var side:=width(z)-0.06
	var roof:=side-0.153*level
	return [Vector3(s*side,low,z),Vector3(s*(side-0.014),low+0.049*level,z),Vector3(s*roof,top-0.052*level,z),Vector3(s*(roof-0.03),top-0.011*level,z),Vector3(s*(roof-0.09),top+0.014,z),Vector3(s*(roof-0.19),top+0.039,z),Vector3(0,top+0.055,z)]
func wheel(parent:Node3D,side:float,z:float)->void:
	var hub:=Node3D.new()
	hub.name=("WheelFront" if z>0 else "WheelRear")+("L" if side>0 else "R")
	hub.position=Vector3(0.836*side,0.35,z)
	parent.add_child(hub)
	var profile:=[Vector2(-0.122,0.24),Vector2(-0.129,0.314),Vector2(-0.105,0.348),Vector2(0.102,0.348),Vector2(0.123,0.326),Vector2(0.129,0.294),Vector2(0.123,0.253),Vector2(0.133,0.248),Vector2(0.131,0.232),Vector2(-0.09,0.226)]
	for j in range(56):
		var v:=Vector3.UP.rotated(Vector3.RIGHT,TAU*j/56)
		var w:=Vector3.UP.rotated(Vector3.RIGHT,TAU*(j+1)/56)
		for i in range(profile.size()-1):
			var a:Vector2=profile[i]
			var b:Vector2=profile[i+1]
			var x:=Vector3.RIGHT*side
			quad(rubber if i<6 else chrome,x*a.x+v*a.y,x*a.x+w*a.y,x*b.x+w*b.y,x*b.x+v*b.y,x*(a.y-b.y)+v*(b.x-a.x))
	var axis:=Vector3.RIGHT*side
	bar(black,axis*0.01,axis*0.034,0.229,48)
	bar(black,axis*0.046,axis*0.057,0.197,48)
	for i in range(10):
		var dir:=Vector3.UP.rotated(axis,TAU*i/10)
		for sign_y in [-1,1]:
			bar(alloy,axis*0.127+dir*0.033,axis*0.106+dir.rotated(axis,sign_y*0.115)*0.245,0.015)
		bar(black,axis*0.057+dir*0.17,axis*0.06+dir*0.17,0.006)
	bar(chrome,axis*0.08,axis*0.135,0.058,24)
	bar(black,axis*0.135,axis*0.14,0.034,20)
	for i in range(5):
		var pin:=Vector3.UP.rotated(axis,TAU*i/5)*0.045
		bar(black,pin+axis*0.135,pin+axis*0.14,0.006)
	bake(hub)

func make(wagon:bool)->Node3D:
	estate=wagon
	paint=finish("Paint 1","1c4552" if estate else "345695",0.55,0.24)
	paint.clearcoat_enabled=true
	paint.clearcoat=0.92
	paint.clearcoat_roughness=0.15
	black=finish("Trim","10141a",0.23,0.42)
	glass=finish("Glass","152633",0.65,0.105)
	chrome=finish("Chrome","a7b2be",0.84,0.19)
	rubber=finish("Tire","161718",0,0.76)
	alloy=finish("Rim","c3cdd5",0.56,0.23)
	tail=finish("Brakelight","e3190d",0.23,0.22)
	head=finish("Headlight","e5f5ff",0.23,0.22)
	var root:=Node3D.new()
	forming_body=true
	for s:float in [-1.0,1.0]:
		var side:=Vector3.RIGHT*s
		var prev:=body(-2.31,s)
		for n in range(1,201):
			var z:float=-2.31+4.62*n/200
			var row:=body(z,s)
			for i in range(row.size()-1):
				var normal:=side if i<7 else Vector3.UP
				if i<2:
					normal=Vector3.DOWN
				quad(black if i<2 else paint,prev[i],row[i],row[i+1],prev[i+1],normal)
			if edge(z)>0.2 and edge(z-0.0231)>0.2:
				bar(black,prev[2],row[2],0.012,5)
			if absf(z)<1.01:
				bar(black,prev[2],row[2],0.029,6)
			prev=row
		var rear:float=-2.19 if estate else -1.91
		prev=cabin(rear,s)
		for n in range(1,101):
			var z:float=lerpf(rear,1.04,n/100.0)
			var row:=cabin(z,s)
			for i in range(6):
				var panel:=paint
				if i==1:
					panel=black if absf(z+0.38)<0.058 or z>0.93 or z<rear+0.2 else glass
				if i>=4 and (z>0.17 or z<(-1.83 if estate else -0.85)):
					panel=glass
				quad(panel,prev[i],row[i],row[i+1],prev[i+1],side if i<3 else Vector3.UP)
			bar(chrome,prev[1],row[1],0.009,5)
			prev=row
		for z in [-0.39,0.91]:
			var row:=body(z,s)
			for i in range(2,7):
				bar(black,row[i]+side*0.003,row[i+1]+side*0.003,0.004,5)
		for z in ([-1.09,-0.23] if estate else [-0.24]):
			var handle:=Vector3(s*width(z),belt(z)-0.106,z)
			bar(chrome,handle,handle+Vector3.BACK*0.161,0.015)
		var mirror:=Vector3(1.026*s,1.024,0.67)
		bar(black,mirror,Vector3(0.79*s,0.946,0.72),0.033)
		oval(paint,mirror,Vector3(0.136,0.061,0.089))
		oval(chrome,mirror-Vector3.BACK*0.058,Vector3(0.108,0.046,0.029))
		for sign_z:int in [-1,1]:
			var z:float=sign_z*2.31
			var row:=body(z,s)
			var out:=Vector3.BACK*sign_z
			# Subdivide the end caps before bending them around the fenders.
			for i in range(2,row.size()-1):
				for u in range(12):
					for j in range(5):
						var pivot:=Vector3(0,0.15,z)
						var l:=row[i].lerp(row[i+1],j/5.0)
						var r:=row[i].lerp(row[i+1],(j+1)/5.0)
						quad(paint,pivot.lerp(l,u/12.0),pivot.lerp(l,(u+1)/12.0),pivot.lerp(r,(u+1)/12.0),pivot.lerp(r,u/12.0),out)
			var y:=0.837 if sign_z<0 else 0.637
			var start:=Vector3(0.302*s,y,z)+out*0.005
			var end:=Vector3(0.85*s,y+0.029,z)+out*0.004
			var lamp:=tail if sign_z<0 else head
			for i in range(14):
				var u:=i/14.0
				var v:=(i+1)/14.0
				var a:=start.lerp(end,u)+Vector3.UP*(u*u*0.025)
				var b:=start.lerp(end,v)+Vector3.UP*(v*v*0.025)
				bar(black,a,b,0.066-0.023*u,12)
				var inset:=out*(0.064-0.022*u)
				bar(lamp,a+inset+Vector3.UP*0.021,b+inset+Vector3.UP*0.021,0.0105)
				if i<11:
					bar(lamp,a+inset-Vector3.UP*0.015,b+inset-Vector3.UP*0.015,0.0065)
				if sign_z>0 and i in [3,6,9]:
					bar(chrome,a+inset,a+inset+out*0.012,0.023,12)
			for k in range(6):
				for j in range(10):
					var strip:=Vector3(0,0.2+k*0.022,z)+out*0.016
					var step:=side*(0.82-k*0.013)*0.1
					bar(black,strip+step*j,strip+step*(j+1),0.015)
			for j in range(12):
				var floor_edge:=Vector3(0,0.157,z)+out*0.035
				bar(black,floor_edge+side*j*0.071,floor_edge+side*(j+1)*0.071,0.021)
			if sign_z>0:
				for k in range(8):
					var strip:=Vector3(0,0.43+k*0.028,z+0.009)
					bar(black,strip,strip+side*(0.29-k*0.008),0.017)
				for k in range(6):
					var vent:=Vector3(s*(0.49+k*0.051),0.366,z+0.029)
					bar(black,vent,vent+Vector3.UP*0.174+side*0.037,0.033)
				for k in range(14):
					var z1:=1.04+0.089*k
					var z2:=z1+0.089
					bar(black,body(z1,s)[9],body(z2,s)[9],0.004)
				bar(chrome,Vector3(0,0.546,z+0.032),Vector3(0.058*s,0.576,z+0.032),0.012)
			else:
				for k in range(9):
					var seam:=Vector3(s*0.087*k,0.69,z+0.004)
					bar(black,seam,seam+side*0.087,0.007)
					var lip:=Vector3(s*0.086*k,1.04,z)
					bar(black,lip,lip+side*0.086,0.025)
				for k in range(4):
					var diff:=Vector3(s*(0.07+0.11*k),0.142,z+0.03)
					bar(black,diff,diff+Vector3.UP*0.117,0.019)
				var exhaust:=Vector3(s*0.615,0.233,z)
				pipe(exhaust-out*0.065,exhaust+out*0.085,0.059)
	bake(root)
	forming_body=false
	for s:float in [-1.0,1.0]:
		wheel(root,s,1.4)
		wheel(root,s,-1.4)
	return root

