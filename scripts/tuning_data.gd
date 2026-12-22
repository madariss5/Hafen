class_name TuningData
extends RefCounted

# Stock values and bounded upgrades. The existing per-car tune dictionary stays
# backward compatible: older paint, rim, engine and suspension values survive.
const DEFAULTS := {
	"engine":0,"turbo":0,"brakes":0,"suspension":0,"rim":0,"spoiler":0,"kit":0,"vinyl":0,
	"front":0,"rear":0,"skirts":0,"fenders":0,"exhaust_tip":0,
	"canards":0,"tow_hook":0,"plate":0,"underglow":0,"headlights":0,
	"camber_front":0,"camber_rear":0,"antiroll":0,"damping":0,"spring_bias":0,"steer_lock":0,"throttle_map":0,"differential":0,"aero_balance":0,
	"wheel_style":0,"rim_diameter":0,"tire_width":0,"caliper":0,"ride":0,"finish":0,
	"paint":"c43b2b","painted":false,"stripe_color":0,"tint":0,
	"fine_final":10,"fine_brake_balance":10,"fine_brake_pressure":10,"fine_spring_front":10,"fine_spring_rear":10,"fine_rebound":10,"fine_bump":10,"fine_antiroll":10,"fine_steering":10,"fine_aero":10,"fine_gear_1":10,"fine_gear_2":10,"fine_gear_3":10,"fine_gear_4":10,"fine_gear_5":10,"fine_gear_6":10,"fine_gear_7":10,"fine_gear_8":10,
	"swap":0,"intake":0,"ecu":0,"fuel":0,"exhaust":0,"tires":0,"gearbox":0,"ratio":0,"weight":0,"drive":0
}
const LIMITS := {
	"engine":3,"turbo":3,"brakes":3,"suspension":3,"rim":7,"spoiler":3,"kit":2,"vinyl":3,
	"front":3,"rear":3,"skirts":3,"fenders":2,"exhaust_tip":3,
	"canards":3,"tow_hook":3,"plate":3,"underglow":5,"headlights":2,
	"camber_front":4,"camber_rear":4,"antiroll":3,"damping":3,"spring_bias":2,"steer_lock":3,"throttle_map":2,"differential":3,"aero_balance":3,
	"wheel_style":9,"rim_diameter":3,"tire_width":3,"caliper":5,"ride":3,"finish":3,
	"fine_final":20,"fine_brake_balance":20,"fine_brake_pressure":20,"fine_spring_front":20,"fine_spring_rear":20,"fine_rebound":20,"fine_bump":20,"fine_antiroll":20,"fine_steering":20,"fine_aero":20,"fine_gear_1":20,"fine_gear_2":20,"fine_gear_3":20,"fine_gear_4":20,"fine_gear_5":20,"fine_gear_6":20,"fine_gear_7":20,"fine_gear_8":20,
	"stripe_color":5,"tint":3,"swap":5,"intake":3,"ecu":3,"fuel":3,"exhaust":3,"tires":3,
	"gearbox":3,"ratio":3,"weight":3,"drive":3
}
const RIM_COLORS := ["c5c6c7","20242a","b19a67","747e89","e8e4de","805742","1c3e58","bf4430"]
const CALIPER_COLORS := ["a7adb3","b42125","f2bd30","297abb","21262c","cbd1d7"]
const STRIPE_COLORS := ["1b1e22","f4f3ed","cb342f","1d579d","d7b446","5e6267"]
const PAINT_COLORS := ["e8e4dc","1b1d22","515964","233c56","185883","198b83","345f42","c43b2b","8a202f","d4a017","a64a1a","715681","c7a6a0","9daeb4","b59370","373b40"]
const SWAPS := ["Serie","2.0 Turbo I4","3.0 Turbo I6","3.8 Bi-Turbo V6","5.0 V8","6.2 V8 Kompressor"]
const SOUND := ["","i4t","i6","v6","v8","v8"]
const SWAP_POWER := [1.0,0.84,1.08,1.19,1.24,1.43]
const STAGES := ["Serie","Sport","Club","Track"]
const SECTIONS := ["Karosserie","Räder","Lack & Folie","Motor","Fahrwerk","Antrieb","Feinsetup","Garage"]
const FINE_ROWS := [
	["fine_final","Achsübersetzung",0.02],
	["fine_brake_balance","Bremsbalance vorn",1],
	["fine_brake_pressure","Bremskraft",0.02],
	["fine_spring_front","Federhärte vorn",0.02],
	["fine_spring_rear","Federhärte hinten",0.02],
	["fine_rebound","Zugstufe",0.025],
	["fine_bump","Druckstufe",0.025],
	["fine_antiroll","Wankstabilität",0.025],
	["fine_steering","Lenkeinschlag",0.4],
	["fine_aero","Abtriebsfaktor",0.025],
	["fine_gear_1","Gang 1",0.012],
	["fine_gear_2","Gang 2",0.012],
	["fine_gear_3","Gang 3",0.012],
	["fine_gear_4","Gang 4",0.012],
	["fine_gear_5","Gang 5",0.012],
	["fine_gear_6","Gang 6",0.012],
	["fine_gear_7","Gang 7",0.012],
	["fine_gear_8","Gang 8",0.012]
]
const FINE_PRESETS := {
	"Straße":{},
	"Rundkurs":{"fine_final":14,"fine_brake_balance":13,"fine_brake_pressure":15,"fine_spring_front":15,"fine_spring_rear":14,"fine_rebound":14,"fine_bump":13,"fine_antiroll":15,"fine_aero":15},
	"Drift":{"fine_final":15,"fine_brake_balance":8,"fine_brake_pressure":12,"fine_spring_front":12,"fine_spring_rear":15,"fine_steering":20,"fine_antiroll":12,"fine_aero":5}
}

const ROWS := {
	"Karosserie":[
		["kit","Modellpaket · Front, Seite, Heck",["Einzelteile","Street","Club"]],
		["front","Frontsplitter",["Serie","Street","Sport","Track"]],
		["rear","Heckdiffusor",["Serie","Street","Sport","Track"]],
		["skirts","Seitenschweller",["Serie","Street","Sport","Track"]],
		["fenders","Kotflügel-Aufsätze",["Serie","Sport","Wide"]],
		["spoiler","Zusatz-Heckflügel",["Serie","Ducktail","GT","Track"]],
		["exhaust_tip","Endrohr-Blenden",["Serie","Doppel rund","Titan","Vier rund"]],
		["canards","Luftleitflügel",["Keine","Street","Sport","Doppelflügel"]],
		["tow_hook","Abschleppöse",["Keine","Rot","Gelb","Titan"]],
		["plate","Kennzeichen",["Original","HH · 081","HK · 204","HAFEN"]]],
	"Räder":[
		["wheel_style","Felgenmodell",["Original","5-Speiche","10-Speiche","6-Speiche","Y-Speiche","Mehrspeiche","Mesh 20","Doppel-6","Turbine 15","Classic 8"]],
		["rim","Felgenfinish",["Silber / Serie","Schwarz","Bronze","Titan","Weiß","Kupfer","Blau","Rot"]],
		["rim_diameter","Felgendurchmesser",["Serie","Groß","Sport","Track"]],
		["tire_width","Reifenbreite",["Serie","105 %","110 %","115 %"]],
		["caliper","Bremssattel",["Silber","Rot","Gelb","Blau","Schwarz","Weiß"]],
		["camber_front","Sturz vorn (Optik)",["Serie","-1,4°","-2,8°","-4,1°","-5,5°"]],
		["camber_rear","Sturz hinten (Optik)",["Serie","-1,4°","-2,8°","-4,1°","-5,5°"]]],
	"Lack & Folie":[
		["finish","Lack-Finish",["Glanz","Metallic","Seidenmatt","Matt"]],
		["vinyl","Rennfolierung",["Keine","Doppelstreifen","Versatzstreifen","Mittelstreifen"]],
		["stripe_color","Folienfarbe",["Schwarz","Weiß","Rot","Blau","Gold","Grau"]],
		["tint","Scheibentönung",["Serie","Leicht","Mittel","Dunkel"]],
		["headlights","Lichtfarbe",["Warmweiß","Neutralweiß","Kaltweiß"]],
		["underglow","Unterbodenlicht",["Aus","Türkis","Blau","Rot","Violett","Weiß"]]],
	"Motor":[
		["swap","Motorumbau",SWAPS],["engine","Motor intern",STAGES],["turbo","Aufladung",STAGES],
		["intake","Ansaugung",STAGES],["ecu","Steuergerät",STAGES],["fuel","Kraftstoffsystem",STAGES],["exhaust","Abgasanlage",STAGES],["throttle_map","Gaspedalkennlinie",["Normal","Dosierbar","Sport"]]],
	"Fahrwerk":[
		["ride","Bodenfreiheit",["Serie","Tief (-25 mm)","Hoch (+30 mm)","Sehr hoch (+60 mm)"]],
		["suspension","Federung",STAGES],["brakes","Bremsanlage",STAGES],["tires","Reifenmischung",["Straße","Sport","Semi-Slick","Track"]],
		["weight","Gewicht",["Serie","-4 %","-8 %","-12 %"]],
		["antiroll","Stabilisatoren",["Serie","Sport","Track","Komfort"]],
		["damping","Dämpfer",["Serie","Sport","Track","Komfort"]],
		["spring_bias","Federbalance",["Neutral","Vorn härter","Hinten härter"]],
		["steer_lock","Lenkwinkel",["Serie","+4°","+9°","+13°"]],
		["aero_balance","Abtrieb",["Serie","Street","Sport","Track"]]],
	"Antrieb":[
		["drive","Antriebsart",["Serie","Heckantrieb","Frontantrieb","Allrad"]],
		["gearbox","Schaltgeschwindigkeit",["Serie","Sport","Schnell","Renngetriebe"]],
		["ratio","Achsübersetzung",["Serie","Kurz","Sehr kurz","Lang"]],["differential","Querstabilität",["Serie","Sport","Grip","Drift"]]]
}

static func normalize(saved:Dictionary)->Dictionary:
	var t:=DEFAULTS.duplicate(true)
	for key in saved:
		if LIMITS.has(key) and (saved[key] is int or saved[key] is float):
			t[key]=clampi(int(saved[key]),0,int(LIMITS[key]))
		elif key=="paint" and (saved[key] is String or saved[key] is Color):
			t[key]=str(saved[key]) if saved[key] is String else (saved[key] as Color).to_html(false)
		elif key=="painted" and saved[key] is bool:
			t[key]=saved[key]
	return t

static func fine_factor(t:Dictionary,key:String,step:float)->float:
	return 1.0+(float(t.get(key,10))-10.0)*step

static func fine_text(key:String,value:int,step:float)->String:
	if key=="fine_brake_balance":
		return "%d %% vorn"%[56+value-10]
	if key=="fine_steering":
		return "%+.1f°"%[(value-10)*step]
	return "%+.1f %%"%[(value-10)*step*100.0]

static func fine_preset(name:String)->Dictionary:
	var values:Dictionary={}
	for row in FINE_ROWS:
		values[row[0]]=10
	values.merge(FINE_PRESETS.get(name,{}),true)
	return values

static func fine_ratios(spec:Dictionary,t:Dictionary)->Array:
	var result:Array=spec.get("gear_ratios",[3.48,2.02,1.39,1.0,0.76]).duplicate()
	for i in range(result.size()):
		result[i]=float(result[i])*fine_factor(t,"fine_gear_"+str(i+1),0.012)
		if i>0:
			result[i]=minf(result[i],float(result[i-1])*0.96)
	return result

static func performance(spec:Dictionary,t:Dictionary)->Dictionary:
	var swap:=int(t.swap)
	var multiplier:float=SWAP_POWER[swap]*(1.0+0.08*t.engine+0.12*t.turbo+0.035*t.intake+0.05*t.ecu+0.025*t.fuel+0.035*t.exhaust)
	var mass:float=float(spec.mass)*(1.0-0.04*int(t.weight))
	var power:float=float(spec.power)*multiplier
	var friction:float=2.5+0.22*t.suspension+0.34*t.tires
	var final_ratio:float=[1.0,1.13,1.26,0.87][int(t.ratio)]
	var base_ps:float={"bmw_m4":510.0,"nissan_gtr":570.0,"audi_r8":430.0,"mazda_rx7":280.0,"bmw_m2":370.0,"mercedes_300sl":215.0}.get(spec.id,400.0)
	return {"mass":mass,"power":power,"ps":roundi(base_ps*multiplier),"brake":float(spec.brake)*(1.0+0.12*t.brakes)*fine_factor(t,"fine_brake_pressure",0.02),
		"friction":friction,"final_ratio":final_ratio*fine_factor(t,"fine_final",0.02),"shift_seconds":[0.23,0.18,0.135,0.09][int(t.gearbox)],
		"brake_balance":0.56+(float(t.fine_brake_balance)-10)*0.01,
		"rest":[0.24,0.215,0.27,0.30][int(t.ride)],"sound":str(spec.sound) if swap==0 else SOUND[swap],
		"drive":int(t.drive),"power_multiplier":multiplier}

