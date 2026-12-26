class_name SledTuning
extends Resource
## Every number that shapes how the sled feels. Edit data/standard_sled.tres.

@export_group("Pace, m/s")
## The team holds this pace with no input.
@export var trot_speed := 6.5
@export var hike_speed := 12.0
@export var boost_speed := 16.0

@export_group("Pull and drag, m/s²")
@export var hike_pull := 3.4
@export var boost_pull := 6.0
@export var brake_force := 6.5
@export var ice_brake_force := 3.0
## How fast speed above the team's pace bleeds off, per second.
@export var overspeed_drag := 0.13
@export var powder_drag := 4.5
## Pace on ice, as a multiple.
@export var ice_glide := 1.05
## Pace lost in the softest snow on the trail.
@export var soft_slow := 0.18
## Pace lost for each unit of uphill grade.
@export var climb_slow := 2.2
@export var gravity := 9.8

@export_group("Steering")
## Tightest turn at low speed, 1/m.
@export var max_curvature := 0.16
## Yaw demand at full steer, as a multiple of what the runners can hold.
## Above 1.0 the tail can break loose.
@export var oversteer := 1.75
@export var steer_response := 9.0
## Pull of the heading back toward the direction of travel, per second.
@export var self_align := 2.0
## How strongly the dogs follow the trail on their own, 0 to 1.
@export_range(0.0, 1.0) var trail_sense := 0.6

@export_group("Grip, m/s²")
@export var packed_grip := 5.9
@export var ice_grip := 3.0
@export var powder_grip := 4.8

@export_group("Tipping")
## Sideways slide in m/s that starts to lift a runner.
@export var tip_slide := 1.6
@export var tip_rate := 1.5
@export var tip_recovery := 1.3
@export var spill_time := 1.9

@export_group("Stamina, fraction per second")
@export var hike_drain := 0.019
@export var boost_drain := 0.075
@export var trot_recovery := 0.042
@export var rest_recovery := 0.06
## Extra drain for each unit of uphill grade.
@export var climb_drain := 5.0
## The team is worn out below this level.
@export var tired_below := 0.22
