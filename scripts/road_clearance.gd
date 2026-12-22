extends RefCounted
## Spatial index of *all* planned carriageways, filled before a single prop
## is placed. Tests use the same widths, not just centreline ray samples.
const CELL:=32.0
const EDGE_MARGIN:=0.22
var roads:Array[Dictionary]=[]
var segments:Array[Dictionary]=[]
var cells:Dictionary={}

func register(line:PackedVector2Array,half:float,tag:String)->void:
	roads.append({"line":line,"half":half,"tag":tag})
	for i in range(line.size()-1):
		var a:=line[i]
		var b:=line[i+1]
		if a.distance_squared_to(b)<0.000001:
			continue
		var radius:=half+EDGE_MARGIN
		var rect:=Rect2(a.min(b),a.max(b)-a.min(b)).grow(radius)
		var lo:=Vector2i((rect.position/CELL).floor())
		var hi:=Vector2i((rect.end/CELL).floor())
		var index:=segments.size()
		segments.append({"a":a,"b":b,"radius":radius})
		for x in range(lo.x,hi.x+1):
			for z in range(lo.y,hi.y+1):
				var cell:=Vector2i(x,z)
				if not cells.has(cell):
					cells[cell]=[]
				cells[cell].append(index)

# Segment vs the axis-aligned rectangle in the prop's local frame. Dilating
# that rectangle by the road half-width is conservative at corners; that is
# intentional for street furniture, leaving a little room for mirrors.
func _segment_in_rect(a:Vector2,b:Vector2,extent:Vector2)->bool:
	var d:=b-a
	var lo:=0.0
	var hi:=1.0
	for axis in range(2):
		if absf(d[axis])<0.00001:
			if absf(a[axis])>extent[axis]:
				return false
			continue
		var t0:=(-extent[axis]-a[axis])/d[axis]
		var t1:=(extent[axis]-a[axis])/d[axis]
		lo=maxf(lo,minf(t0,t1))
		hi=minf(hi,maxf(t0,t1))
		if lo>hi:
			return false
	return true

func clear(center:Vector2,size:Vector2,yaw:=0.0)->bool:
	if roads.is_empty():
		return true
	# X/Z projection of Basis(UP,yaw) rotates by -yaw in Vector2.
	var x_axis:=Vector2(cos(yaw),-sin(yaw))
	var z_axis:=Vector2(sin(yaw),cos(yaw))
	var half:=size*0.5
	var extent:=x_axis.abs()*half.x+z_axis.abs()*half.y
	var lo:=Vector2i(((center-extent)/CELL).floor())
	var hi:=Vector2i(((center+extent)/CELL).floor())
	var seen:Dictionary={}
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			for index in cells.get(Vector2i(x,z),[]):
				if seen.has(index):
					continue
				seen[index]=true
				var segment:Dictionary=segments[index]
				var a:Vector2=segment.a-center
				var b:Vector2=segment.b-center
				var local_a:=Vector2(a.dot(x_axis),a.dot(z_axis))
				var local_b:=Vector2(b.dot(x_axis),b.dot(z_axis))
				if _segment_in_rect(local_a,local_b,half+Vector2.ONE*float(segment.radius)):
					return false
	return true
