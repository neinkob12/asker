extends CarGlass
## Die Scheiben des Linienbusses: gezählt und getroffen wie beim Auto (`CarGlass`), gezeichnet durchsichtig (`busglas.gdshader`), denn hinter
## ihnen steht ein echter Innenraum. Wo die Scheibe fehlt, sieht man hinein.


func _need_material() -> void:
	if material != null:
		return
	material = ShaderMaterial.new()
	material.shader = Mats.shader("busglas")
