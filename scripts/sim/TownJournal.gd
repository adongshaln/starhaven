extends RefCounted

## Persist finished parcels, commissions and town projects independently of the UI.
## A parcel never expires while the player is looking for its recipient.
const JOBS := {
	"griddle": {"name":"松饼早餐盒", "place":"Angel 24 便利店", "space":"shop_angel24", "verb":"去烤松饼", "icon":"☀", "color":Color("#b45027"),
		"letters":[
			["hoshino","今天想带点热乎的去公园。能帮我烤三张小松饼吗？","边缘脆脆的，刚好！最大的一张分给你。"],
			["mika","茶会的点心好像少了一盒。帮我补上松饼吧！","还有一块空位，坐我旁边一起吃吧。"],
			["kazusa_band","排练完大家都饿了，来一盒焦香的松饼怎么样？","节拍正好，松饼也正好。谢谢你赶来。"],
			["hina_dress","练琴前想吃一点甜的。别烤得太久，好吗？","今天的曲子，弹给你听。"],
			["shiroko_riding","骑行路上想带三张松饼。我在路口等你。","嗯，刚好能装进车包。一起去兜风吗？"],
			["mari_idol","合唱团的小点心就拜托你了。","大家都很喜欢。也请收下这一份感谢。"],
		]},
	"pairs": {"name":"散落的书签", "place":"烘焙书屋", "space":"shop_bookshop", "verb":"去配书签", "icon":"❖", "color":Color("#167965"),
		"letters":[
			["noa_pajama","我把书签混在了一起。能帮我把相同图案的配成对吗？","这对夹进今天的手账，另一枚给你留着。"],
			["yuuka_pajama","借阅记录差了几行，请按图案把书签配齐。","全部核对好了，你记得比我还清楚。"],
			["ako_uniform","归档的时候掉了一叠书签，帮我找回成对的那几枚吧。","整理得很仔细，这下可以按时交差了。"],
			["kisaki","茶席的书签散了，劳烦将同样的纹样配在一起。","一双一对，是个好兆头。留下喝杯茶吧。"],
			["midori_maid","画展要用的书签打乱了，可以帮忙配对吗？","装进信封了，等展览开幕请一定来看。"],
			["hina_uniform","把书签按图案收好，值班室会安静很多。","辛苦了，陪我安静地坐一会儿吧。"],
		]},
	"signal": {"name":"街机的最后一关", "place":"游戏开发部", "space":"club_gamedev", "verb":"去接通电路", "icon":"ϟ", "color":Color("#6450b8"),
		"letters":[
			["arisu_maid","勇者需要一位搭档！让左边的电流一路通到右边吧。","通关音效响起来了！搭档，下一关也拜托你了。"],
			["momoi_maid","新关卡只缺一条通路。帮我转一转这些线路块吧！","太好了，我要把你写进制作人员名单！"],
			["aru_dress","这台街机的线路乱了，交给你应该没问题吧？","漂亮！今天的最高分就由我们拿下。"],
			["ako_dress","社团楼的街机停了。麻烦把测试线路接通。","运行正常。这次的报告，我会写上你的名字。"],
		]},
}
const POSTCARDS := {
	"rest": ["晚风", "先歇一会儿，剩下的明天再做。", "把窗子打开，风吹进来了。今天就早点收工吧。", "减轻压力"],
	"company": ["街角", "看到这张长椅，就想起和你一起散步的那天。", "那张长椅旁边又开花了，下次还一起去吗？", "增进社交"],
	"joy": ["晴空", "为你留了一小片晴天，愿今天也有好事发生。", "我把它夹进书里了，翻开就能看见晴天。", "改善心情"],
}
const PROJECTS := {
	"flowers": {"name":"喷泉花园", "cost":2, "district":"district_residential", "description":"在住宅区喷泉边栽一圈蔷薇。", "x":-30.3, "z":4.1},
	"lanterns": {"name":"长街暖灯", "cost":4, "district":"district_commercial", "description":"给商店街挂上入夜会亮的灯串。", "x":-3.9, "z":1.2},
	"fair": {"name":"社团市集", "cost":5, "district":"district_academy", "description":"为学园区增设一辆蓝白摊车。", "x":28.8, "z":4.3},
}
var day := 1
var batch := 0
var stamps := 0
var lifetime := 0
var cats: Array[int] = []
var mail: Dictionary = {}
var built: Array[String] = []
var delivered: Array[String] = []
var parcels: Dictionary = {}


func refresh(today: int) -> void:
	if today > day:
		day = today
		cats.clear()
		mail.clear()
		batch = 0
		delivered.clear()


func pet(index: int) -> bool:
	if index < 0 or index >= 3 or index in cats:
		return false
	cats.append(index)
	stamps += 1
	return true


func next_batch() -> void:
	if delivered.size() == JOBS.size():
		batch += 1
		delivered.clear()


func letter_index(job: String) -> int:
	return (day - 1 + batch) % JOBS[job].letters.size()


func letter(job: String) -> Array:
	var idx: int = parcels[job].letter if parcels.has(job) else letter_index(job)
	return JOBS[job].letters[idx]


func seal(job: String, idx: int, perfect: bool) -> bool:
	if not JOBS.has(job) or idx < 0 or idx >= JOBS[job].letters.size() or job in delivered or job in parcels:
		return false
	parcels[job] = {"letter":idx, "reward":3 if perfect else 2}
	return true


func hand_over(job: String, recipient: String) -> int:
	if not parcels.has(job) or recipient != letter(job)[0]:
		return 0
	var reward: int = parcels[job].reward
	parcels.erase(job)
	delivered.append(job)
	stamps += reward
	lifetime += 1
	return reward


func build(key: String) -> bool:
	if not PROJECTS.has(key) or key in built or stamps < PROJECTS[key].cost:
		return false
	stamps -= PROJECTS[key].cost
	built.append(key)
	return true


func to_dict() -> Dictionary:
	return {"day":day, "mail":mail.duplicate(), "cats":cats.duplicate(), "batch":batch, "stamps":stamps, "built":built.duplicate(), "lifetime":lifetime,
		"parcels":parcels.duplicate(true), "delivered":delivered.duplicate()}


func restore(data: Variant, today: int) -> void:
	var raw: Dictionary = data if data is Dictionary else {}
	day = clampi(int(raw.get("day", today)), 1, today)
	batch = maxi(0, int(raw.get("batch", 0)))
	stamps = maxi(0, int(raw.get("stamps", 0)))
	lifetime = maxi(0, int(raw.get("lifetime", 0)))
	cats.clear()
	for i in 3:
		if raw.get("cats") is Array and (i in raw.cats or float(i) in raw.cats):
			cats.append(i)
	mail.clear()
	if raw.get("mail") is Dictionary:
		for aid in raw.mail:
			if aid is String and raw.mail[aid] is String and POSTCARDS.has(raw.mail[aid]):
				mail[aid] = raw.mail[aid]
	built.clear()
	delivered.clear()
	parcels.clear()
	for key: String in PROJECTS:
		if raw.get("built") is Array and key in raw.built:
			built.append(key)
	for job: String in JOBS:
		if raw.get("delivered") is Array and job in raw.delivered:
			delivered.append(job)
		elif raw.get("parcels") is Dictionary and raw.parcels.get(job) is Dictionary:
			var parcel: Dictionary = raw.parcels[job]
			seal(job, int(parcel.get("letter", -1)), parcel.get("reward") == 3)
	refresh(today)
