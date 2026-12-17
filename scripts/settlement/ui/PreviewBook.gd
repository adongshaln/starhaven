extends Resource

## These are stills from the in-game cameras. Only visible cards are decoded.
## Keep them separate from the 3D scenes so a list never needs 12 skeletons.
const PATH:="res://assets/library/previews.res"
@export var frames:Dictionary={}
static var library:Resource
static var unavailable:=false
static var decoded:Dictionary={}
const LIMIT:=160

static func picture(key:String) -> Texture2D:
	if DisplayServer.get_name()=="headless" or unavailable:return null
	if library==null:
		if ResourceLoader.exists(PATH):library=load(PATH)
		if library==null:
			unavailable=true
			return null
	if key in decoded:return decoded[key]
	if not key in library.frames:return null
	var image:=Image.new()
	if image.load_png_from_buffer(library.frames[key])!=OK:return null
	if not key.begins_with("student/"):image.generate_mipmaps()
	var texture:=ImageTexture.create_from_image(image)
	if decoded.size()>=LIMIT:decoded.erase(decoded.keys()[0])
	decoded[key]=texture
	return texture
