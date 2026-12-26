class_name DogLook
extends Resource
## How one dog looks and moves. Phase 2 adds attributes beside this.

@export var dog_name := ""
@export var back := Color("3b4048")
@export var side := Color("7d8088")
@export var belly := Color("f1eee8")
@export var mask := Color("f4f1ec")
@export var harness := Color("c8372d")
@export var eyes := Color("7fb7e6")
@export_range(0.85, 1.15) var size := 1.0
## 1 holds the tail in a full curl over the back. 0 lets it stream behind.
@export_range(0.0, 1.0) var tail_curl := 0.7
@export_range(0.85, 1.15) var stride := 1.0
