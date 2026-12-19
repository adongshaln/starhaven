extends RefCounted

## 0.22.0 H: one explainable night-rest record per student, plus the sleep-debt
## and sick-day ledger that is settled once at dawn. A captured report is JSON
## data; this object never looks at a current house or zone when settling it.

const Care=preload("res://scripts/settlement/Welfare.gd")
const C=preload("res://scripts/settlement/Charter.gd")

const QUALITY_ORDER:=["restless","light","normal","sound"]
const QUALITY_RANK:={"restless":0,"light":1,"normal":2,"sound":3}
const TIER_FLOOR:=[0,2,4,6]
const NIGHT_REST:=Vector3i(50,2,-6)
const TOTALS:={"restless":Vector3i(14,-1,-3),"light":Vector3i(33,1,-7),
	"normal":Vector3i(55,2,-8),"sound":Vector3i(66,4,-9)}
const LEGACY_HOME_REST:=Vector3i(5,0,-2)
const LEGACY_OVERFLOW:=Vector3i(-10,-3,4)
const DEBT_MOOD_PENALTY:=-3
const DEBT_SICK_LIMIT:=4
const DEBT_SICK_RISK_LIMIT:=3
const SICK_DAYS:=2
const SICK_DAYS_WITH_CARE:=1
const SICK_DAYS_MAX:=2
const FORMAT:=1
const REPORT_INT_KEYS:=["night","captured_day","level","score","base","comfort","comfort_bonus",
	"raw_noise","noise_penalty","winter_penalty","bathhouse_bonus","livable_bonus",
	"score_before_bathhouse","net_pollution","debt","sick_days","debt_before","debt_after",
	"mood_penalty","sick_threshold"]
const REPORT_BOOL_KEYS:=["settled","predicted","sick","new_sick","recovering","returned",
	"infirmary","missed_meal","double_heavy","bathhouse","livable","winter","warm","sick_checked"]
const REPORT_STRING_KEYS:=["home","zone","quality","archetype","weather"]

var latest:Dictionary={}       # who -> last captured night report
var captured:Dictionary={}     # who -> night_day already captured (per-person date guard)
var states:Dictionary={}       # who -> {debt:int, sick_days:int}
var morning_day:=0             # day whose dawn batch has already been consumed
var revision:=0                # transient invalidation stamp for CityLife.plan()
var service_probe:Callable=Callable() # tests may inject K's has_service before K lands

static func quality_for(score:int) -> String:
	if score>=6:return "sound"
	if score>=4:return "normal"
	if score>=2:return "light"
	return "restless"

static func quality_rank(quality:String) -> int:
	return int(QUALITY_RANK.get(quality,-1))

static func total_for_quality(quality:String) -> Vector3i:
	return TOTALS.get(quality,Vector3i.ZERO)

## What CityLife.recovery adds on top of School.impact("夜") = (50,2,-6).
static func recovery_for_quality(quality:String) -> Vector3i:
	if not TOTALS.has(quality):return Vector3i.ZERO
	return TOTALS[quality]-NIGHT_REST

static func debt_after(debt:int,quality:String) -> int:
	var before:=maxi(0,debt)
	match quality:
		"sound":return 0
		"normal":return maxi(0,before-1)
		"light":return before+1
		"restless":return before+2
	return before

static func recovery_day_debt(debt:int) -> int:
	return maxi(0,debt-2)

static func threshold_for(missed_meal:bool,double_heavy:bool) -> int:
	return DEBT_SICK_RISK_LIMIT if missed_meal or double_heavy else DEBT_SICK_LIMIT

static func sick_days_for(infirmary:bool) -> int:
	return SICK_DAYS_WITH_CARE if infirmary else SICK_DAYS

static func mood_penalty_for(debt:int) -> int:
	return DEBT_MOOD_PENALTY if debt>=2 else 0

static func _seed_hash(id:String) -> int:
	var h:=5381
	for byte in id.to_utf8_buffer():
		h=((h*33)^int(byte))&0x7fffffff
	return h

## A pure, repeatable roll determined only by world seed, student id and the
## night's date. No live RNG stream, reload or UI can redraw this value.
static func roll_for(world_seed:int,who:String,night_day:int) -> float:
	var rng:=RandomNumberGenerator.new()
	rng.seed=(int(world_seed)&0x7fffffff)*1000003+(int(night_day)&0xffff)*7919+_seed_hash(who)
	return rng.randf()

static func _comfort_bonus(comfort:int) -> int:
	if comfort>=15:return 2
	if comfort>=5:return 1
	if comfort>=0:return 0
	return -2

## Pure score table. `facts` uses home, level, comfort, raw_noise, sensitivity,
## warm, winter, bathhouse, livable, net_pollution and archetype. Environment
## is deliberately ignored for a student without a real address.
static func score_parts(facts:Dictionary) -> Dictionary:
	var home:=str(facts.get("home",""))
	var raw_level:=int(facts.get("level",1))
	var level:=clampi(raw_level,1,3)
	var has_zone:=bool(facts.get("has_zone",home!=""))
	var comfort:=int(facts.get("comfort",0))
	var raw_noise:=maxi(0,int(facts.get("raw_noise",0)))
	var sensitivity:=maxf(0.0,float(facts.get("sensitivity",1.0)))
	var warm:=bool(facts.get("warm",true))
	var winter:=bool(facts.get("winter",false))
	var bathhouse:=bool(facts.get("bathhouse",false))
	var livable:=bool(facts.get("livable",false))
	var net_pollution:=maxi(0,int(facts.get("net_pollution",0)))
	var archetype:=str(facts.get("archetype","neutral"))
	var missed_meal:=bool(facts.get("missed_meal",false))
	var double_heavy:=bool(facts.get("double_heavy",false))
	var base:=0
	if home=="hall":
		base=2
	elif home!="":
		base=3+level
	var comfort_bonus:=0
	var noise_penalty:=0
	var winter_penalty:=0
	var livable_bonus:=0
	if has_zone and home!="":
		comfort_bonus=_comfort_bonus(comfort)
		noise_penalty=-roundi(float(raw_noise)*sensitivity*0.5)
		winter_penalty=-2 if winter and not warm else 0
		livable_bonus=1 if livable else 0
	var before_bath:=base+comfort_bonus+noise_penalty+winter_penalty+livable_bonus
	var score:=before_bath
	var bathhouse_bonus:=0
	if bathhouse:
		score=before_bath+2
		var before_rank:=quality_rank(quality_for(before_bath))
		var wanted_rank:=mini(3,before_rank+1)
		if quality_rank(quality_for(score))<wanted_rank:
			score=TIER_FLOOR[wanted_rank]
		bathhouse_bonus=score-before_bath
	var quality:=quality_for(score)
	var causes:Array=[]
	if home=="":
		causes.append({"key":"overflow","amount":-4,"risk":false})
	elif home=="hall":
		causes.append({"key":"hall","amount":-2,"risk":false})
	if has_zone and home!="":
		if noise_penalty<0:
			causes.append({"key":"noise","amount":noise_penalty,"risk":false})
		if winter_penalty<0:
			causes.append({"key":"cold","amount":winter_penalty,"risk":false})
		if net_pollution>0:
			causes.append({"key":"pollution","amount":-net_pollution,"risk":false})
		if comfort_bonus<0 and noise_penalty>=0 and net_pollution<=0:
			causes.append({"key":"comfort","amount":comfort_bonus,"risk":false})
	if missed_meal:causes.append({"key":"hungry","amount":0,"risk":true})
	if double_heavy:causes.append({"key":"heavy","amount":0,"risk":true})
	return {"score":score,"quality":quality,"base":base,"level":level if home!="hall" and home!="" else 0,
		"comfort":comfort if has_zone and home!="" else 0,"comfort_bonus":comfort_bonus,
		"raw_noise":raw_noise if has_zone and home!="" else 0,"sensitivity":sensitivity,
		"noise_penalty":noise_penalty,"winter":winter,"warm":warm if has_zone and home!="" else true,
		"winter_penalty":winter_penalty,"bathhouse":bathhouse,"bathhouse_bonus":bathhouse_bonus,
		"livable":livable if has_zone and home!="" else false,"livable_bonus":livable_bonus,
		"score_before_bathhouse":before_bath,"net_pollution":net_pollution if has_zone and home!="" else 0,
		"archetype":archetype if has_zone and home!="" else "", "missed_meal":missed_meal,
		"double_heavy":double_heavy,"sick_threshold":threshold_for(missed_meal,double_heavy),"causes":causes}

## 0.23 growth replaces this single query point. Version 0.22 uses default
## level 1 for every formal residence (base score 4).
func home_level(t,home:String) -> int:
	if home=="" or home=="hall":return 0
	var site_Variant:Variant=t.layout.pieces.get(home,{})
	if not site_Variant is Dictionary:return 1
	var raw:Variant=site_Variant.get("level",1)
	if not (raw is int or raw is float):return 1
	return clampi(int(raw),1,3)

## 0.23 preference integration replaces only this query. Version 0.22 is 1.0.
func noise_sensitivity(_t,_who:String) -> float:
	return 1.0

## One service-query point. K owns t.has_service(zone,kind). Until that is
## merged, tests inject service_probe (zone, kind) -> bool; no second scan of
## the layout is implemented here.
func service_available(t,zone:String,kind:String) -> bool:
	if zone=="":return false
	if service_probe.is_valid():return bool(service_probe.call(zone,kind))
	if t!=null and t.has_method("has_service"):return bool(t.call("has_service",zone,kind))
	return false

func _ensure_state(who:String) -> Dictionary:
	if not states.has(who):
		states[who]={"debt":0,"sick_days":0}
	return states[who]

func _state(who:String) -> Dictionary:
	var row:Variant=states.get(who,{})
	return row if row is Dictionary else {}

func debt_of(who:String) -> int:
	return maxi(0,int(_state(who).get("debt",0)))

func sick_days(who:String) -> int:
	return clampi(int(_state(who).get("sick_days",0)),0,SICK_DAYS_MAX)

func is_sick(who:String) -> bool:
	return sick_days(who)>0

func status(who:String) -> Dictionary:
	var days:=sick_days(who)
	return {"debt":debt_of(who),"sick_days":days,"sick":days>0}

func morning_settled(day:int) -> bool:
	return morning_day==day

func _double_heavy(t,who:String,night_day:int) -> bool:
	var rows:Array=[]
	var log:Variant=t.staff.work_log
	if not log is Array:return false
	for entry:Variant in log:
		if not entry is Dictionary:continue
		var row:Dictionary=entry
		if int(row.get("day",0))!=night_day or str(row.get("who",""))!=who:continue
		if str(row.get("job",""))=="rest":continue
		rows.append(row)
	if rows.size()<2:return false
	rows.sort_custom(func(a,b):return int(a.get("half",0))<int(b.get("half",0)))
	var first:Dictionary=rows[rows.size()-2]
	var second:Dictionary=rows[rows.size()-1]
	if int(first.get("half",0))==int(second.get("half",0)):return false
	return str(first.get("kind",""))=="重" and str(second.get("kind",""))=="重" \
		and float(first.get("portion",1.0))>=.5 and float(second.get("portion",1.0))>=.5

func _missed_meal(t,who:String) -> bool:
	var missed:Variant=t.ledger.get("missed_meals",[])
	return missed is Array and who in missed

func _visited_bathhouse(visits:Variant,who:String) -> bool:
	if not visits is Dictionary:return false
	var visit:Variant=visits.get(who,{})
	if not visit is Dictionary:return false
	var attend:Variant=visit.get("attend",false)
	return str(visit.get("kind",""))=="bathhouse" and attend is bool and attend==true

func _place(t,plan:Dictionary,who:String) -> Dictionary:
	var address:Variant=plan.get("address",{})
	var home:=str(address.get(who,"")) if address is Dictionary else ""
	if home=="":return {"home":"","zone":"","level":0,"has_zone":false}
	var site:Variant=t.layout.pieces.get(home,{})
	if not site is Dictionary:return {"home":home,"zone":"","level":0,"has_zone":false}
	var zone:=str(site.get("zone",""))
	return {"home":home,"zone":zone,"level":home_level(t,home),"has_zone":zone!=""}

func _facts(t,plan:Dictionary,who:String,night_day:int,visits:Variant,zone_snap:Dictionary,infirmary:bool,assume_bathhouse:bool,missed_meal:bool,double_heavy:bool,has_zone:bool) -> Dictionary:
	var place:=_place(t,plan,who)
	var winter:=C.season(night_day)==3
	var archetype:=str(zone_snap.get("archetype",""))
	return {"home":place.home,"level":place.level,"has_zone":has_zone,
		"comfort":int(zone_snap.get("comfort",0)),"raw_noise":int(zone_snap.get("raw_noise",0)),
		"sensitivity":noise_sensitivity(t,who),"warm":bool(zone_snap.get("warm",false)),
		"winter":winter,"bathhouse":assume_bathhouse,"livable":archetype=="livable",
		"net_pollution":int(zone_snap.get("net_pollution",0)),"archetype":archetype,
		"missed_meal":missed_meal,"double_heavy":double_heavy}

## At 22:00 (after supper), freeze each land-based student's actual address,
## the night's zone snapshot and real bathhouse attendance. One zone snapshot
## is read per distinct zone for the whole batch. Repeating the same night is
## a no-op per student, so a reload or a late caller cannot replace the record.
func capture(t,plan:Dictionary,visits:Dictionary) -> Dictionary:
	var night:=int(t.day)
	var made:=0
	var skipped:=0
	var zone_snaps:Dictionary={}
	var zone_services:Dictionary={}
	for raw_who:Variant in t.staff.roster:
		var who:=str(raw_who)
		if int(captured.get(who,0))==night:
			skipped+=1
			continue
		if Care.at_sea(t,who):
			skipped+=1
			continue
		var place:=_place(t,plan,who)
		var zone:=str(place.zone)
		var snapshot:Dictionary={}
		if zone!="":
			if not zone_snaps.has(zone):zone_snaps[zone]=t.city.zone_snapshot(t,zone)
			snapshot=zone_snaps[zone] if zone_snaps[zone] is Dictionary else {}
		var infirmary:=false
		if zone!="":
			if not zone_services.has(zone):zone_services[zone]=service_available(t,zone,"infirmary")
			infirmary=bool(zone_services[zone])
		var bathhouse:=_visited_bathhouse(visits,who)
		var facts:=_facts(t,plan,who,night,visits,snapshot,infirmary,bathhouse,_missed_meal(t,who),_double_heavy(t,who,night),zone!="")
		var parts:=score_parts(facts)
		var st:=_ensure_state(who)
		var report:=parts.duplicate(true)
		report["night"]=night
		report["captured_day"]=night
		report["home"]=str(place.home)
		report["zone"]=zone
		report["weather"]=str(t.weather)
		report["debt"]=maxi(0,int(st.get("debt",0)))
		report["sick_days"]=sick_days(who)
		report["sick"]=sick_days(who)>0
		report["settled"]=false
		report["predicted"]=false
		report["new_sick"]=false
		report["recovering"]=false
		report["returned"]=false
		report["infirmary"]=infirmary
		report["debt_before"]=report.debt
		report["debt_after"]=report.debt
		report["mood_penalty"]=0
		report["sick_checked"]=false
		report["assumptions"]=[]
		latest[who]=report
		captured[who]=night
		made+=1
	return {"night":night,"captured":made,"skipped":skipped}

func _add_debt_cause(report:Dictionary) -> void:
	var causes:Variant=report.get("causes",[])
	if not causes is Array:return
	for cause:Variant in causes:
		if cause is Dictionary and str(cause.get("key",""))=="debt":return
	causes.append({"key":"debt","amount":DEBT_MOOD_PENALTY,"risk":true})

## Consume the immediately preceding night's reports once for this calendar
## day. New sickness, first-day protection, daily recovery and the once-only
## debt mood penalty all happen here. Returns only students who first entered
## sick leave this morning (in roster order).
func advance(t) -> Array:
	var day:=int(t.day)
	var made_sick:Array=[]
	if morning_day==day:return made_sick
	morning_day=day
	var night:=day-1
	var changed:=false
	for raw_who:Variant in t.staff.roster:
		var who:=str(raw_who)
		var raw_report:Variant=latest.get(who,{})
		if not raw_report is Dictionary:continue
		var report:Dictionary=raw_report
		if int(report.get("night",0))!=night or bool(report.get("settled",false)):continue
		if Care.at_sea(t,who):continue
		var st:=_ensure_state(who)
		var debt_before:=maxi(0,int(st.get("debt",0)))
		var sick_before:=clampi(int(st.get("sick_days",0)),0,SICK_DAYS_MAX)
		var quality:=str(report.get("quality","restless"))
		report["settled"]=true
		report["debt_before"]=debt_before
		report["new_sick"]=false
		report["recovering"]=false
		report["returned"]=false
		report["sick_checked"]=false
		report["mood_penalty"]=0
		if sick_before>0:
			# A full care day: do not add last night's quality debt and do not
			# re-roll sickness. The first sick morning was never decremented.
			st["sick_days"]=sick_before-1
			st["debt"]=recovery_day_debt(debt_before)
			report["recovering"]=true
			report["returned"]=int(st.sick_days)==0
		else:
			st["debt"]=debt_after(debt_before,quality)
			report["sick_checked"]=true
			var threshold:=threshold_for(bool(report.get("missed_meal",false)),bool(report.get("double_heavy",false)))
			report["sick_threshold"]=threshold
			if int(st.debt)>=threshold:
				var infirmary:=bool(report.get("infirmary",false))
				var roll:=roll_for(t.sea.world_seed,who,night)
				report["sick_roll"]=roll
				if not infirmary or roll<.5:
					st["sick_days"]=sick_days_for(infirmary)
					report["new_sick"]=true
					made_sick.append(who)
		report["debt"]=maxi(0,int(st.get("debt",0)))
		report["sick_days"]=clampi(int(st.get("sick_days",0)),0,SICK_DAYS_MAX)
		report["sick"]=int(st.sick_days)>0
		report["debt_after"]=report.debt
		report["mood_penalty"]=mood_penalty_for(int(st.debt))
		if int(report.mood_penalty)<0:_add_debt_cause(report)
		if int(st.debt)!=debt_before or int(st.sick_days)!=sick_before:changed=true
	if changed:revision+=1
	return made_sick

## Read-only copy of the latest real night's report. It includes the current
## debt and remaining sick days, which advance() updates once per morning.
func report(who:String) -> Dictionary:
	var raw:Variant=latest.get(who,{})
	if not raw is Dictionary or raw.is_empty():return {}
	var out:Dictionary=raw.duplicate(true)
	if states.has(who):
		out["debt"]=debt_of(who)
		out["sick_days"]=sick_days(who)
		out["sick"]=is_sick(who)
	return out

## Legacy compatibility path, exactly the pre-0.22 rank table. It matters
## before J hooks School.wake (so existing readers keep their old numbers)
## and for an old save that has city.last but no health snapshot.
func legacy_recovery(t,who:String,night_day:int) -> Vector3i:
	if night_day<1:return Vector3i.ZERO
	var last:Variant=t.city.last
	var rank:=0
	if last is Dictionary and int(last.get("day",0))==night_day:
		var rest:Variant=last.get("rest",{})
		rank=int(rest.get(who,0)) if rest is Dictionary else 0
	elif night_day>=int(t.day) and not Care.at_sea(t,who):
		var address:Variant=t.city.plan(t).get("address",{})
		var home:=str(address.get(who,"")) if address is Dictionary else ""
		rank=-1 if home=="" else 0 if home=="hall" else 1
	if rank==1:return LEGACY_HOME_REST
	if rank<0:return LEGACY_OVERFLOW
	return Vector3i.ZERO

## Read-only actual recovery delta when the night has a real report. Missing
## reports take the old last.rest path first, then the pure future preview.
func recovery_delta(t,who:String,night_day:int) -> Vector3i:
	if night_day<1:return Vector3i.ZERO
	if t!=null and Care.at_sea(t,who):return Vector3i.ZERO
	var raw:Variant=latest.get(who,{})
	if raw is Dictionary and not raw.is_empty() and int(raw.get("night",0))==night_day:
		var delta:=recovery_for_quality(str(raw.get("quality","")))
		delta.y+=int(raw.get("mood_penalty",0))
		return delta
	var last:Variant=t.city.last if t!=null else {}
	if last is Dictionary and int(last.get("day",0))==night_day:
		return legacy_recovery(t,who,night_day)
	if night_day>=int(t.day):
		var future:=preview(t,who,night_day)
		if future.is_empty():return Vector3i.ZERO
		return recovery_for_quality(str(future.get("quality","")))
	return Vector3i.ZERO

## Pure forecast for a current/future night. Reads current layout/zone,
## SeasonModels/date and the known forecast; assumes a served supper unless
## told otherwise, and does not write the report ledger, RNG, debt or sickness.
func preview(t,who:String,night_day:int,options:Dictionary={}) -> Dictionary:
	if t==null or night_day<int(t.day):return {}
	if Care.at_sea(t,who):return {}
	if not who in t.staff.roster:return {}
	var plan:Dictionary=t.city.plan(t)
	var place:=_place(t,plan,who)
	var zone:=str(place.zone)
	var snapshot:Dictionary={}
	if zone!="":snapshot=t.city.zone_snapshot(t,zone)
	var facts:=_facts(t,plan,who,night_day,{},snapshot,false,false,false,false,zone!="")
	var bathhouse:=false
	if options.has("bathhouse"):bathhouse=bool(options.bathhouse)
	else:
		var dest:=str(plan.get("destinations",{}).get(who,""))
		var venues:Variant=plan.get("venues",{})
		if dest!="" and venues is Dictionary and venues.has(dest):
			var venue:Variant=venues[dest]
			if venue is Dictionary:bathhouse=str(venue.get("kind",""))=="bathhouse" and bool(t.city.can_visit(t,who))
	var missed:=bool(options.get("missed_meal",false)) if options.has("missed_meal") else false
	if options.has("meal") and str(options.meal)=="missed":missed=true
	facts["bathhouse"]=bathhouse
	facts["missed_meal"]=missed
	facts["double_heavy"]=false
	var parts:=score_parts(facts)
	var st:=status(who)
	var weather:=""
	if t.has_method("forecast"):weather=str(t.call("forecast",night_day))
	var assumptions:Array=["current_layout","current_address_and_level","current_zone_environment",\
		"known_forecast","meal_assumed_missed" if missed else "meal_assumed_served",\
		"leisure_assignment_held" if bathhouse else "no_bathhouse_assumed"]
	var result:=parts.duplicate(true)
	result["night"]=night_day
	result["captured_day"]=night_day
	result["home"]=str(place.home)
	result["zone"]=zone
	result["weather"]=weather
	result["debt"]=int(st.debt)
	result["sick_days"]=int(st.sick_days)
	result["sick"]=bool(st.sick)
	result["settled"]=false
	result["predicted"]=true
	result["new_sick"]=false
	result["recovering"]=false
	result["returned"]=false
	result["infirmary"]=false
	result["debt_before"]=int(st.debt)
	result["debt_after"]=int(st.debt)
	result["mood_penalty"]=0
	result["sick_checked"]=false
	result["assumptions"]=assumptions
	return result

static func _normalize_causes(raw:Variant) -> Array:
	var out:Array=[]
	if not raw is Array:return out
	for row:Variant in raw:
		if not row is Dictionary or not row.get("key") is String:continue
		out.append({"key":str(row.key),"amount":int(row.get("amount",0)),"risk":bool(row.get("risk",false))})
	return out

func _normalize_report(raw:Variant) -> Dictionary:
	if not raw is Dictionary:return {}
	if not raw.has("night") or not raw.get("quality") is String:return {}
	if not TOTALS.has(str(raw.quality)) or not raw.has("score"):return {}
	var report:Dictionary={}
	for key:String in REPORT_INT_KEYS:report[key]=int(raw.get(key,0))
	for key:String in REPORT_BOOL_KEYS:report[key]=bool(raw.get(key,false))
	for key:String in REPORT_STRING_KEYS:report[key]=str(raw.get(key,""))
	report["home"]=str(raw.get("home",""))
	report["sensitivity"]=float(raw.get("sensitivity",1.0))
	report["level"]=clampi(int(report.level),0,3)
	report["sick_days"]=clampi(int(report.sick_days),0,SICK_DAYS_MAX)
	report["debt"]=maxi(0,int(report.debt))
	report["debt_before"]=maxi(0,int(report.debt_before))
	report["debt_after"]=maxi(0,int(report.debt_after))
	report["sick_threshold"]=clampi(int(report.sick_threshold),3,4)
	report["causes"]=_normalize_causes(raw.get("causes",[]))
	if raw.has("sick_roll") and (raw.sick_roll is float or raw.sick_roll is int) and is_finite(float(raw.sick_roll)):
		report["sick_roll"]=clampf(float(raw.sick_roll),0.0,1.0)
	var assumptions:Array=[]
	if raw.get("assumptions",[]) is Array:
		for item:Variant in raw.assumptions:
			if item is String:assumptions.append(str(item))
	report["assumptions"]=assumptions
	return report

func save() -> Dictionary:
	return {"version":FORMAT,"morning_day":morning_day,"latest":latest.duplicate(true),
		"captured":captured.duplicate(true),"states":states.duplicate(true)}

func restore(data:Variant) -> void:
	latest.clear()
	captured.clear()
	states.clear()
	morning_day=0
	revision=0
	if not data is Dictionary:return
	morning_day=maxi(0,int(data.get("morning_day",0)))
	var raw_states:Variant=data.get("states",{})
	if raw_states is Dictionary:
		for raw_who:Variant in raw_states:
			var row:Variant=raw_states[raw_who]
			if not row is Dictionary:continue
			states[str(raw_who)]={"debt":maxi(0,int(row.get("debt",0))),
				"sick_days":clampi(int(row.get("sick_days",0)),0,SICK_DAYS_MAX)}
	var raw_captured:Variant=data.get("captured",{})
	if raw_captured is Dictionary:
		for raw_who:Variant in raw_captured:
			captured[str(raw_who)]=maxi(0,int(raw_captured[raw_who]))
	var raw_latest:Variant=data.get("latest",{})
	if raw_latest is Dictionary:
		for raw_who:Variant in raw_latest:
			var report:=_normalize_report(raw_latest[raw_who])
			if not report.is_empty():latest[str(raw_who)]=report
