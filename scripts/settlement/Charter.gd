extends RefCounted

## Stable IDs are shared by the simulation, story cues, UI and model library.
const STUDENTS := {
	"arisu_maid":["爱丽丝","农艺","把第一次收成写进冒险日志"],
	"hina_dress":["日奈","水利","晚饭后安静地听完一首曲子"],
	"ako_dress":["亚子","营造","把手账和屋里的便签重新分色"],
	"hoshino":["星野","料理","在河边晒着太阳睡一个午觉"],
	"shiroko_riding":["白子","航务","沿着新河道跑一趟"],
	"yuuka_pajama":["优香","机械","给大家做一本能看懂的账"],
	"noa_pajama":["诺亚","矿务","记下每一块带回来的石头"],
	"momoi_maid":["桃井","机械","设计一张只有自己能过的地图"],
	"midori_maid":["绿","农艺","留下一页四季叶脉的拓印"],
	"mika":["未花","料理","烤一份可以分给同桌的蛋糕"],
	"mari_idol":["玛丽","水利","在花架下听一会儿风"],
	"kazusa_band":["和纱","矿务","找一处回声好听的排练场"],
	"aru_dress":["阿露","营造","把门牌最上面那一颗星擦亮"],
	"kisaki":["妃咲","航务","等茶凉一点再看落日"],
}
const BASE_CREW := ["arisu_maid","hina_dress","ako_dress","hoshino"]
const ALIASES := {"ako_uniform":"ako_dress","hina_uniform":"hina_dress"}
const SKILLS := ["农艺","水利","机械","矿务","营造","料理","航务","商贸"]
const THRESHOLDS := [0,2,5,10,18,30]
const SEASONS := ["春","夏","秋","冬"]
const FESTS := ["春耕展","河灯会","百家长桌","冬夜校展"]
const WEATHER := {"sunny":"晴朗","cloudy":"薄云","rainy":"细雨","sakura":"落樱","wind":"长风","snow":"小雪"}
const CROPS := {
	"wheat":{"name":"小麦","seed":0,"price":10,"days":1,"yield":3,"in":[0,1,2,3],"type":"grain","machine":2},
	"carrot":{"name":"胡萝卜","seed":6,"price":18,"days":2,"yield":4,"in":[0,2],"type":"carrot","machine":1},
	"bean":{"name":"青豆","seed":6,"price":20,"days":2,"yield":3,"in":[0,1],"type":"legume","machine":2},
	"tomato":{"name":"番茄","seed":18,"price":22,"days":3,"yield":4,"in":[1],"type":"tomato","machine":0,"regrow":2},
	"corn":{"name":"玉米","seed":14,"price":32,"days":3,"yield":4,"in":[1,2],"type":"grain","machine":2},
	"pumpkin":{"name":"南瓜","seed":20,"price":43,"days":4,"yield":4,"in":[2],"type":"gourd","machine":1},
	"radish":{"name":"白萝卜","seed":6,"price":12,"days":1,"yield":3,"in":[3],"type":"radish","machine":1},
	"spinach":{"name":"菠菜","seed":8,"price":19,"days":2,"yield":4,"in":[3,0],"type":"leaf","machine":0},
	"potato":{"name":"马铃薯","seed":9,"price":23,"days":2,"yield":3,"in":[0],"type":"root","machine":1,"light_soil":true,"first_day":4,
		"trait":"向阳台地有品质加成。可以机播，但要手收。"},
	"blueberry":{"name":"蓝莓","seed":20,"price":26,"days":4,"yield":3,"in":[1,2],"type":"berry","machine":0,"regrow":2,"first_day":15,
		"trait":"首采后留株，符合季节时再浇水长两天可二采；不适合农机。"},
	"buckwheat":{"name":"荞麦","seed":12,"price":23,"days":2,"yield":4,"in":[2],"type":"grain","machine":2,"first_day":29,
		"trait":"适合秋季接茬，持照同学可机播机收；与小麦、玉米同属谷物。"},
	"snow_melon":{"name":"雪瓜","seed":24,"price":44,"days":5,"yield":4,"in":[3],"type":"gourd","machine":1,"first_day":43,
		"trait":"冬季露天能播，成熟较慢。可以机播，瓜熟后逐畦手收。"},
	"bok_choy":{"name":"小白菜","seed":7,"price":16,"days":1,"yield":3,"in":[0,2],"type":"leaf","machine":0,
		"trait":"一年春秋都能种，一天成熟，适合填补换季前的空畦。"},
	"snap_pea":{"name":"架豌豆","seed":16,"price":38,"days":3,"yield":3,"in":[0,1],"type":"legume","machine":0,"regrow":2,"trellis":true,"first_day":4,
		"trait":"春夏搭架，二采后养地。占一段田埂，需从另一面留通道；不可机作。"},
	"strawberry":{"name":"草莓","seed":16,"price":27,"days":3,"yield":3,"in":[0],"type":"berry","machine":0,"regrow":2,"first_day":6,
		"trait":"春季留株再收一次，不需要架子，适合贴近常走的田埂。"},
	"cucumber":{"name":"架黄瓜","seed":20,"price":45,"days":3,"yield":3,"in":[1],"type":"gourd","machine":0,"regrow":2,"trellis":true,"first_day":15,
		"trait":"夏季架作，长得比架葡萄快，第一次收完还能留株二采。"},
	"sunflower":{"name":"向日葵","seed":14,"price":30,"days":3,"yield":4,"in":[1,2],"type":"oilseed","machine":2,"first_day":15,
		"trait":"夏秋都能机播机收，轮作时与谷物不是同一组。"},
	"beet":{"name":"甜菜","seed":10,"price":24,"days":2,"yield":4,"in":[2,3],"type":"root","machine":1,"light_soil":true,"first_day":29,
		"trait":"从秋天种到冬天，向阳台地出高品质，机播后人工收。"},
	"table_grape":{"name":"架葡萄","seed":25,"price":56,"days":5,"yield":3,"in":[1,2],"type":"berry","machine":0,"regrow":3,"trellis":true,"first_day":22,
		"trait":"首熟慢、单价高的夏秋架作；留好走道，二采需要三天。"},
	"winter_leek":{"name":"冬葱","seed":8,"price":20,"days":2,"yield":4,"in":[2,3],"type":"allium","machine":2,"first_day":36,
		"trait":"秋冬跨季，成本低、可机收，适合与根菜和瓜类换茬。"},
}
# Perennial fruit shares the grade inventory and altar, but is never a
# field seed, tractor crop or staple ration.
const FRUIT:={
	"cherry":{"name":"樱桃","season":0,"nursery":3,"days":3,"yield":4,"price":31,"cost":120,"tree":"cherry_tree"},
	"peach":{"name":"蜜桃","season":1,"nursery":4,"days":3,"yield":4,"price":39,"cost":165,"tree":"peach_tree"},
	"apple":{"name":"苹果","season":2,"nursery":4,"days":3,"yield":5,"price":37,"cost":205,"tree":"apple_tree"},
	"mandarin":{"name":"蜜橘","season":3,"nursery":5,"days":4,"yield":6,"price":42,"cost":265,"tree":"mandarin_tree"}
}
const TREES:={"cherry_tree":"cherry","peach_tree":"peach","apple_tree":"apple","mandarin_tree":"mandarin"}
const GRADES := ["普通","优良","特优"]
const START_LOAM:=12
const FRAME_LOAM:=6
const SOIL_PRICE:=12
const ITEMS := {"wood":"木料","loam":"泥土","stone":"石料","coal":"煤","copper":"铜矿","iron":"铁矿","quartz":"石英",
	"bronze":"铜锭","steel":"铁锭","stalk":"秸秆","humus":"堆肥","flour":"面粉","bread":"面包","bento":"河湾便当","water":"储水","seaglass":"海玻璃",
	"cherry_jam":"红樱果酱","peach_jar":"蜜桃罐头","apple_ring":"苹果干","citrus_tea":"蜜橘露"}
# North campus follows the six types in ZONES. These are building ids, never
# extra lots, so ordinary moves, packing, access and refunds still apply.
const STATIONS:=["river_wheel","birch_retreat","sun_nursery","engine_yard","reed_basin","signal_house"]
# Repeatable neighbourhood buildings. A kind identifies the drawing, each
# placement gets an independent site id, work order and material receipt.
const BLOCKS:={
	"cottage":{"name":"花庭小屋","model":"bldg_suburban_villa","scale":.69,"cost":100,"wood":4,"stone":2,"work":1,"beds":2,"needs":"kitchen"},
	"apartments":{"name":"青瓦公寓","model":"kk_emerald_rooftop_apt","scale":.82,"cost":300,"wood":8,"stone":5,"work":2,"beds":4,"needs":"well"},
	"commons_park":{"name":"凉亭公园","model":"bldg_park_gazebo_plaza","scale":.616,"cost":110,"wood":5,"stone":2,"work":1,"seats":4,"reach":52,"mood":2,"relief":5,"activity":"stretch","needs":"kitchen"},
	"bookshop":{"name":"街角书屋","model":"bldg_bakery_bookshop","scale":.64,"cost":260,"wood":7,"stone":3,"work":2,"seats":4,"reach":76,"mood":4,"relief":3,"activity":"read","needs":"well"},
	"cafe":{"name":"甜点咖啡馆","model":"bldg_corner_dessert_cafe","scale":.65,"cost":420,"wood":8,"stone":5,"work":2,"seats":6,"reach":64,"mood":5,"relief":4,"activity":"tea","needs":"mill"},
	"bakery":{"name":"奶油蛋糕店","model":"bakery","scale":1.0,"cost":220,"wood":6,"stone":3,"work":2,"seats":4,"reach":64,"mood":5,"relief":4,"activity":"tea","needs":"kitchen","founded":true},
	"flower_shop":{"name":"四季花房","model":"flower_shop","scale":1.0,"cost":180,"wood":5,"stone":2,"work":1,"needs":"kitchen"},
	"infirmary":{"name":"保健室","model":"infirmary","scale":1.0,"cost":340,"wood":7,"stone":5,"work":2,"founded":true},
	"bathhouse":{"name":"星穗汤屋","model":"bathhouse","scale":1.0,"cost":480,"wood":9,"stone":7,"work":3,"seats":6,"reach":64,"mood":3,"relief":6,"activity":"stretch","needs":["well","mill"],"founded":true}
}
const PROJECTS := {
	"kitchen":{"name":"露天食堂","old":"fire","cost":30,"wood":0,"stone":0,"work":0,"score":10,"effect":"两份收成做饭，让同学们围桌休息。"},
	"well":{"name":"引水井","old":"spring","cost":90,"wood":4,"stone":0,"work":1,"score":12,"effect":"缩短提水路，开放北原。喷灌另需喷头。"},
	"glasshouse":{"name":"暖光温室","old":"nursery","cost":420,"wood":6,"stone":4,"work":2,"score":16,"effect":"四畦跨季种植，解锁番茄。屋内不接雨。"},
	"mill":{"name":"山风磨坊","old":"hay","cost":650,"wood":8,"stone":4,"work":2,"score":16,"effect":"每 3 麦磨一份面粉。长风天气能多做一批。"},
	"barn":{"name":"红瓦谷仓","old":"lumber","cost":780,"wood":10,"stone":6,"work":2,"score":18,"effect":"仓容 +360，开放南排三畦和南瓜。"},
	"hall":{"name":"星穗会堂","old":"camp","cost":2400,"wood":16,"stone":12,"work":4,"score":28,"effect":"敲响丰收祭的钟，开放联岛议事和学园公开课。"},
	"smeltery":{"name":"冶炼房","cost":160,"wood":4,"stone":8,"work":2,"effect":"把铜铁和煤炼成锭，打造水壶与喷头。"},
	"mine_station":{"name":"矿车站","cost":360,"wood":6,"stone":4,"steel":2,"work":2,"effect":"矿务 2 级后可前往晶洞采集石英。"},
	"shed":{"name":"农机棚","cost":360,"wood":8,"stone":4,"work":2,"effect":"开设农机课、报名考证，可以购入拖拉机。"},
	"pier":{"name":"旧码头","cost":480,"wood":12,"stone":6,"work":2,"effect":"小船在此靠岸，带一名伙伴前往近海。"},
	"oven":{"name":"烘焙炉坊","cost":320,"wood":6,"stone":4,"work":1,"effect":"把面粉烘成面包，为航行和餐会备粮。"},
	"compost":{"name":"堆肥站","cost":160,"wood":4,"stone":2,"work":1,"effect":"回收秸秆，午夜自动制成堆肥。"},
	"dorm":{"name":"合住宿舍","cost":600,"wood":12,"stone":4,"work":2,"effect":"允许多两位同学出勤，可进一步扩建。"},
	"observatory":{"name":"测候台","cost":460,"wood":4,"stone":8,"work":2,"effect":"查看三日天气，为远航预留返程时间。"},
	"market_hall":{"name":"河湾商廊","cost":860,"wood":14,"stone":8,"steel":1,"work":3,"score":8,"effect":"集市增设第四摊，风雨雪天不再减购。平日可派同学接一份装箱订单。"},
	"fruit_house":{"name":"林间果坊","cost":640,"wood":12,"stone":6,"bronze":1,"work":3,"score":6,"effect":"将果实分批封存，制作果酱、罐头、果干和橘露。解锁四道小灶菜。"},
	"river_wheel":{"name":"河湾水车坊","cost":1800,"wood":16,"stone":12,"bronze":2,"work":4,"effect":"引水井能再接 2 片支渠。实习后，各通水区清晨多供 4 畦。"},
	"birch_retreat":{"name":"白桦栖读馆","cost":2100,"wood":22,"stone":8,"work":4,"effect":"休息一班多恢复 5 精力。实习后，休息另加 2 心情、减 2 压力。"},
	"sun_nursery":{"name":"晴坡育苗所","cost":2640,"wood":16,"stone":16,"quartz":3,"work":5,"effect":"轮作新苗品质再升一档。实习后，肥力至少 2 的三、四日作物提前一天成熟。"},
	"engine_yard":{"name":"平原整备库","cost":3200,"wood":20,"stone":10,"steel":4,"work":5,"effect":"每班机收、机播节省 8 点作业费。实习后节省 12 点。驾驶人仍须持证。"},
	"reed_basin":{"name":"芦湾净水园","cost":3560,"wood":18,"stone":22,"bronze":2,"work":5,"effect":"雨天清晨多收 3 份储水。实习后，即便无雨，每个清晨也额外净出 1 份。"},
	"signal_house":{"name":"风岬信号台","cost":4200,"wood":22,"stone":24,"steel":3,"quartz":4,"work":6,"effect":"配合测候台将预报延至 4 天后。实习后，天气和经营推演可看到 6 天后。"},
	"hub":{"name":"集货站","cost":520,"wood":8,"stone":6,"work":2,"effect":"拓展库存中转，启用岛屿补给线路。"},
}
const MODULES := {
	"canal":{"name":"支渠","cost":120,"wood":4,"stone":4,"work":1,"effect":"接通一整片田的水口。初期仍要手浇。"},
	"intake":{"name":"取水口扩容","cost":400,"wood":4,"stone":8,"work":2,"effect":"再为两块北原田地提供水量。"},
	"beds":{"name":"宿舍增建","cost":600,"wood":12,"stone":4,"work":2,"effect":"出勤名额增加 2 人。"},
	"storage":{"name":"谷仓扩容","cost":780,"wood":10,"stone":6,"work":2,"effect":"扩展 360 格，不重复获得建设值。"},
	"skiff":{"name":"中海改装","cost":600,"wood":8,"stone":4,"work":2,"effect":"载货量扩大到 36，能够航向中海。"},
	"cutter":{"name":"远航改装","cost":1200,"wood":12,"stone":8,"work":3,"effect":"载货量扩大到 48，打开远海航道。"},
	"outpost":{"name":"分岛仓与栈桥","cost":700,"wood":12,"stone":8,"work":3,"effect":"解锁岛屿仓库和定期补给。"},
}
const TRANSFORM := {
	"can":{"name":"铜长嘴壶","cost":10,"bronze":1},
	"tractor":{"name":"拖拉机","cost":900},
	"spray4":{"name":"田角喷头","cost":20,"bronze":1,"steel":1},
	"spray8":{"name":"带状喷灌","cost":40,"quartz":1,"steel":1},
	"spray16":{"name":"分区阀组","cost":80,"bronze":2,"quartz":2,"steel":2},
}
const SITES := {"fire":"篝火","hay":"草料棚","nursery":"育苗架","spring":"泉池","lumber":"储木棚","camp":"双帐营地",
	"lantern":"路灯","sign":"路牌","shrub":"花圃","tile":"石板路","fence":"木栅栏","bridge":"河桥","altar":"星穗祭坛","soil":"预制田框","cropland":"泥地大田","meadow":"待垦草地","tree":"樱树","bench":"长椅","arch":"花门",
	"guest_board":"木檐留言板","tea_corner":"藤荫茶桌","rain_barrel":"檐下雨桶","quay_crane":"起货吊架",
	"grain_scale":"谷物秤台","bread_safe":"百叶餐柜","firefly_lamp":"萤火街灯","study_desk":"林间书桌",
	"rose_lattice":"迎春花篱","boat_beacon":"河畔灯船","harvest_cart":"金穗手推车","frost_globe":"雪夜水晶球","four_winds":"四时花钟","island_light":"群岛灯塔","six_paths":"六站纪念路标",
	"cherry_tree":"樱桃树","peach_tree":"蜜桃树","apple_tree":"苹果树","mandarin_tree":"蜜橘树"}
const DECOR := {"tile":1,"fence":3,"shrub":6,"sign":8,"lantern":10,"bench":14,"tree":15,"arch":30,
	"guest_board":20,"tea_corner":32,"rain_barrel":26,"quay_crane":44,"grain_scale":35,"bread_safe":26,"firefly_lamp":24,"study_desk":35,
	"rose_lattice":6,"boat_beacon":12,"harvest_cart":24,"frost_globe":18,"four_winds":60,"island_light":125,"six_paths":60}
const MINES := {
	"copper":{"name":"浅层铜脉","output":{"copper":4,"coal":1}},
	"iron":{"name":"红岩矿廊","output":{"iron":4,"coal":1}},
	"quartz":{"name":"石英晶洞","output":{"quartz":2,"iron":2,"coal":1}},
}
const ZONES := [
	["河湾","溪流直达田边，可修支渠接入喷灌","湾"],
	["白桦林","开垦完成后返 8 木","林"],
	["向阳台地","根菜和南瓜品质 +1，机耕上限 8 畦","岭"],
	["中央平原","长直田埂，适合连片机耕","原"],
	["芦苇湾","可蓄雨水，补足次日供水","泽"],
	["北风口","长风天气磨坊再多加工一批","岬"],
]
const Registry = preload("res://scripts/settlement/StudentRegistry.gd")
const BOUNDARIES := [360,480,600,720,840,960,1080,1320]

static func is_student(id: String) -> bool:
	return STUDENTS.has(id) or Registry.has_student(id)

static func student_row(id: String) -> Array:
	if STUDENTS.has(id): return STUDENTS[id]
	if Registry.has_student(id): return Registry.get_row(id)
	return [id, "农艺", "在星穗镇度过充实的每一天"]

static func student_interest(id: String) -> String:
	return str(student_row(id)[1])

static func student_dream(id: String) -> String:
	return str(student_row(id)[2])

static func name_of(id: String) -> String:
	if id=="": return "老师"
	if STUDENTS.has(id): return STUDENTS[id][0]
	if ALIASES.has(id): return name_of(ALIASES[id])
	if Registry.has_student(id): return Registry.display_name(id)
	for table in [CROPS,FRUIT,PROJECTS,MODULES,MINES,TRANSFORM,BLOCKS]:
		if table.has(id): return table[id].name
	if id.begins_with("field:"): return id.substr(6)+"开垦"
	return SITES.get(id,ITEMS.get(id,id))

static func crop_trait(id:String) -> String:
	return str(CROPS.get(id,{}).get("trait",""))

static func packaged(id:String) -> String:
	return ("parcel_" if id in CROPS else "sample_")+id

static func produce_price(key:String) -> int:
	if FRUIT.has(key):return FRUIT[key].price
	return int(CROPS.get(key,{}).get("price",0))

static func season(day: int) -> int:
	return floori((day-1)/14.0)%4

static func date(day: int) -> String:
	return "第%d年 · %s%d日" % [1+floori((day-1)/56.0),SEASONS[season(day)],(day-1)%14+1]

static func clock(minutes: float) -> String:
	return "%02d:%02d" % [floori(minutes/60)%24,int(minutes)%60]

static func pretty(bag: Dictionary, delimiter := "  ·  ") -> String:
	var parts := PackedStringArray()
	for id: String in bag:
		if id in ["cost","points"] and bag[id]!=0:
			parts.append("%d 点" % bag[id])
		elif int(bag[id])!=0:
			parts.append("%s ×%d" % [ITEMS.get(id,name_of(id)),bag[id]])
	return delimiter.join(parts)

static func cost(blueprint: Dictionary) -> Dictionary:
	var need := {}
	for id: String in blueprint:
		if (id=="cost" or ITEMS.has(id)) and int(blueprint[id])>0: need[id]=int(blueprint[id])
	return need

static func clean_int(v: Variant, fallback := 0, upper := 100000000) -> int:
	return clampi(int(v),0,upper) if (v is int or v is float) and is_finite(float(v)) else fallback

static func copy_data(v: Variant, fallback: Variant) -> Variant:
	return v.duplicate(true) if typeof(v)==typeof(fallback) else fallback.duplicate(true)

static func fail(reason: String) -> Dictionary:
	return {"ok":false,"message":reason}
