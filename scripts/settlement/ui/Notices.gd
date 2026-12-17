extends RefCounted
## Offline attribution. Ask the exact running binary for its own notices, so
## local editor runs and macOS release builds both list the included parts.
const Sound=preload("res://scripts/settlement/Soundscape.gd")
const TABS:=["企划与素材","音乐与环境声","Godot","组件署名","许可正文"]

static func music() -> String:
	var lines:=PackedStringArray(["四季篇配乐",""])
	for key in Sound.TITLES:lines.append(Sound.TITLES[key]+"    /    "+key)
	lines.append("\n动作音效    /    "+str(Sound.SOUNDS.size())+" 种")
	lines.append("\n招募大厅    /    Connected Sky")
	lines.append("\n原项目收录的配乐和环境声")
	var path:="res://assets/audio/CREDITS.json"
	if not FileAccess.file_exists(path):return "\n".join(lines)
	var info=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not info is Dictionary:return "\n".join(lines)
	for song:Dictionary in info.get("tracks",[]):
		lines.append("\n"+str(song.title)+"   ·   "+str(song.composer))
		lines.append(str(song.license))
		lines.append(str(song.source_page))
	return "\n".join(lines)

static func parts() -> String:
	var rows:=PackedStringArray()
	for source:Dictionary in Engine.get_copyright_info():
		rows.append(source.name)
		for entry:Dictionary in source.parts:
			rows.append("    "+str(entry.license))
			for name:String in entry.copyright:rows.append("    © "+name)
			for key:String in entry.files:rows.append("    "+key)
		rows.append("")
	return "\n".join(rows)

static func terms() -> String:
	var licenses:=Engine.get_license_info()
	var names:=licenses.keys()
	names.sort()
	var rows:=PackedStringArray()
	for id:String in names:rows.append(id+"\n\n"+str(licenses[id]))
	return "\n\n".join(rows)

static func read(tab:int) -> String:
	match tab:
		1:return music()
		2:return Engine.get_license_text()
		3:return parts()
		4:return terms()
	return """星穗镇 · 四季篇

非官方同人企划，供本地试玩。

故事和人物
项目创作者提供了世界观，以及初到河湾、农机课和初次远航的剧情样稿。游戏使用项目中的角色模型、服装、表情和动作。角色、名称及相关素材的权利归原权利人所有。

模型清单中记录的部分角色素材来源
https://github.com/lihaohong6/BlueArchiveModels
https://github.com/kotonbu/BlueArchiveModels
招募图鉴资料    /    SchaleDB 中文数据

清单将这些模型标为同人提取素材，供非商业同人项目参考。公开下载不代表开放授权。请勿将试玩包作为素材授权凭证。

小镇和群岛
河湾主镇沿用项目 A 至 E 组交付的场景和模型。F、G 组的邀请架、活动纪念摆件和八门学园教具由反重力制作。手账的立体物件、部分文案、键帽与翻页组件由反重力与 Gemini 协作交付。四季篇扩展了温室、北原、矿道、航海、节庆、海图室及学园生活。每座镇的海岸、气候和收成都在本地演算。

制作工具
Godot Engine   /   Blender
音频素材的曲名、作者及原始页面见「音乐与环境声」。引擎许可、随引擎提供的组件说明和许可正文可在其他栏目查看。"""
