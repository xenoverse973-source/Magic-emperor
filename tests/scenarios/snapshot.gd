extends RefCounted
## Scénario rapide : une capture du point de départ (contrôle visuel).
func run(t) -> void:
	await t.wait(20)
	await t.shot("vue")
