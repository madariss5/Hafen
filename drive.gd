extends Node3D
var car=Node3D.new()
var cam=Camera3D.new()
var hud=Control.new()
var speed=0.0
var steer=0.0
var velocity=Vector3.ZERO
var wheels=[]
var fronts=[]
var paints=[]
var boxes={}
var obstacles=[]
var touches={}
var targets=[Vector3(3,0,-18),Vector3(58,0,-55),Vector3(-53,0,45)]
var stage=0
var parked=0.0
var paint=0
var view=0
var colors=["ff5928","0bb9b4","e4e6ed","5246ae"]
var font=ThemeDB.fallback_font
var dark="101724"
var glass="24445b"
var white="f6efe0"
var mint=Color("69f6d5")
var flash=0.0
var best=0
var elapsed=0.0
var signal_dir=0
var lamps=[]
var mats={}
var rng=RandomNumberGenerator.new()
func mat(c):
 if mats.has(c): return mats[c]
 var m=StandardMaterial3D.new()
 m.albedo_color=Color(c)
 m.roughness=0.78
 if c in ["414756","acafb4","98745f"]:
  var tex="asphalt" if c=="414756" else ("brick" if c=="98745f" else "concrete")
  var base="res://textures/"+tex
  m.albedo_texture=load(base+".jpg" if ResourceLoader.exists(base+".jpg") else base+".png")
  for ext in [".png",".jpg"]:
   if ResourceLoader.exists(base+"_normal"+ext):
    m.normal_enabled=true
    m.normal_texture=load(base+"_normal"+ext)
   if ResourceLoader.exists(base+"_rough"+ext):
    m.roughness_texture=load(base+"_rough"+ext)
    m.roughness=1.0
  m.albedo_color=Color.WHITE
  m.uv1_triplanar=true
  m.uv1_world_triplanar=true
  m.uv1_scale=Vector3(0.35,0.35,0.35)
 if c in colors:
  m.clearcoat_enabled=true
  m.clearcoat=0.85
  m.clearcoat_roughness=0.12
 if c==glass or c in colors:
  m.roughness=0.19
  m.metallic=0.65 if c in colors else 0.22
 if c in ["ff1d12","fff2bd","56ffcc","ffab19"]:
  m.emission_enabled=true
  m.emission=Color(c)
  m.emission_energy_multiplier=1.6
 mats[c]=m
 return m
func box(parent,p,s,c):
 var b=MeshInstance3D.new()
 if not boxes.has(s):
  var mesh=BoxMesh.new()
  mesh.size=s
  boxes[s]=mesh
 b.mesh=boxes[s]
 b.material_override=mat(c)
 parent.add_child(b)
 b.position=p
 return b
func cyl(parent,p,r,h,c,n=20):
 var b=MeshInstance3D.new()
 var m=CylinderMesh.new()
 m.top_radius=r
 m.bottom_radius=r
 m.height=h
 m.radial_segments=n
 b.mesh=m
 b.material_override=mat(c)
 parent.add_child(b)
 b.position=p
 return b
func shell(rows,c):
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var prev=[]
 for row in rows:
  var z=row[0]
  var w=row[1]
  var y=row[2]
  var low=row[3]
  var ring=[]
  for f in [[-1,0],[-1,0.65],[-0.93,0.91],[-0.75,1],[0.75,1],[0.93,0.91],[1,0.65],[1,0],[0,0]]:
   ring.append(Vector3(w*f[0],lerpf(low,y,f[1]),z))
  if prev.size():
   for i in range(9):
    var j=(i+1)%9
    for v in [prev[i],ring[i],ring[j],prev[i],ring[j],prev[j]]: st.add_vertex(v)
  prev=ring
 st.generate_normals()
 var b=MeshInstance3D.new()
 b.mesh=st.commit()
 car.add_child(b)
 b.material_override=mat(c)
 b.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
 if c in colors: paints.append(b)
func body(p,s):
 var b=box(car,p,s,colors[0])
 paints.append(b)
 return b
func coupe():
 add_child(car)
 shell([[-2.25,0.76,0.54,0.24],[-2.09,0.95,0.72,0.19],[-1.42,1.01,0.88,0.17],[-0.8,0.94,0.86,0.16],[0.38,0.95,0.85,0.16],[1.29,1.045,0.94,0.17],[2.04,0.99,0.89,0.23],[2.18,0.90,0.81,0.32]],colors[0])
 shell([[-1.04,0.84,0.82,0.76],[-0.21,0.755,1.32,0.78],[0.43,0.75,1.36,0.77],[0.77,0.77,1.29,0.8],[1.62,0.88,0.89,0.8]],glass)
 body(Vector3(0,1.333,0.21),Vector3(1.34,0.052,0.77))
 body(Vector3(0,0.54,2.13),Vector3(1.81,0.54,0.1))
 body(Vector3(0,0.4,-2.18),Vector3(1.57,0.33,0.14))
 box(car,Vector3(0,0.68,2.191),Vector3(1.79,0.164,0.035),dark)
 box(car,Vector3(0,0.34,2.19),Vector3(1.65,0.21,0.055),dark)
 box(car,Vector3(0,0.52,2.2),Vector3(0.45,0.125,0.03),white)
 box(car,Vector3(0,0.88,2.05),Vector3(1.93,0.046,0.18),dark)
 box(car,Vector3(0,0.44,-2.26),Vector3(1.23,0.22,0.04),dark)
 for side in [-1,1]:
  body(Vector3(side*0.79,1.1,1.1),Vector3(0.115,0.085,1.04)).rotation.x=0.47
  body(Vector3(side*0.755,1.07,-0.62),Vector3(0.065,0.065,1.01)).rotation.x=-0.55
  box(car,Vector3(side*0.98,0.165,0),Vector3(0.09,0.095,2.1),dark)
  body(Vector3(side*1.01,0.935,-0.53),Vector3(0.23,0.103,0.18))
  box(car,Vector3(side*0.53,0.71,2.218),Vector3(0.65,0.043,0.025),"ff1d12")
  lamps.append(box(car,Vector3(side*0.72,0.645,2.218),Vector3(0.29,0.039,0.025),"ff1d12"))
  box(car,Vector3(side*0.63,0.595,-2.209),Vector3(0.44,0.055,0.11),"fff2bd")
  for dx in [0.52,0.69]:
   cyl(car,Vector3(side*dx,0.32,2.233),0.077,0.13,"7c8490").rotation.x=PI/2
   cyl(car,Vector3(side*dx,0.32,2.243),0.058,0.14,dark).rotation.x=PI/2
  for z in [-1.4,1.39]:
   var pivot=Node3D.new()
   car.add_child(pivot)
   pivot.position=Vector3(side*0.951,0.354,z)
   if z<0: fronts.append(pivot)
   var wheel=Node3D.new()
   pivot.add_child(wheel)
   wheels.append(wheel)
   for a in [[0.355,0.26,"11141b"],[0.275,0.269,"b4bfcb"],[0.247,0.274,dark],[0.069,0.302,"bbc7ce"]]:
    cyl(wheel,Vector3.ZERO,a[0],a[1],a[2],32).rotation.z=PI/2
   for i in range(7):
    var angle=i*TAU/7
    box(wheel,Vector3(side*0.142,0.14*cos(angle),0.14*sin(angle)),Vector3(0.027,0.23,0.035),"abb8c4").rotation.x=angle
func block(p,s,c):
 obstacles.append(Rect2(p.x-s.x/2,p.z-s.z/2,s.x,s.z))
 box(self,p,s,c)
func city():
 rng.seed=81
 box(self,Vector3(0,-0.22,0),Vector3(330,0.44,330),"414756")
 box(self,Vector3(0,-1.05,0),Vector3(1600,0.1,1600),"287b92")
 for a in range(-2,3):
  for i in range(-19,20):
   if abs(i)%8 in [0,1,7]:continue
   box(self,Vector3(a*64,0.015,i*8),Vector3(0.14,0.025,3.8),white)
   box(self,Vector3(i*8,0.015,a*64),Vector3(3.8,0.025,0.14),white)
 for ix in range(-2,2):
  for iz in range(-2,2):
   var center=Vector3(ix*64+32,0,iz*64+32)
   if ix==0 and iz==-1:continue
   box(self,center+Vector3.UP*0.04,Vector3(46,0.08,46),"acafb4")
   for x in [-11,11]:
    for z in [-11,11]:
     var p=center+Vector3(x,0,z)
     var h=rng.randi_range(3,12)*3
     var cl=["98745f","acafb4","b5a99b","435a73"][rng.randi_range(0,3)]
     block(p+Vector3.UP*h/2,Vector3(19,h,18),cl)
     for y in range(2,h,3):
      for k in [-7,-3.5,0,3.5,7]:
       for side in [-1,1]:
        box(self,p+Vector3(k,y,side*9.04),Vector3(2.35,1.85,0.12),"27384c")
        box(self,p+Vector3(k,y,side*9.12),Vector3(2.13,1.64,0.08),"24445b")
        box(self,p+Vector3(side*9.54,y,k),Vector3(0.12,1.85,2.35),"27384c")
        box(self,p+Vector3(side*9.62,y,k),Vector3(0.08,1.64,2.13),"24445b")
      box(self,p+Vector3.UP*(y-1.15),Vector3(19.2,0.16,18.2),"b5a99b")
     for side in [-1,1]:
      box(self,p+Vector3(0,1.3,side*9.12),Vector3(3.0,2.6,0.15),"24445b")
     box(self,p+Vector3.UP*(h+1),Vector3(6,2,7),"85929e")
   for corner in [Vector3(-21,0,21),Vector3(21,0,-21)]:
    var p=center+corner
    cyl(self,p+Vector3.UP*2,0.17,4,"5d443c")
    for j in range(5):
     var crown=MeshInstance3D.new()
     var sm=SphereMesh.new()
     sm.radius=1.35
     sm.height=2.7
     sm.radial_segments=12
     sm.rings=6
     crown.mesh=sm
     crown.material_override=mat(["235752","307462","489477"][j%3])
     add_child(crown)
     crown.position=p+Vector3(cos(j*2.4)*0.85,4.2+j*0.24,sin(j*2.4)*0.85)
   for side in [-1,1]:
    for k in [-15,15]:
     var lp=center+Vector3(side*22,0,k)
     cyl(self,lp+Vector3.UP*2.7,0.075,5.4,"59616a",10)
     box(self,lp+Vector3(0,5.35,0),Vector3(0.65,0.13,0.28),"59616a")
     box(self,lp+Vector3(0,5.26,0),Vector3(0.48,0.04,0.18),"fff2bd")
 for a in range(-2,3):
  for b in range(-2,3):
   for j in range(-5,6):
    box(self,Vector3(a*64+j*1.2,0.021,b*64-8),Vector3(0.58,0.022,2.7),"c0c6c6")
 for i in range(16):
  var p=Vector3(28,0.02,-10-i*3)
  box(self,p,Vector3(6,0.025,0.1),white)
 for i in range(34):
  var a=i*TAU/34
  var h=rng.randf_range(20,88)
  var hill=cyl(self,Vector3(cos(a)*345,h*0.5-6,sin(a)*345),92,h,"587087",8)
  hill.mesh.top_radius=9
 for p in targets:
  for side in [-1,1]:
   box(self,p+Vector3(side*1.65,0.04,0),Vector3(0.12,0.04,6.1),"56ffcc")
   box(self,p+Vector3(0,0.04,side*3),Vector3(3.3,0.04,0.12),"56ffcc")
var marker=Node3D.new()
func _ready():
 var world=WorldEnvironment.new()
 var env=Environment.new()
 world.environment=env
 add_child(world)
 env.background_mode=Environment.BG_SKY
 var sky=Sky.new()
 var sky_mat=ProceduralSkyMaterial.new()
 sky_mat.sky_top_color=Color("397dbe")
 sky_mat.sky_horizon_color=Color("b8d5ec")
 sky_mat.ground_horizon_color=Color("a4b4c1")
 sky.sky_material=sky_mat
 env.sky=sky
 env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
 env.ambient_light_color=Color("c2d6fa")
 env.ambient_light_energy=0.55
 env.fog_enabled=true
 env.fog_density=0.0007
 env.fog_light_color=Color("b9c9d8")
 env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
 var sun=DirectionalLight3D.new()
 add_child(sun)
 sun.rotation_degrees=Vector3(-48,-42,0)
 sun.light_color=Color("ffdfb4")
 sun.light_energy=1.05
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=93
 var sound=AudioStreamGenerator.new()
 sound.mix_rate=22050
 sound.buffer_length=0.12
 player.stream=sound
 add_child(player)
 player.play()
 city()
 batch()
 coupe()
 add_child(cam)
 cam.fov=65
 cam.far=620
 add_child(marker)
 for side in [-1,1]:
  box(marker,Vector3(side*0.36,0,0),Vector3(0.94,0.19,0.17),"56ffcc").rotation.z=side*0.58
 var layer=CanvasLayer.new()
 add_child(layer)
 layer.add_child(hud)
 hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 hud.draw.connect(draw_ui)
 if FileAccess.file_exists("user://best"):
  best=FileAccess.open("user://best",FileAccess.READ).get_32()
 reset()
func batch():
 var groups={}
 for b in get_children():
  if b is MeshInstance3D and b.mesh is BoxMesh:
   var key=[b.material_override,Vector2i(floori(b.position.x/64),floori(b.position.z/64))]
   if not groups.has(key):groups[key]=[]
   groups[key].append(Transform3D(Basis.from_scale(b.mesh.size),b.position))
   b.free()
 for m in groups:
  var n=MultiMeshInstance3D.new()
  var mm=MultiMesh.new()
  mm.transform_format=MultiMesh.TRANSFORM_3D
  mm.mesh=BoxMesh.new()
  mm.instance_count=groups[m].size()
  for i in range(mm.instance_count):mm.set_instance_transform(i,groups[m][i])
  n.multimesh=mm
  n.material_override=m[0]
  add_child(n)
func reset():
 car.position=Vector3(3,0,30)
 car.rotation=Vector3.ZERO
 velocity=Vector3.ZERO
 steer=0
 speed=0
 stage=0
 elapsed=0
 parked=0
 signal_dir=0
 touches.clear()
 cam.position=car.position+Vector3(0,3.3,7.6)
 cam.look_at(car.position+Vector3(0,0.6,-4))
func controls():
 var s=hud.size
 return [Rect2(34,s.y-155,108,115),Rect2(158,s.y-155,108,115),Rect2(s.x-249,s.y-222,97,182),Rect2(s.x-132,s.y-262,98,222),Rect2(s.x-124,23,94,58),Rect2(s.x-232,23,94,58),Rect2(s.x-340,23,94,58),Rect2(34,s.y-235,108,62),Rect2(158,s.y-235,108,62)]
func press(id,p):
 touches[id]=p
 var areas=controls()
 for i in range(4,9):
  if areas[i].has_point(p):
   if i==4:reset()
   if i==5:view=(view+1)%3
   if i==6:
    paint=(paint+1)%colors.size()
    for b in paints:
     b.material_override=mat(colors[paint])
     b.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
   if i>=7:
    var direction=1 if i==8 else -1
    signal_dir=0 if signal_dir==direction else direction
func _input(e):
 if e is InputEventScreenTouch:
  if e.pressed:press(e.index,e.position)
  else:touches.erase(e.index)
 if e is InputEventScreenDrag:touches[e.index]=e.position
 if e is InputEventMouseButton:
  if e.pressed:press(-1,e.position)
  else:touches.erase(-1)
 if e is InputEventMouseMotion and touches.has(-1):touches[-1]=e.position
 if e is InputEventKey and e.pressed and e.keycode==KEY_R:reset()
func amount(i):
 var a=controls()[i]
 var v=0.0
 for p in touches.values():
  if a.has_point(p):v=maxf(v,1 if i<2 else clampf((a.end.y-p.y)/a.size.y+0.12,0.12,1))
 return v
func _physics_process(dt):
 var left=maxf(amount(0),float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)))
 var right=maxf(amount(1),float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)))
 var gas=maxf(amount(3),float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
 var brake=maxf(amount(2),float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)))
 if gas+brake>0 or elapsed>0:elapsed+=dt
 var f=-car.basis.z
 speed=velocity.dot(f)
 var lateral=velocity-f*speed
 var acceleration=gas*(10 if speed<0 else 6.7)-brake*(11 if speed>0.15 else 3.8)
 speed=move_toward(speed+acceleration*dt,0,(0.32+0.0038*speed*speed+float(Input.is_key_pressed(KEY_SPACE))*15)*dt)
 speed=clampf(speed,-8,50)
 steer=move_toward(steer,(left-right)*0.58/(1+0.013*speed*speed),dt*2.35)
 car.rotate_y(speed*tan(steer)*dt/2.79)
 velocity=f*speed+lateral*exp(-dt*10)
 var next=car.position+velocity*dt
 var hit=false
 for offset in [-1.25,0,1.25]:
  var p=next+car.basis.z*offset
  if maxf(absf(p.x),absf(p.z))>163:hit=true
  for r in obstacles:
   if r.grow(1.02).has_point(Vector2(p.x,p.z)):hit=true
 if hit:
  velocity=Vector3.ZERO
  speed=0
 else:car.position=next
 for wheel in wheels:wheel.rotate_x(-speed*dt/0.355)
 for pivot in fronts:pivot.rotation.y=steer
 var blink=Time.get_ticks_msec()%900<450
 for i in range(2):lamps[i].material_override=mat("ffab19" if blink and signal_dir==2*i-1 else "ff1d12")
 var goal=targets[stage]
 marker.position=goal+Vector3.UP*(2.25+0.17*sin(elapsed*3))
 marker.rotation.y=car.rotation.y
 var delta_pos=car.position-goal
 if absf(delta_pos.x)<0.68 and absf(delta_pos.z)<1.02 and absf(car.basis.z.z)>0.978 and velocity.length()<0.23:
  parked+=dt
  if parked>=1.1:
   stage=(stage+1)%targets.size()
   flash=2.5
   parked=0
   if stage==0 and elapsed>0:
    if best==0 or elapsed*1000<best:
     best=int(elapsed*1000)
     FileAccess.open("user://best",FileAccess.WRITE).store_32(best)
    elapsed=0
 else:parked=0
 flash=maxf(0,flash-dt)
var player=AudioStreamPlayer.new()
var tone=0.0
var rpm=45.0
func motor(dt):
 if not player.is_playing():return
 var stream=player.get_stream_playback()
 var v=absf(speed)
 var gear=1+int(v/10)
 rpm=lerpf(rpm,41+v*15.0/(1+0.58*(gear-1)),1-exp(-dt*8))
 var count=stream.get_frames_available()
 var buf=PackedVector2Array()
 buf.resize(count)
 for i in range(count):
  tone=fmod(tone+TAU*rpm/22050,TAU)
  var a=(sin(tone)+0.4*sin(tone*2)+0.21*sin(tone*3)+0.09*sin(tone*6))*(0.035+0.001*v)
  buf[i]=Vector2(a,a)
 stream.push_buffer(buf)
func _process(dt):
 motor(dt)
 var far_view=view==1
 var behind=Vector3(0,5.5,10) if far_view else Vector3(0,2.95,6.65)
 var aim=Vector3(0,0.53,-3.6)
 if view==2:
  behind=Vector3(0,14,0.1)
  aim=Vector3.ZERO
 cam.position=cam.position.lerp(car.to_global(behind),1-exp(-dt*9))
 cam.look_at(car.to_global(aim),-car.basis.z if view==2 else Vector3.UP)
 hud.queue_redraw()
func panel(r,c):
 var style=StyleBoxFlat.new()
 style.bg_color=c
 style.set_corner_radius_all(16)
 hud.draw_style_box(style,r)
func txt(p,t,size,col=Color.WHITE):
 hud.draw_string(font,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,col)
func draw_ui():
 var s=hud.size
 var bg=Color("091622d9")
 panel(Rect2(30,23,310,92),bg)
 txt(Vector2(49,54),"HAFENKURVE    /    %d VON 3"%(stage+1),19,mint)
 var d=car.to_local(targets[stage])
 var direction="geradeaus" if d.z<0 else "hinter dir"
 if absf(d.x)>2:direction="links" if d.x<0 else "rechts"
 txt(Vector2(49,90),"Parken   %d m   ·   %s"%[roundi(d.length()),direction],22)
 var center=s.x/2
 panel(Rect2(center-104,s.y-105,208,78),bg)
 txt(Vector2(center-84,s.y-51),"%03d"%roundi(absf(speed)*3.6),43)
 txt(Vector2(center+8,s.y-55),("R" if speed< -0.05 else "D")+"   km/h",19,mint)
 var areas=controls()
 for i in range(areas.size()):
  var a=areas[i]
  var active=(i<4 and amount(i)>0) or (i>6 and signal_dir==2*i-15)
  panel(a,Color("177967e0") if active else bg)
  if i in [2,3]:
   var fill=amount(i)
   hud.draw_rect(Rect2(a.position+Vector2(12,14),Vector2(6,a.size.y-28)),Color("51616b"))
   hud.draw_rect(Rect2(a.position+Vector2(12,14+(1-fill)*(a.size.y-28)),Vector2(6,fill*(a.size.y-28))),mint)
  var t=["‹","›","B / R","GAS","RESET","KAM","LACK","←","→"][i]
  var sz=50 if i<2 else (29 if i>6 else 19)
  txt(a.get_center()+Vector2(-font.get_string_size(t,0,-1,sz).x/2,sz*0.34),t,sz)
 if flash>0 or d.length()<4:
  var t="Geparkt!" if flash>0 else "Gerade ausrichten und anhalten"
  panel(Rect2(center-204,125,408,52),bg)
  txt(Vector2(center-font.get_string_size(t,0,-1,22).x/2,159),t,22,mint)
 if best>0:txt(Vector2(40,143),"Bestzeit %.2f s"%(best/1000.0),19)

func _exit_tree():
 player.stop()
