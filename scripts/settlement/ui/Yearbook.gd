extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Stage=preload("res://scripts/settlement/ui/Exhibit.gd")
const SUBJECTS:={"农艺":"sample_wheat","水利":"ui_can","营造":"ui_hammer","机械":"tractor","矿务":"ui_copper","料理":"ui_supper","航务":"ui_boat","商贸":"ui_coin"}
var h
var t:Town
var view:Stage
var active:=""
var invite:=false
var options:Dictionary
var ids:=[]
var names:Dictionary={}
var badges:Dictionary={}
var diary:VBoxContainer
var area:VBoxContainer
var legend:VBoxContainer
var ask:Callable
var sort_type:=0
var stamps:=0
const PER_PAGE:=15
var shown:=[]

static func states(parent:Node,values:Vector3i,width:=65) -> void:
	var strip:=U.row(parent,10)
	for i in 3:
		var group:=U.col(strip,2)
		U.label(group,["精力 ","心情 ","压力 "][i]+str(values[i]),13,U.INK,true)
		var color:Color=[U.TIDE,U.IRIS,U.CORAL][i]
		if i==1 and values[i]<=40 or i==2 and values[i]>=60:color=U.DANGER
		U.track(group,values[i],100,color,width,6,Color(U.DARK,.12))

func open(host,args:Dictionary,enroll:Callable) -> void:
	h=host
	t=h.t
	h.page_keys=key
	options=args
	invite=args.get("invite",false)
	sort_type=clampi(args.get("sort",0),0,2)
	ask=enroll
	names.clear()
	badges.clear()
	ids.clear()
	shown.clear()
	var size:=t.staff.roster.size()
	var space:=maxi(0,t.invite_capacity()-size)
	h.panel_page("同学录","在册 %d 人　·　每日出勤上限 %d 人"%[size,t.staff_limit()],1004,698)
	h.tab("一起生活　"+str(size),h.visit_ui.bind("pupils",{},false),not invite)
	h.tab("邀请入镇　"+str(space)+" 个名额",h.visit_ui.bind("pupils",{"invite":true},false),invite)
	if invite:
		for id:String in C.STUDENTS:
			if id not in t.staff.roster:ids.append(id)
		for id:String in t.gacha.owned:
			if id not in C.STUDENTS and id not in t.staff.roster:ids.append(id)
	else:
		for id_var in t.staff.roster:
			var id:String=str(id_var)
			if C.is_student(id):ids.append(id)
	if ids.is_empty():
		h.inline_item(h.body,"全员到齐","同学们都已经来镇上报到了。去看看大家今天的安排吧。","ui_students",U.MINT,107)
		_footer()
		return
	if sort_type==1:ids.sort_custom(func(a,b):return t.affinity(a)>t.affinity(b))
	if sort_type==2:ids.sort_custom(func(a,b):return C.SKILLS.find(C.student_interest(a))<C.SKILLS.find(C.student_interest(b)))
	var spread:=U.row(h.body,17)
	var paper:=U.box(spread,U.LILAC,16,14,26)
	paper.custom_minimum_size=Vector2(300,475)
	var feature:=U.col(paper,6)
	legend=U.col(feature,3)
	view=Stage.new()
	view.mount(feature,262,213)
	area=U.col(feature,7)
	U.grow(area,true)
	var right:=U.col(spread,12,true)
	var sorts:=U.row(right,7)
	U.label(sorts,"名册排列",15,U.MUTED,true,true)
	for i in 3:
		var b:=U.button(sorts,["登记顺序","信任高低","兴趣岗位"][i],_sort.bind(i),U.IRIS if sort_type==i else U.SOFT,105,38)
		b.tooltip_text="只改同学录的显示顺序"
	var selected:String=args.get("who","")
	var sheet:=floori(float(maxi(0,ids.find(selected)))/PER_PAGE)
	var first:=sheet*PER_PAGE
	shown=ids.slice(first,first+PER_PAGE)
	if ids.size()>PER_PAGE:
		var bar:=U.row(right,8)
		U.button(bar,"上一页",_turn.bind(first-PER_PAGE),U.SOFT,92,32,14).disabled=first==0
		U.centered(bar,"%d / %d 页"%[sheet+1,ceili(float(ids.size())/PER_PAGE)],14,U.MUTED)
		U.button(bar,"下一页",_turn.bind(first+PER_PAGE),U.SOFT,92,32,14).disabled=first+PER_PAGE>=ids.size()
	var page:=GridContainer.new()
	right.add_child(page)
	var columns:=5 if ids.size()>8 else 4
	page.columns=columns
	page.add_theme_constant_override("h_separation",9)
	page.add_theme_constant_override("v_separation",8)
	stamps=columns
	for id:String in shown:_card(page,id,69 if ids.size()>PER_PAGE else (83 if columns==5 else 100))
	diary=null
	if invite:
		U.wrap(right,"建好食堂、引水井、宿舍，开出第一块北原田，或兑现第一份心愿，每完成一项就能多邀请两人。",15,U.MUTED)
	elif ids.size()<=8:
		if ids.size()<=4:diary=U.col(right,9)
		var hint:=U.row(U.box(right,U.MINT,15,11,19),11)
		hint.add_child(h.miniatures.card("ui_register",54,true))
		U.wrap(hint,"每完成四班兴趣岗位的工作，可额外得到 1 点经验。",15,U.TIDE)
		if space>0:U.button(hint,"邀请 "+str(space)+" 人",h.visit_ui.bind("pupils",{"invite":true},false),U.PAPER,102,40)
	_select(selected if selected in shown else shown[0])
	_footer()

func _footer() -> void:
	h.footer("✦ 招募新学生",h.visit_ui.bind("recruit"),U.SUN)
	h.footer("学园实习簿",h.visit_ui.bind("practicum",{"tab":1}),U.MINT)
	h.footer("活动室   U",h.visit_ui.bind("club"),U.SOFT)
	h.footer("公开课   I",h.visit_ui.bind("lessons"),U.MINT)
	h.footer("上课与考证",h.visit_ui.bind("academy"),U.SOFT)
	h.footer("去班表",h.visit_ui.bind("staff"))

func _turn(index:int) -> void:
	options.who=ids[index]
	h.redraw(false)

func _sort(index:int) -> void:
	options.sort=index
	h.redraw(false)

func _card(parent:Node,id:String,px:int) -> void:
	var colors:=[U.MINT,U.SOFT,U.LILAC,U.CUSTARD,U.BLUSH]
	var color_idx:int=posmod(id.hash(),colors.size())
	if C.STUDENTS.has(id):color_idx=C.STUDENTS.keys().find(id)%colors.size()
	var fill:Color=colors[color_idx]
	var btn:=U.hit(parent,C.name_of(id),_select.bind(id),111,px+50,24,.056)
	U.grow(btn)
	var bg:=U.shape(btn,fill,24)
	var image:TextureRect=h.portraits.portrait(btn,id,px)
	U.place(image,.5,.0,-px*.5,1,px,px)
	var nameplate:=U.centered(btn,C.name_of(id),16,U.INK)
	U.place(nameplate,.5,1.,-54,-53,108,27)
	var summary:String=C.student_interest(id)
	if not invite:
		summary+="  "+str(t.staff.level(id,summary))+" 级"
		var info:Dictionary=t.staff.pupils[id]
		if info.stop or info.warn or info.observe>0:
			var stamp:=U.tag(btn,"休" if info.stop else "!",U.DANGER,U.CLOUD,13)
			stamp.get_parent().mouse_filter=Control.MOUSE_FILTER_IGNORE
			U.place(stamp.get_parent(),1.,.0,-7,6,0,26)
	var interest:=U.centered(btn,summary,13,U.MUTED)
	U.place(interest,.5,1.,-53,-28,106,22)
	btn.tooltip_text=C.name_of(id)+"　·　信任 "+str(t.affinity(id))
	btn.focus_entered.connect(_select.bind(id))
	names[id]=btn
	badges[id]=[bg,fill]

func _select(id:String) -> void:
	active=id
	options.who=id
	if is_instance_valid(diary):_early_days(id)
	for who:String in shown:
		var bg:=U.frame(badges[who][1],0,0,24,U.IRIS if who==id else U.VOID)
		if who==id:bg.set_border_width_all(2)
		badges[who][0].add_theme_stylebox_override("panel",bg)
	U.remove_all(legend)
	U.remove_all(area)
	var row:=U.row(legend,8)
	U.label(row,C.name_of(id),22,U.INK,true,true)
	U.tag(row,"信任 "+str(t.affinity(id)),U.PAPER,U.IRIS,14)
	var interest:String=C.student_interest(id)
	var now:=S.state_of(t.resident(id)) if t.resident(id)!=null else Vector3i(0,50,0)
	view.portrait(h.land,id,"sad" if now.y<=40 else "happy" if now.y>=70 else "normal")
	var tag:=U.row(area,7)
	tag.add_child(h.miniatures.card(SUBJECTS[interest],35,true))
	U.label(tag,"兴趣　"+interest,16,U.INK,true,true)
	if not invite:
		var profile:Dictionary=t.staff.pupils[id]
		if profile.cert:U.tag(tag,"驾驶",U.SUN,U.CINNAMON)
		if profile.pilot:U.tag(tag,"领航",U.MINT,U.TIDE)
		states(area,now,81)
	U.wrap(area,"想"+C.student_dream(id)+"。",15,U.INK)
	U.spacer(area)
	if invite:
		var room:=maxi(0,t.invite_capacity()-t.staff.roster.size())
		if room==0:U.wrap(area,t.invitation_issue(id),14,U.CINNAMON)
		U.button(area,"邀请"+C.name_of(id),ask.bind(id),U.IRIS,0,45,16).disabled=t.invitation_issue(id)!=""
	else:
		var actions:=U.row(area,7)
		U.grow(U.button(actions,"谈心",h.visit_ui.bind("bond",{"id":id}),U.PAPER,0,46,16))
		U.grow(U.button(actions,"个人档案",h.visit_ui.bind("student",{"id":id}),U.IRIS,0,46,16))

func key(code:int) -> bool:
	if ids.is_empty():return false
	if code==KEY_Y and not invite:
		h.accompany(active)
		return true
	if code not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:return false
	var shift:int={KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-stamps,KEY_DOWN:stamps}[code]
	var id:String=ids[posmod(ids.find(active)+shift,ids.size())]
	if id in shown:_select(id)
	else:_turn(ids.find(id))
	names[id].grab_focus()
	return true

func _early_days(id:String) -> void:
	U.remove_all(diary)
	var subject:=U.row(diary,9)
	U.label(subject,C.name_of(id)+"的两班安排",18,U.IRIS,true,true)
	U.button(subject,"同行    Y",h.accompany.bind(id),U.SOFT,96,36,14)
	var index:=S.next_slot(t)
	var shifts:=U.row(diary,9)
	for i in 2:
		var half:=(index.y+i)%2
		var d:=index.x+int(index.y+i>1)
		var order:=t.staff.entry(id,d,half)
		var tile:=U.box(shifts,U.SOFT if order.is_empty() else U.MINT,13,10,21)
		U.grow(tile)
		var info:=U.row(tile,7)
		info.add_child(h.miniatures.card("ui_register" if order else "ui_moon",51,true))
		var lines:=U.col(info,3,true)
		U.label(lines,("今天" if d==t.day else "明天")+("上午" if half==0 else "下午"),14,U.MUTED)
		var slot:="空班休息" if order.is_empty() else S.job_name(order.job)
		U.label(lines,slot,16,U.INK,true).clip_text=true
		if order.is_empty():
			U.button(info,"安排",h.visit_ui.bind("shift",{"id":id,"day":d,"half":half}),U.PAPER,65,36,14)
		else:
			U.button(info,"班表",h.visit_ui.bind("staff",{"day":d}),U.PAPER,65,36,14)
	var specialty:String=C.student_interest(id)
	var level:=t.staff.level(id,specialty)
	var xp:=t.staff.xp(id,specialty)
	var text:="已可主讲公开课" if level==5 else "再积累 %d 点经验升到 %d 级"%[C.THRESHOLDS[level+1]-xp,level+1]
	var path:=U.row(diary,8)
	path.add_child(h.miniatures.card(SUBJECTS[specialty],36,true))
	U.label(path,specialty+"　"+text,15,U.MUTED,true,true)
	U.button(path,"个人研修",h.visit_ui.bind("bond",{"id":id,"tab":1}),U.MINT,108,38,15)
