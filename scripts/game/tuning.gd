class_name Tuning
extends RefCounted
## Feel constants for the stage-1 arena. One projectile and a cooldown longer
## than the cosmetic flight keep two blasts from sharing a resting tile.

const MAX_PROJECTILES := 1
const FIRE_COOLDOWN := 0.42
const PROJECTILE_SPEED := 78.0
const PROJECTILE_RANGE := 280.0
const TANK_SPEED := 10.0
const TURN_DURATION := 0.18
const TURN_REPEAT_DELAY := 0.22
const STICK_DEADZONE := 0.45
const PITCH_MIN := -0.31
const PITCH_MAX := 0.87
const PITCH_SPEED := 0.95
const PITCH_WHEEL_STEP := 0.07
const DEBRIS_LIFETIME := 0.7
## Oriented footprint. Wide enough to read as one block, short enough to clear
## a low rubble heap (those tiles do not block the hull).
const TANK_HALF_X := 1.0
const TANK_HALF_Z := 1.45
const AIM_LENGTH := 6.0
