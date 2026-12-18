extends RefCounted

## The four metrics share one detail area. Inspecting another map keeps the
## original camera and selection until a specific site is chosen.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Rules=preload("res://scripts/settlement/ZoneRules.gd")
const CityText=preload("res://scripts/settlement/ui/CityText.gd")
const ZONES:=["home","north"]
const METRICS:=["happiness","comfort","raw_noise","net_pollution"]
const LABELS:={"happiness":"区域幸福","comfort":"舒适度","raw_noise":"噪音","net_pollution":"净污染"}
const SOURCE_CAP:=3
var h
var t

static func text_static(key:String,args:Dictionary,fallback:String) -> String:
	return CityText.get_text(key,args,fallback)

func text(key:String,args:Dictionary,fallback:String) -> String:
	return text_static(key,args,fallback)

static func zone_name_static(zone:String) -> String:
	return CityText.get_text("zone."+zone,{},"河湾" if zone==B.HOME else "北原")

func title_of(archetype:String) -> String:
	return CityText.get_text("zone."+archetype,{},"常规片区")

func metric_label(metric:String) -> String:
	return CityText.get_text("zone."+("noise" if metric=="raw_noise" else metric),{},LABELS.get(metric,""))

static func signed(value:int) -> String:
	return ("+%d" if value>0 else "%d")%value

## Display signed contributions in the same units as the selected result.
## Raw pollution and greenery are shown separately to make the floor at zero clear.
func rows_for(snap:Dictionary,metric:String,all:=false) -> Array:
	var rows:=[]
	for row:Dictionary in snap.sources:
		var amount:=0
		match metric:
			"happiness":amount=row.happy
			"comfort":amount=row.comfort-row.noise
			"raw_noise":amount=row.noise
			"net_pollution":amount=row.pollution-row.green
		if amount!=0:rows.append({"id":row.id,"kind":row.kind,"amount":amount})
	if snap.net_pollution>0 and metric in ["comfort","happiness"]:
		var penalty:int=snap.net_pollution if metric=="comfort" else Rules.pollution_happiness_penalty(snap.net_pollution)
		rows.append({"id":"","kind":"net_pollution","amount":-penalty})
	rows.sort_custom(func(a,b):return absi(a.amount)>absi(b.amount))
	return rows if all else rows.slice(0,SOURCE_CAP)

func explain_comfort(snap:Dictionary) -> String:
	var base:int=snap.comfort+snap.raw_noise+snap.net_pollution
	return "舒适 %d　·　设施与铺路 %d　−　噪音 %d　−　净污染 %d"%[snap.comfort,base,snap.raw_noise,snap.net_pollution]

func _summary(snap:Dictionary,metric:String) -> String:
	match metric:
		"comfort":return explain_comfort(snap)
		"happiness":
			var loss:=Rules.pollution_happiness_penalty(snap.net_pollution)
			return "区域幸福 %d　·　设施与装饰 %d　−　污染扣分 %d"%[snap.happiness,snap.happiness+loss,loss]
		"raw_noise":return text("zone.noise_hint",{},"绿化无法降噪。")
		_:
			var offset:int=snap.raw_pollution-snap.net_pollution
			return text("zone.pollution_detail",{"value":snap.raw_pollution,"count":offset},"污染 %d，抵消 %d。"%[snap.raw_pollution,offset])+"　绿意 %d"%snap.greenery_power

func overview_row(parent:Node,founded:bool) -> void:
	var line:=U.row(U.box(parent,U.SOFT,15,8,20),10)
	var summary:=U.col(line,2,true)
	U.label(summary,text("zone.panel_title",{},"区域环境"),15,U.MUTED,true)
	if not founded:
		U.wrap(summary,text("zone.locked",{},"连续三晚达标后解锁。"),14,U.CINNAMON)
		U.tag(line,text("zone.locked_tag",{},"建镇后开放"),U.PAPER,U.CINNAMON,14)
		return
	var zone:String=h.land.zone if h.land.zone in ZONES else B.HOME
	var other:String=B.NORTH if zone==B.HOME else B.HOME
	var current:=title_of(t.city.zone_snapshot(t,zone).archetype)
	var second:=title_of(t.city.zone_snapshot(t,other).archetype)
	U.wrap(summary,zone_name_static(zone)+" · "+current+"　　　"+zone_name_static(other)+" · "+second,15,U.INK)
	U.button(line,text("zone.btn_detail",{},"查看详情"),h.visit_ui.bind("city",{"tab":4,"zone":zone}),U.PAPER,108,37)

func detail(zone:String,tabs:Array) -> void:
	var snap:Dictionary=t.city.zone_snapshot(t,zone)
	var selected:String=h.here.args.get("metric","")
	var expanded:bool=h.here.args.get("expanded",false)
	h.panel_page(text("zone.panel_title",{},"区域环境"),zone_name_static(zone),864,626)
	for i in tabs.size():h.tab(tabs[i],h.visit_ui.bind("city",{"tab":i},false))
	var head:=U.row(U.box(h.body,U.CUSTARD,14,6,22),12)
	head.add_child(h.miniatures.card("hall" if zone==B.HOME else "field_cart",74,true))
	var summary:=U.col(head,5,true)
	summary.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var line:=U.row(summary,10)
	U.label(line,zone_name_static(zone)+"　·　"+title_of(snap.archetype),20,U.INK,true)
	U.tag(line,text("zone.warm_on" if snap.warm else "zone.warm_off",{},"有暖意" if snap.warm else "暂无暖意"),U.PAPER,U.CINNAMON)
	U.wrap(summary,text("zone."+snap.archetype+"_desc",{},""),14,U.CINNAMON)
	var other:String=B.NORTH if zone==B.HOME else B.HOME
	U.button(head,text("zone.btn_switch",{},"切换片区")+"　"+zone_name_static(other),h.visit_ui.bind("city",{"tab":4,"zone":other},false),U.PAPER,135,39)
	var metrics:=U.row(h.body,8)
	for metric:String in METRICS:
		var args:={"tab":4,"zone":zone,"metric":"" if metric==selected else metric}
		var caption:=metric_label(metric)+"　%d"%snap[metric]
		var btn:=U.button(metrics,caption,h.visit_ui.bind("city",args,false),U.TIDE if metric==selected else U.SOFT,0,54,16)
		btn.name="ZoneMetric_"+metric
		U.grow(btn)
	if selected in METRICS:
		_show_sources(snap,selected,expanded)
	else:
		h.section("点指标查看主要来源")
		h.paragraph(text("zone.rule_map",{},"环境按整张地图计算。"))
		h.paragraph(text("zone.rule_walk",{},"座位按步行距离分配。"))
		h.paragraph(text("zone.diminish_note",{},"同类设施的环境收益逐次降低。"))
		if snap.raw_noise>0:h.paragraph(text("zone.noise_hint",{},"绿化无法降噪。"),U.CINNAMON)
		if snap.net_pollution>0:h.paragraph(text("zone.pollution_hint",{},"补充绿意可抵消污染。"),U.TIDE)
	h.footer("镇务总览",h.visit_ui.bind("city",{},false),U.SOFT)
	h.footer(text("zone.btn_build_flower",{},"新建花房"),h.visit_ui.bind("city",{"tab":1,"kind":"flower_shop","zone":zone}))
	if t.active("kitchen"):
		h.footer(text("zone.btn_build_bakery",{},"建蛋糕店"),h.visit_ui.bind("city",{"tab":1,"kind":"bakery","zone":zone}),U.MINT)

func _show_sources(snap:Dictionary,metric:String,expanded:bool) -> void:
	var rows:=rows_for(snap,metric,true)
	var bar:=U.row(h.body,8)
	U.label(bar,text("zone.sources_title",{},"主要来源")+" · "+metric_label(metric),17,U.INK,true,true)
	if rows.size()>SOURCE_CAP:
		var label:=text("zone.btn_collapse",{},"收起余项") if expanded else text("zone.btn_expand",{},"展开余项")+"　%d"%(rows.size()-SOURCE_CAP)
		var args:={"tab":4,"zone":snap.zone,"metric":metric,"expanded":not expanded}
		U.button(bar,label,h.visit_ui.bind("city",args,false),U.SOFT,116,32,14)
	h.paragraph(_summary(snap,metric),U.CINNAMON)
	if rows.is_empty():h.paragraph("本区暂无影响这项指标的设施。")
	for i in (rows.size() if expanded else mini(SOURCE_CAP,rows.size())):
		_source_row(rows[i],metric)

func _source_row(row:Dictionary,metric:String) -> void:
	var line:=U.row(U.box(h.body,U.SOFT,13,5,16),10)
	var site:Dictionary=t.layout.pieces.get(row.id,{})
	var name:String
	if row.id=="" or site.is_empty():
		name=text("zone.road" if row.kind=="road_bonus" else "zone."+row.kind,{},"区域合计")
	else:
		line.add_child(h.miniatures.card(site.kind,35,true))
		name=t.city.label(t,row.id)
		if site.kind in ["tree","lantern","bench","shrub","arch"]:name+="　(%d, %d)"%[site.x,site.y]
	U.wrap(line,name,15,U.INK)
	var positive:bool=(row.amount>0)==(metric in ["comfort","happiness"])
	U.label(line,signed(row.amount),17,U.TIDE if positive else U.CINNAMON,true)
	if not site.is_empty():
		U.button(line,text("zone.btn_locate",{},"定位设施"),h.travel.bind(site.zone,row.id),U.PAPER,99,32,14)
