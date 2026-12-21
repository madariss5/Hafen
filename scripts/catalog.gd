class_name Catalog
extends RefCounted

# Driveable vehicles. Kenney Car Kit (CC0) and Rgsdev vehicle pack (CC0).
const CARS := [
	{"id":"harbor_gt","name":"Harbor GT","path":"res://assets/vehicles/premium/harbor_gt.glb","premium":true,"mass":1530.0,"power":5800.0,"brake":36.0,"sound":"v8","scale":1.0},
	{"id":"sedan","name":"Hafen Sedan","path":"res://assets/vehicles/kenney/sedan.glb","mass":1280.0,"power":4200.0,"brake":28.0,"sound":"i4","scale":1.0},
	{"id":"sedan_sports","name":"Sedan Sport","path":"res://assets/vehicles/kenney/sedan-sports.glb","mass":1320.0,"power":5600.0,"brake":34.0,"sound":"i4t","scale":1.0},
	{"id":"hatch","name":"Hatch Sport","path":"res://assets/vehicles/kenney/hatchback-sports.glb","mass":1180.0,"power":5100.0,"brake":32.0,"sound":"i4t","scale":1.0},
	{"id":"suv","name":"Kai SUV","path":"res://assets/vehicles/kenney/suv.glb","mass":1760.0,"power":4800.0,"brake":30.0,"sound":"v6","scale":1.0},
	{"id":"suv_lux","name":"SUV Luxus","path":"res://assets/vehicles/kenney/suv-luxury.glb","mass":1980.0,"power":5400.0,"brake":32.0,"sound":"v6","scale":1.0},
	{"id":"taxi","name":"Hafen Taxi","path":"res://assets/vehicles/kenney/taxi.glb","mass":1400.0,"power":4000.0,"brake":28.0,"sound":"i4","scale":1.0},
	{"id":"police","name":"Polizei","path":"res://assets/vehicles/kenney/police.glb","mass":1500.0,"power":5200.0,"brake":34.0,"sound":"v6","scale":1.0},
	{"id":"ambulance","name":"Rettung","path":"res://assets/vehicles/kenney/ambulance.glb","mass":2400.0,"power":4600.0,"brake":30.0,"sound":"diesel","scale":1.0},
	{"id":"fire","name":"Feuerwehr","path":"res://assets/vehicles/kenney/firetruck.glb","mass":6200.0,"power":7200.0,"brake":42.0,"sound":"diesel","scale":1.0},
	{"id":"van","name":"Transporter","path":"res://assets/vehicles/kenney/van.glb","mass":1900.0,"power":3800.0,"brake":28.0,"sound":"diesel","scale":1.0},
	{"id":"delivery","name":"Lieferwagen","path":"res://assets/vehicles/kenney/delivery.glb","mass":2100.0,"power":4000.0,"brake":28.0,"sound":"diesel","scale":1.0},
	{"id":"truck","name":"Laster","path":"res://assets/vehicles/kenney/truck.glb","mass":5400.0,"power":6800.0,"brake":40.0,"sound":"diesel","scale":1.0},
	{"id":"garbage","name":"Müllwagen","path":"res://assets/vehicles/kenney/garbage-truck.glb","mass":7000.0,"power":7000.0,"brake":42.0,"sound":"diesel","scale":1.0},
	{"id":"race","name":"Rennwagen","path":"res://assets/vehicles/kenney/race.glb","mass":980.0,"power":7200.0,"brake":40.0,"sound":"v8","scale":1.0},
	{"id":"race_f","name":"Prototyp","path":"res://assets/vehicles/kenney/race-future.glb","mass":1020.0,"power":7600.0,"brake":42.0,"sound":"v8","scale":1.0},
	{"id":"tractor","name":"Traktor","path":"res://assets/vehicles/kenney/tractor.glb","mass":3200.0,"power":3600.0,"brake":26.0,"sound":"diesel","scale":1.0},
	{"id":"kart","name":"Kart","path":"res://assets/vehicles/kenney/kart-oopi.glb","mass":180.0,"power":1800.0,"brake":16.0,"sound":"i4","scale":1.0},
	{"id":"rgs_sedan","name":"Stadtlimousine","path":"res://assets/vehicles/rgs/Sedan.fbx","mass":1360.0,"power":4400.0,"brake":28.0,"sound":"i4","scale":1.0},
	{"id":"rgs_hatch","name":"Kompakt","path":"res://assets/vehicles/rgs/Hatchback.fbx","mass":1120.0,"power":3900.0,"brake":26.0,"sound":"i4","scale":1.0},
	{"id":"rgs_sports","name":"Sportwagen","path":"res://assets/vehicles/rgs/Sports.fbx","mass":1240.0,"power":6800.0,"brake":38.0,"sound":"v8","scale":1.0},
	{"id":"rgs_roadster","name":"Roadster","path":"res://assets/vehicles/rgs/Roadster.fbx","mass":1180.0,"power":6400.0,"brake":36.0,"sound":"v6","scale":1.0},
	{"id":"rgs_muscle","name":"Muscle","path":"res://assets/vehicles/rgs/Muscle.fbx","mass":1580.0,"power":7400.0,"brake":36.0,"sound":"v8","scale":1.0},
	{"id":"rgs_muscle2","name":"Muscle GT","path":"res://assets/vehicles/rgs/Muscle_2.fbx","mass":1620.0,"power":7800.0,"brake":38.0,"sound":"v8","scale":1.0},
	{"id":"rgs_suv","name":"Gelände SUV","path":"res://assets/vehicles/rgs/SUV.fbx","mass":1880.0,"power":5000.0,"brake":30.0,"sound":"v6","scale":1.0},
	{"id":"rgs_pickup","name":"Pickup","path":"res://assets/vehicles/rgs/Pickup.fbx","mass":2100.0,"power":5200.0,"brake":32.0,"sound":"v6","scale":1.0},
	{"id":"rgs_taxi","name":"Stadttaxi","path":"res://assets/vehicles/rgs/Taxi.fbx","mass":1420.0,"power":4100.0,"brake":28.0,"sound":"i4","scale":1.0},
	{"id":"rgs_police","name":"Streifenwagen","path":"res://assets/vehicles/rgs/Police_Sedan.fbx","mass":1520.0,"power":5400.0,"brake":34.0,"sound":"v6","scale":1.0},
	{"id":"rgs_psuv","name":"Polizei SUV","path":"res://assets/vehicles/rgs/Police_SUV.fbx","mass":1960.0,"power":5600.0,"brake":34.0,"sound":"v6","scale":1.0},
	{"id":"rgs_van","name":"Kastenwagen","path":"res://assets/vehicles/rgs/Van.fbx","mass":2000.0,"power":3900.0,"brake":28.0,"sound":"diesel","scale":1.0},
	{"id":"rgs_bus","name":"Stadtbus","path":"res://assets/vehicles/rgs/Bus.fbx","mass":9800.0,"power":8200.0,"brake":48.0,"sound":"diesel","scale":1.0},
	{"id":"rgs_limo","name":"Limousine","path":"res://assets/vehicles/rgs/Limousine.fbx","mass":2300.0,"power":5000.0,"brake":32.0,"sound":"v6","scale":1.0},
	{"id":"rgs_monster","name":"Monstertruck","path":"res://assets/vehicles/rgs/Monster_Truck.fbx","mass":2800.0,"power":8000.0,"brake":36.0,"sound":"v8","scale":1.0},
	{"id":"rgs_truck","name":"Sattelzug","path":"res://assets/vehicles/rgs/Truck_with_trailer.fbx","mass":12000.0,"power":9000.0,"brake":52.0,"sound":"diesel","scale":1.0},
	{"id":"rgs_ambo","name":"Notarzt","path":"res://assets/vehicles/rgs/Ambulance.fbx","mass":2600.0,"power":4800.0,"brake":32.0,"sound":"diesel","scale":1.0},
	{"id":"rgs_fire","name":"Löschzug","path":"res://assets/vehicles/rgs/Firetruck.fbx","mass":7400.0,"power":7600.0,"brake":44.0,"sound":"diesel","scale":1.0},
	{"id":"rgs_ptruck","name":"Pritsche","path":"res://assets/vehicles/rgs/Truck.fbx","mass":4800.0,"power":6400.0,"brake":38.0,"sound":"diesel","scale":1.0},
]

static func by_id(id: String) -> Dictionary:
	for car in CARS:
		if car.id == id:
			return car
	return CARS[0]
