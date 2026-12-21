class_name AudioBank
extends RefCounted

static var loops := {}
static func ensure() -> void:
	stream("road")

static func stream(kind: String) -> AudioStreamWAV:
	if loops.has(kind):
		return loops[kind]
	var wav:=AudioStreamWAV.new()
	var rate:=24000
	var count:=int(rate*0.15) if kind in ["click","shift"] else rate*2
	var pcm:=PackedByteArray()
	pcm.resize(count*2)
	var rng:=RandomNumberGenerator.new()
	rng.seed=83
	var hz:=float({"v8":68,"v6":54,"diesel":38,"i4t":61,"i4":48}.get(kind,50))
	var low:=0.0
	for i in range(count):
		var t:=float(i)/rate
		var phase:=TAU*hz*t+0.08*sin(TAU*2*t)
		low=lerpf(low,rng.randf_range(-1,1),0.22)
		var sample:=low*0.7
		if kind=="click":
			sample=(sin(TAU*1700*t)*0.4+sin(TAU*780*t)*0.65+low*0.4)*exp(-t*86)
		elif kind=="shift":
			sample=(low*0.7+sin(TAU*112*t)*0.22)*exp(-t*27)
		elif kind=="skid":
			var squeal:=TAU*925*t+3.1*sin(TAU*11*t)+0.4*low
			sample=(sin(squeal)*0.32+sin(1.5*squeal)*0.16+low*0.68)*(0.77+0.22*sin(TAU*7*t))
		elif kind!="road":
			var pulse:=sin(phase)+0.4*sin(2*phase+0.7)+0.26*sin(3*phase)+0.17*sin(5*phase)+0.12*sin(7*phase)
			sample=tanh((pulse+0.24*sin(phase*0.5)+low*0.21)*(0.86+0.12*sin(phase*0.25)))*0.72
		pcm.encode_s16(i*2,int(sample*32000))
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.data=pcm
	wav.loop_begin=0
	wav.loop_end=count
	wav.loop_mode=AudioStreamWAV.LOOP_DISABLED if kind in ["click","shift"] else AudioStreamWAV.LOOP_FORWARD
	loops[kind]=wav
	return wav

