class_name Catalog
extends RefCounted

# All driveable and street vehicles are separately licensed, authored 3D models.
const CARS := [
	{"id":"bmw_m4","name":"BMW M4 Competition","path":"res://assets/vehicles/real/bmw_m4.glb","traffic":"res://assets/vehicles/real_traffic/bmw_m4.glb","premium":true,"refined":true,"real":true,"mass":1730.0,"power":5750.0,"brake":37.0,"sound":"i6","stock_drive":3,"rpm_limit":7200.0,"gear_ratios":[4.71,3.14,2.11,1.67,1.28,1.0,0.84,0.67],"axle_ratio":2.81,"drag":0.44,"torque_peak":3200.0,"scale":1.0,"length":4.794},
	{"id":"nissan_gtr","name":"Nissan GT-R R35 (2018)","path":"res://assets/vehicles/real/nissan_gtr.glb","traffic":"res://assets/vehicles/real_traffic/nissan_gtr.glb","premium":true,"refined":true,"real":true,"mass":1760.0,"power":6200.0,"brake":39.0,"sound":"v6","stock_drive":3,"rpm_limit":7100.0,"gear_ratios":[4.06,2.30,1.60,1.25,1.00,0.80],"axle_ratio":3.70,"drag":0.43,"torque_peak":3500.0,"scale":1.0,"length":4.71},
	{"id":"audi_r8","name":"Audi R8 V8","path":"res://assets/vehicles/real/audi_r8.glb","traffic":"res://assets/vehicles/real_traffic/audi_r8.glb","premium":true,"refined":true,"real":true,"mass":1560.0,"power":5350.0,"brake":37.0,"sound":"v8","stock_drive":3,"rpm_limit":8100.0,"gear_ratios":[3.31,2.05,1.42,1.04,0.81,0.68],"axle_ratio":3.46,"drag":0.39,"torque_peak":4700.0,"scale":1.0,"length":4.43},
	{"id":"mazda_rx7","name":"Mazda RX-7 FD","path":"res://assets/vehicles/real/mazda_rx7.glb","traffic":"res://assets/vehicles/real_traffic/mazda_rx7.glb","premium":true,"refined":true,"real":true,"mass":1280.0,"power":4100.0,"brake":33.0,"sound":"rotary","stock_drive":1,"rpm_limit":7800.0,"gear_ratios":[3.48,2.02,1.39,1.0,0.76],"axle_ratio":4.10,"drag":0.37,"torque_peak":5000.0,"scale":1.0,"length":4.28},
	{"id":"bmw_m2","name":"BMW M2 Coupé (F87)","path":"res://assets/vehicles/real/bmw_m2.glb","traffic":"res://assets/vehicles/real_traffic/bmw_m2.glb","premium":true,"refined":true,"real":true,"mass":1570.0,"power":4900.0,"brake":36.0,"sound":"i6","recording":"bmw_m4","stock_drive":1,"rpm_limit":7000.0,"gear_ratios":[4.11,2.32,1.54,1.18,1.0,0.85],"axle_ratio":3.46,"drag":0.41,"torque_peak":3300.0,"scale":1.0,"length":4.468},
	{"id":"mercedes_300sl","name":"Mercedes-Benz 300 SL","path":"res://assets/vehicles/real/mercedes_300sl.glb","traffic":"res://assets/vehicles/real_traffic/mercedes_300sl.glb","premium":true,"refined":true,"real":true,"mass":1295.0,"power":3250.0,"brake":31.0,"sound":"i6","recording":"bmw_m4","stock_drive":1,"rpm_limit":6400.0,"gear_ratios":[3.34,1.97,1.39,1.0],"axle_ratio":3.64,"drag":0.44,"torque_peak":4600.0,"scale":1.0,"length":4.52}
]

static func by_id(id: String) -> Dictionary:
	for car in CARS:
		if car.id == id:
			return car
	return CARS[0]

