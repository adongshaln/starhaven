extends RefCounted

## Replay separate clicks. Each advances the live clock and can fail
## independently when the school bell or a student changes the field.
static func play(t,ids:Array,op:String,seed:="") -> Dictionary:
	var done:=[]
	var reason:="没有可作业的田畦"
	for id:String in ids:
		var result:Dictionary=t.manual_one(id,op,seed)
		if result.ok:done.append(id)
		else:reason=result.message
	return {"ok":not done.is_empty(),"count":done.size(),"ids":done,"message":"" if done else reason}
