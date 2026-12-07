extends Resource
## Versioned, offline-generated mesh and material cache. Contains only Resources
## and value data, not scene nodes or player data. See scratch/bake_startup_resources.gd.
@export var version: int = 1
@export var payload: Dictionary = {}
