extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Planning=preload("res://scripts/settlement/ui/Planning.gd")
const KEYS:=["city","farmland","build","projects","decor","property","remove","north","lot","module","stored","leveling","blueprint","outline"]
const TIERS:=[["kitchen","well","glasshouse","mill","barn","hall"],
	["smeltery","mine_station","shed","compost","oven","fruit_house"],
	["pier","dorm","hub","observatory","market_hall"]]
const FEATURES:={
	"market_hall":["河湾集市","market"],
	"fruit_house":["果品加工","preserves"],"well":["供水与喷头","irrigation"],"kitchen":["准备晚餐","kitchen"],"glasshouse":["照料温室","field"],
	"hall":["议事与节庆","calendar"],"mill":["安排磨面","staff"],"barn":["查看收成","altar"],
	"shed":["驾照与机耕","academy"],"pier":["前往码头","sea"],"oven":["安排烘焙","staff"],
	"smeltery":["冶炼与工具","mines"],"mine_station":["查看矿道","mines"],"dorm":["邀请新同学","pupils"],
	"observatory":["天气预报","calendar"],"hub":["补给线路","sea"],"compost":["加工库存","altar"],
}
const EXPLANATIONS:={
	"soil":"田框可以移走。前作和肥力留在原来这块土地。",
	"meadow":"建谷仓后才会开放。提前移走后，原位可以另作规划。",
	"bridge":"连接到东岸的木桥，移动或拆除后可以在建设簿重新放回。",
	"lantern":"天色变暗时自动点亮，灯光会和灯座一起搬走。",
	"sign":"把路牌放到新岔口。",
	"tile":"每片石板都可以独立收纳。",
	"fence":"一格田边的木栅栏，旋转后可以沿另一边延伸。"
}
var city:=preload("res://scripts/settlement/ui/CivicPages.gd").new()
var atlas:=preload("res://scripts/settlement/ui/NorthBook.gd").new()
var register:=preload("res://scripts/settlement/ui/LandRegister.gd").new()
var yard:=preload("res://scripts/settlement/ui/Farmyard.gd").new()
var catalogue:=preload("res://scripts/settlement/ui/BuildingShelf.gd").new()
var h:Desk
var t:Town

func render(desk,key:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	match key:
		"city":city.render(h,args,_begin)
		"farmland":yard.open(h,args,_begin)
		"build":build(args)
		"blueprint":blueprint(args)
		"stored","outline":register.setup(h,key=="stored",args,_nav,_begin,_show,_edit,_garden_mode)
		"projects":projects(args)
		"property":property(args)
		"remove":remove(args)
		"north":atlas.open(h,args)
		"lot":atlas.lot(h,args)
		"module":extend_module(args)
		"decor":decorate()

func _nav(which:int) -> void:
	for i in 5:
		h.tab(["建造","施工 %d"%t.projects.size(),"田园装饰","地块整理","收纳 %d"%t.layout.stored.size()][i],
			h.visit_ui.bind(["build","projects","decor","outline","stored"][i],{},false),i==which)

func _budget() -> String:
	return "%d 点　·　木料 %d　·　石料 %d"%[t.points,t.items.wood,t.items.stone]

func _cost(info:Dictionary) -> String:
	return C.pretty(C.cost(info))+("　·　%d 人班"%info.work if info.work>0 else "　·　立即完成")

func _begin(command:String,id:String,where:Dictionary) -> void:
	if t.eligible_teacher()!="":h.toast(t.eligible_teacher());return
	h._controller=Planning.new()
	h._controller.enter(h,command,id,where)

func _show(id:String) -> void:
	h.close()
	h.place_area(h.land.content_zone(id),id)

func build(args:Dictionary) -> void:
	var focus:String=args.get("focus","")
	if focus in C.STATIONS:
		h.visit_ui("districts",{"id":focus},false)
		return
	var tab:=clampi(int(args.get("tab",0)),0,TIERS.size()-1)
	for i in TIERS.size():
		if focus in TIERS[i]:tab=i
	catalogue.open(h,TIERS[tab],tab,focus,_begin,_edit)

func blueprint(args:Dictionary) -> void:
	var id:String=args.id
	if id in C.STATIONS:
		h.visit_ui("districts",{"id":id},false)
		return
	var spec:Dictionary=C.PROJECTS[id]
	var need:=t.requirement(id)
	var expense:=t.missing(C.cost(spec))
	var dims:=B.profile(id)
	h.panel_page(spec.name,_budget(),718,569)
	h.inline_item(h.body,_cost(spec),spec.effect,id,U.MINT,141)
	h.section("选址要求")
	h.paragraph("占地 %d × %d 格，共 %.2f 平方米。承载至少 %d 级，允许高差 %d 厘米。"%[dims.w,dims.h,dims.w*dims.h*.25,dims.grade,dims.rise])
	var notes:String={"mill":"风叶前方要留出完整的转动空间。","well":"井心四格都要对准地下含水层，图上以浅蓝色标出。","pier":"码头入口靠岸，前端四排必须伸入水面。","mine_station":"建在东岸矿道入口附近。"}.get(id,"门前需要一条可通行的小路。")
	h.paragraph(notes)
	h.section("立项检查")
	h.paragraph(need if need!="" else (expense if expense!="" else "已经满足条件。选好位置后支出材料和点数。"),U.DANGER if need!="" or expense!="" else U.IRIS)
	if t.active(id):
		h.footer("管理设施",h.visit_ui.bind("property",{"id":id}))
		return
	h.footer("看施工队列",h.visit_ui.bind("projects"),U.SOFT)
	h.footer("查看预计占地",_begin.bind("build",id,t.layout.candidate(id))).disabled=need!=""

func projects(args:Dictionary) -> void:
	h.panel_page("施工队列",_budget(),809,607)
	_nav(1)
	h.paragraph("每位同学每班完成一份工时。立项已扣材料，开工前撤销可全额退还。")
	var ids:=t.projects.keys()
	if args.get("focus","") in ids:
		ids.erase(args.focus)
		ids.push_front(args.focus)
	for id:String in ids:
		var p:Dictionary=t.projects[id]
		var plan:=t.staff.construction_plan(t,id)
		var label:="完工 %d / %d 人班　·　在建 %d　·　预排 %d　·　"%[p.work-p.remaining,p.work,plan.active,plan.pending]+Town.School.construction_status(t,plan)
		var icon:String=id if id in C.PROJECTS else ({"lot":"stump","base":"rock","road":"tile0"}.get(p.kind,"foundation"))
		if p.get("at",{}).get("kind","") in C.BLOCKS:icon=p.at.kind
		var line:=h.inline_item(h.body,p.name,label,icon,U.SOFT,66)
		if p.remaining>=p.work and p.held==0:U.button(line,"撤销",_cancel.bind(id),U.PAPER,68)
		U.button(line,"排施工班" if plan.open>0 else "查看班表",h.visit_ui.bind("staff",{"job":"construct","target":id}),U.IRIS if plan.open>0 else U.MINT,102)
	if ids.is_empty():h.inline_item(h.body,"目前没有正在施工的工程","图纸或荒地选好位置后，会在这里列出需要的班次。","foundation",U.MINT,91)
	h.footer("挑选图纸",h.visit_ui.bind("build"),U.SOFT)
	h.footer("安排班表",h.visit_ui.bind("staff"))

func _cancel(id:String) -> void:
	if h.handle(t.cancel_project(id)):h.redraw()

func _edit() -> void:
	h.river.lens.stop()
	h.action_kind="edit"
	h.close()
	h.toast("点设施整理，点空地建田　·　按 1 返回耕作")

func _pic(kind:String) -> String:
	return "tile0" if kind=="tile" else kind

func _garden_mode(kind:="tile") -> void:
	if t.eligible_teacher()!="":h.toast(t.eligible_teacher());return
	if h.land.zone not in ["home","north"]:h.place_area("home")
	h._controller=preload("res://scripts/settlement/ui/Landscape.gd").new()
	h._controller.enter(h,kind)

func decorate() -> void:
	h.panel_page("田园装饰",_budget(),789,642)
	_nav(2)
	h.paragraph("点击装饰开始布置。在工具里选「整地」可以重新摆放，也可以把田框改成花园。")
	var beds:=h.inline_item(h.body,"建造农田","泥地可以直接圈田。铺装和岩基要使用预制田框，每畦填六份泥土。","ui_cropland",U.MINT,62)
	U.button(beds,"建造农田",h.visit_ui.bind("farmland"),U.TIDE,111)
	var props:=[]
	for kind in C.DECOR:
		if kind=="six_paths" and not t.districts.all_done():continue
		if kind=="island_light" and "shapes" not in t.tasks.council.stamps:continue
		if kind in t.tasks.news.PROGRAMS and not kind in t.tasks.news.known:continue
		if kind in t.fairs.REWARDS or kind=="four_winds":
			if not t.fairs.honors.has(kind):continue
		if h.here.args.get("focus","")==kind:props.push_front(kind)
		else:props.append(kind)
	if not t.active("bridge") and not "bridge" in t.layout.stored:props.append("bridge")
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	h.body.add_child(grid)
	for id:String in props:
		var cost:=int(C.DECOR.get(id,0))
		var label:="%d 点"%cost if cost else "免费"
		if id=="island_light":label+="　"+("已启用" if t.amenity(id) else "联岛图纸")
		if id in t.tasks.news.PROGRAMS:label+="　"+("已启用" if t.amenity(id) else "周工程")
		var line:=h.inline_item(grid,C.name_of(id),label,_pic(id),U.SOFT,60)
		U.grow(line.get_parent())
		U.button(line,"放置",_place_new.bind(id),U.IRIS,72)
	h.footer("选已有设施整理",_edit,U.SOFT)
	h.footer("打开收纳",h.visit_ui.bind("stored"),U.SOFT)
	h.footer("批量布置",_garden_mode)

func _place_new(id:String) -> void:
	var origin:Vector3=h.land._target
	var p:=B.cell(origin)
	var where:=B.make(id,h.land.zone if h.land.zone in ["home","north"] else "home",p)
	if id=="bridge":where=B.recommended("bridge")
	_begin("add","",where)

func property(args:Dictionary) -> void:
	var id:String=args.id
	if id not in t.layout.pieces:
		h.close()
		return
	var piece:Dictionary=t.layout.pieces[id]
	var kind:String=piece.kind
	var service:=kind in C.PROJECTS and t.active(id)
	var spec:Dictionary=C.PROJECTS.get(kind,{})
	var dims:=B.shape(kind,piece.turn)
	var bare:bool=piece.get("earth",false)
	h.panel_page("露地田畦" if bare else C.name_of(kind),"北原" if piece.zone=="north" else "河湾",702,535)
	var desc:String=spec.get("effect",EXPLANATIONS.get(kind,"可以重新放置、收纳，或拆除。"))
	if kind in C.BLOCKS:desc=city.effect(kind)
	var size:="占地 %d × %d 格   ·   %.2f 平方米"%[dims.x,dims.y,dims.x*dims.y*.25]
	if bare:desc="露地沿外圈设栏，搬到铺装或岩基上会改用预制田框，需要六份泥土。"
	h.inline_item(h.body,size,desc,"field_dry" if bare else _pic(kind),U.MINT,108)
	if id=="altar":
		h.paragraph("镇心的祭坛固定在原地。周围的田框与设施都可以重新布置。")
		h.footer("献祭",h.visit_ui.bind("altar"))
		return
	var actions:=U.row(h.body)
	if kind in C.BLOCKS:
		if id in t.projects:U.grow(U.button(actions,"查看工程",h.visit_ui.bind("projects",{"focus":id}),U.IRIS))
		elif not C.BLOCKS[kind].has("beds") and not C.BLOCKS[kind].has("seats"):
			U.grow(U.button(actions,"设施管理",h.visit_ui.bind("city",{"tab":3}),U.MINT))
			if t.city.founded_day>0:U.grow(U.button(actions,"区域环境",h.visit_ui.bind("city",{"tab":4,"zone":piece.zone}),U.SOFT))
		else:
			var p:=t.city.plan(t)
			var data:Dictionary=p.homes.get(id,p.venues.get(id,{}))
			var names:=PackedStringArray()
			for who:String in data.people:names.append(C.name_of(who))
			U.grow(U.button(actions,"分配住房" if id in p.homes else "查看服务",h.visit_ui.bind("city",{"tab":2 if id in p.homes else 3}),U.IRIS))
			h.paragraph(("入住" if id in p.homes else "今日可接待")+" %d / %d　　"%[names.size(),data.capacity]+"、".join(names))
	elif kind in C.TREES:
		U.grow(U.button(actions,"到树下",h.visit_tree.bind(id),U.IRIS))
		U.grow(U.button(actions,"巡园簿",h.visit_ui.bind("grove"),U.MINT))
		h.paragraph("移栽保留树龄、根滴管和果实。收纳时暂停生长。拆除将失去这株果树及未采下的果实。",U.CINNAMON)
	elif kind=="island_light":
		U.grow(U.button(actions,"联岛议事",h.visit_ui.bind("council"),U.MINT))
		U.grow(U.button(actions,"轮航表",h.visit_ui.bind("council",{"tab":2}),U.IRIS))
		h.paragraph("点亮后，自动补给每班只需 1 份原粮。多座灯塔共享效果，收纳后保留已订航次。",U.IRIS)
	elif kind in t.tasks.news.PROGRAMS:
		U.grow(U.button(actions,"周工程册",h.visit_ui.bind("programs"),U.MINT))
		var quick:Dictionary={"guest_board":"tasks","grain_scale":"altar","quay_crane":"sea","tea_corner":"practicum","study_desk":"pupils","rain_barrel":"irrigation","bread_safe":"kitchen","firefly_lamp":"ledger"}
		U.grow(U.button(actions,"使用设施",h.visit_ui.bind(quick[kind],{"tab":1} if kind=="tea_corner" else {}),U.IRIS))
	elif kind in C.STATIONS and service:
		U.grow(U.button(actions,"本站实习",h.visit_ui.bind("districts",{"id":kind}),U.IRIS))
		var stamp:Dictionary=t.districts.rolls.get(kind,{})
		h.paragraph("尚未开课，落成服务生效中。" if stamp.is_empty() else "进阶服务生效中。首班由"+C.name_of(stamp.who)+"完成。",U.IRIS)
	elif kind=="six_paths":
		U.grow(U.button(actions,"回顾六站",h.visit_ui.bind("districts"),U.MINT))
	elif service and kind in FEATURES:
		var options:Dictionary={"mill":{"job":"flour"},"oven":{"job":"bread"},"glasshouse":{"group":"glass"},"compost":{"items":true}}.get(kind,{})
		U.grow(U.button(actions,FEATURES[kind][0],h.visit_ui.bind(FEATURES[kind][1],options),U.IRIS,110,42))
	elif id in C.PROJECTS:
		if id in t.projects:U.grow(U.button(actions,"查看工程",h.visit_ui.bind("projects",{"focus":id}),U.IRIS,110,42))
		else:U.grow(U.button(actions,"升级为"+C.name_of(id),h.visit_ui.bind("blueprint",{"id":id}),U.IRIS,110,42))
	elif id in t.farm.plots:
		if id!="loan":U.grow(U.button(actions,"建造农田",h.visit_ui.bind("farmland",{"group":t.farm.plots[id].group}),U.MINT))
		U.grow(U.button(actions,"查看田况",h.visit_ui.bind("field",{"id":id}),U.IRIS,110,42))
		if t.farm.plots[id].crop!="" and id!="loan":
			U.grow(U.button(actions,"撤销退耕" if id in t.pending_retire else "末收后退耕",_retire.bind(id),U.SOFT,110,42))
	if kind=="tile":
		var group:="garden" if piece.zone==B.HOME else "n"+str(B.at_lot(Vector2i(piece.x,piece.y)))
		U.grow(U.button(actions,"查看预制田框",h.visit_ui.bind("farmland",{"group":group,"at":Vector2i(piece.x-3,piece.y-2)}),U.MINT))
	if kind in ["hall","dorm","camp"] and not id in t.projects:
		U.grow(U.button(actions,"分配住房",h.visit_ui.bind("city",{"tab":2}),U.MINT))
		U.grow(U.button(actions,"放学活动室",h.visit_ui.bind("club"),U.SUN,110,42))
	if service and kind in ["barn","dorm","well","pier"]:
		var module:String={"barn":"storage","dorm":"beds","well":"intake","pier":"skiff" if not t.sea.outfitting else "cutter"}[kind]
		U.grow(U.button(actions,C.name_of(module),h.visit_ui.bind("module",{"id":module}),U.SOFT,107,42))
	if service and kind=="hall":
		U.grow(U.button(actions,"海图室",h.chart_room,U.SUN,94,42))
		U.grow(U.button(actions,"联岛议事",h.visit_ui.bind("council"),U.MINT,102,42))
	if service and kind=="shed":U.grow(U.button(actions,"车道预览",h.show_road,U.MINT,103,42))
	if kind in ["shed","smeltery"] and not t.tractor:
		U.grow(U.button(actions,"去冶炼房看农机" if kind=="shed" else "制造农机",h.visit_ui.bind("mines",{"tab":1}),U.SUN,110,42))
	if kind in t.tasks.news.PROGRAMS:h.paragraph("使用效果　"+t.tasks.news.PROGRAMS[kind][7],U.IRIS)
	h.section("地块调整")
	var reason:=t.removal_issue(id)
	var cost:=ceili(float(t.investments.get(id,{}).get("cost",0))*.1)
	h.paragraph(reason if reason!="" else ("搬迁费 %d 点，原地旋转免费。"%cost if cost>0 else "搬迁和原地转向免费。"),U.CINNAMON if reason!="" else U.MUTED)
	h.paragraph("收纳暂停服务，拆除按实际投资返还部分木石。小镇已经获得的建设值会保留。")
	h.footer("拆除",h.visit_ui.bind("remove",{"id":id,"store":false}),U.BLUSH)
	h.footer("收纳",h.visit_ui.bind("remove",{"id":id,"store":true}),U.SOFT)
	h.footer("搬迁与旋转",_begin.bind("move",id,piece)).disabled=reason!=""

func _retire(id:String) -> void:
	h.handle(t.retire(id),true)

func remove(args:Dictionary) -> void:
	var id:String=args.id
	var store:bool=args.store
	var data:Dictionary=t.layout.pieces.get(id,t.layout.stored.get(id,{}))
	if data.is_empty():h.close();return
	var label:String="收纳" if store else "拆除"
	h.panel_page(label+("露地田畦" if data.get("earth",false) else C.name_of(data.kind)),"确认改造",618,458)
	var back:=t.returns_for(id)
	var details:="已投资的建筑放回时仍需支付搬迁费。" if store else ("返还　"+C.pretty(back) if not back.is_empty() else "没有可返还的建材。")
	h.inline_item(h.body,"保留原设施" if store else "拆除后需重新建造",details,"field_dry" if data.get("earth",false) else _pic(data.kind),U.SOFT,90)
	var reason:=t.removal_issue(id,true)
	var crop:Dictionary=t.farm.plots.get(id,{})
	if not crop.is_empty() and crop.crop!="":
		h.paragraph("田里的"+C.name_of(crop.crop)+"将会清除。准备保留收成时，先返回选择末收后退耕。",U.DANGER)
		label="清除作物并"+label
	if id in t.orchard.trees:
		var amount:=int(t.orchard.trees[id].ripe)
		var memo:="收纳期间暂停生长，保留果实和滴管。" if store else "拆除会失去这株果树和已装的滴管。"
		if amount and not store:memo+=" 还有 %d 份成熟果实，可先采摘。"%amount
		h.paragraph(memo,U.IRIS if store else U.DANGER)
	if id=="well":h.paragraph("井的水量将归零。喷头会暂停，仍能从水边手工提水。",U.DANGER)
	if id=="glasshouse":h.paragraph("温室作物会停止生长，设施恢复后可以继续照料。",U.CINNAMON)
	if id=="barn":h.paragraph("超出容量的作物保存在应急箱中，自动收获会暂停。",U.CINNAMON)
	if id=="bridge":h.paragraph("两岸改用一人渡筏。同学们过河要等船，已安排的工作照常进行。",U.DANGER)
	if reason!="":h.paragraph(reason,U.DANGER)
	h.footer("再想想",h.back,U.SOFT)
	h.footer("确认"+label,_remove_one.bind(id,store),U.IRIS if store else U.DANGER).disabled=reason!=""

func _remove_one(id:String,store:bool) -> void:
	h.handle(t.remove(id,store,true),true)

func extend_module(args:Dictionary) -> void:
	var id:String=args.id
	var target:String=args.get("target","")
	var spec:Dictionary=C.MODULES[id]
	var reason:=t.module_issue(id,target)
	var cost:=t.missing(C.cost(spec))
	var icon:String={"canal":"sluice","beds":"dorm","intake":"well","storage":"barn","skiff":"boat","cutter":"boat","outpost":"outpost"}[id]
	h.panel_page(spec.name,_budget(),647,434)
	h.inline_item(h.body,_cost(spec),spec.effect,icon,U.MINT,102)
	if id=="canal":h.section("接入 "+F.region_name(target))
	if id=="outpost":h.section("位于 "+str(t.sea.islands.get(target,{}).get("name","外岛")))
	h.paragraph(reason if reason!="" else (cost if cost!="" else "确认后派同学在班表中选择施工。"))
	h.footer("返回",h.back,U.SOFT)
	h.footer("登记工程",_module.bind(id,target)).disabled=reason!="" or cost!=""

func _module(id:String,target:String) -> void:
	if h.handle(t.expand(id,target),true):h.visit_ui("projects")
