extends StaticBody3D
## Colisão dos troncos da floresta (um corpo por pedaço do mapa). O golpe de machado acerta aqui
## e a TreePhysics derruba a árvore mais perto do golpe — assim TODAS as árvores do mapa podem
## ser cortadas, não só as do bosque do começo.


func apply_damage(_amount: float, source: Node, point: Vector3) -> void:
	if TreePhysics.instance:
		TreePhysics.instance.chop(point, source)
