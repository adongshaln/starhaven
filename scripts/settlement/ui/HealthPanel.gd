extends RefCounted

## This view never settles a night. It reads the snapshot and only uses
## current sites for navigation, even when the old residence has moved.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Text=preload("res://scripts/settlement/ui/CityText.gd")
const Zone=preload("res://scripts/settlement/ui/ZonePanel.gd")

static func status(t,who:String) -> String:
	var days:int=t.city.health.sick_days(who)
	if days>0:return Text.get_text("health.sick_days_left",{"days":days})
	var night:Dictionary=t.city.health.report(who)
	if night.is_empty():return ""
	return Text.get_text("sleep."+night.quality)

static func roster(t,who:String) -> String:
	return Text.get_text("health.roster_disabled",{"student":C.name_of(who),"days":t.city.health.sick_days(who)})

static func warning(t) -> Dictionary:
	var sick:=0
	var tired:=0
	for who:String in t.staff.roster:
		if t.city.health.is_sick(who):sick+=1
		elif t.city.health.debt_of(who)>=2:tired+=1
	if sick+tired==0:return {}
	var msg:String=Text.get_text("health.sick_morning" if sick else "sleep.morning_warn",{"count":sick if sick else tired})
	return {"text":msg,"sick":sick,"tired":tired}

static func summary(h,who:String) -> void:
	var t=h.t
	var care=t.city.health
	var night:Dictionary=care.report(who)
	if night.is_empty():return
	var details:=U.row(U.box(h.body,U.BLUSH if care.is_sick(who) else U.SOFT,14,7,18),10)
	U.label(details,C.date(int(night.night))+"　"+status(t,who),16,U.INK,true,true)
	U.tag(details,Text.get_text("sleep.debt_tag",{"value":care.debt_of(who)}),U.PAPER)
	U.button(details,Text.get_text("health.btn_detail"),h.visit_ui.bind("city",{"tab":5,"who":who}),U.PAPER,96,38,14)

static func detail(h,who:String) -> void:
	var t=h.t
	var care=t.city.health
	var night:Dictionary=care.report(who)
	h.panel_page(Text.get_text("sleep.report_title"),C.name_of(who),786,564)
	if night.is_empty():
		h.paragraph(Text.get_text("sleep.first_night"))
	else:
		var zone:String=night.zone if night.zone in Zone.ZONES else "home"
		var args:={"student":C.name_of(who),"zone":Zone.zone_name_static(zone),"days":care.sick_days(who)}
		var top:=U.row(U.box(h.body,U.BLUSH if care.is_sick(who) else U.MINT,17,11,22),12)
		h.portraits.add_card(top,who,73)
		var body:=U.col(top,6,true)
		var head:=U.row(body,8)
		U.label(head,C.date(int(night.night))+"　"+Text.get_text("sleep."+night.quality),17,U.INK,true,true)
		U.tag(head,Text.get_text("sleep.score_label",{"value":night.score}),U.PAPER)
		U.tag(head,Text.get_text("sleep.debt_tag",{"value":care.debt_of(who)}),U.PAPER)
		U.wrap(body,Text.get_text("health.remaining_days",args) if care.is_sick(who) else Text.get_text("sleep."+night.quality+"_desc"),15)
		var effects:=PackedStringArray(["住宿 %d"%night.base])
		for entry in [["comfort_bonus","舒适"],["noise_penalty","噪音"],["winter_penalty","冬季"],["livable_bonus","宜居"],["bathhouse_bonus","汤屋"]]:
			var amount:=int(night.get(entry[0],0))
			if amount!=0:effects.append(entry[1]+" "+Zone.signed(amount))
		h.paragraph("　·　".join(effects))
		for cause:Dictionary in night.causes:
			var tip:=Text.get_text("health.cause_"+str(cause.key),args)
			if tip!="":h.paragraph(tip)
		if night.bathhouse:h.paragraph(Text.get_text("health.bathhouse_visited",args))
		if night.infirmary:h.paragraph(Text.get_text("health.infirmary_active",args))
		if t.city.founded_day>0 and night.zone in Zone.ZONES:
			U.button(h.body,args.zone+"　·　"+Text.get_text("zone.panel_title"),h.visit_ui.bind("city",{"tab":4,"zone":zone}),U.SOFT,0,39,15)
		if night.missed_meal and t.active("kitchen"):
			U.button(h.body,Text.get_text("health.btn_kitchen"),h.visit_ui.bind("kitchen"),U.MINT,0,39,15)
	h.footer(Text.get_text("health.btn_staff"),h.visit_ui.bind("staff"),U.SOFT)
	h.footer(Text.get_text("health.btn_assign"),h.visit_ui.bind("city",{"tab":2,"who":who}),U.SOFT)
	h.footer(Text.get_text("health.btn_build_home"),h.visit_ui.bind("city",{"tab":1,"kind":"cottage","zone":"home"}))
