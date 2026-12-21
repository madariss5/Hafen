class_name Catalog
extends RefCounted

# All driveable and street vehicles are separately licensed, authored 3D models.
const CARS := [
	{"id":"bmw_m4","name":"BMW M4 Competition","path":"res://assets/vehicles/real/bmw_m4.glb","traffic":"res://assets/vehicles/real_traffic/bmw_m4.glb","premium":true,"refined":true,"real":true,"mass":1730.0,"power":5750.0,"brake":37.0,"sound":"i6","scale":1.0,"length":4.794},
	{"id":"nissan_gtr","name":"Nissan GT-R R35 (2018)","path":"res://assets/vehicles/real/nissan_gtr.glb","traffic":"res://assets/vehicles/real_traffic/nissan_gtr.glb","premium":true,"refined":true,"real":true,"mass":1760.0,"power":6200.0,"brake":39.0,"sound":"v6","scale":1.0,"length":4.71},
	{"id":"audi_r8","name":"Audi R8 V8","path":"res://assets/vehicles/real/audi_r8.glb","traffic":"res://assets/vehicles/real_traffic/audi_r8.glb","premium":true,"refined":true,"real":true,"mass":1560.0,"power":5350.0,"brake":37.0,"sound":"v8","scale":1.0,"length":4.43},
	{"id":"mazda_rx7","name":"Mazda RX-7 FD","path":"res://assets/vehicles/real/mazda_rx7.glb","traffic":"res://assets/vehicles/real_traffic/mazda_rx7.glb","premium":true,"refined":true,"real":true,"mass":1280.0,"power":4100.0,"brake":33.0,"sound":"rotary","scale":1.0,"length":4.28}
]

static func by_id(id: String) -> Dictionary:
	for car in CARS:
		if car.id == id:
			return car
	return CARS[0]
