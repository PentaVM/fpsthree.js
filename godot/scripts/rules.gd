class_name Rules
extends RefCounted
## How hard it is: what each difficulty makes of the soldiers, the dead and the player's own body.

# skill: how well and how soon a soldier shoots; grow: how much worse it gets each wave; dmg, claw: what a
# round of his and a blow of theirs take; crowd: how many come; tough: how much the dead stand;
# rest, heal: s without a hit before he mends, and life a second; plates: worn and spare at the start
const LEVELS := {
	"recluta": {"name": "Recluta", "skill": 0.6, "grow": 0.35, "dmg": 0.6, "claw": 0.6, "crowd": 0.75, "tough": 0.75, "rest": 3.5, "heal": 16.0, "plates": [3, 3]},
	"regular": {"name": "Regular", "skill": 0.82, "grow": 0.6, "dmg": 0.8, "claw": 0.8, "crowd": 1.0, "tough": 0.9, "rest": 5.0, "heal": 10.0, "plates": [2, 2]},
	"veterano": {"name": "Veterano", "skill": 1.0, "grow": 1.0, "dmg": 1.0, "claw": 1.0, "crowd": 1.15, "tough": 1.0, "rest": 6.0, "heal": 7.0, "plates": [1, 2]},
	"realista": {"name": "Realista", "skill": 1.2, "grow": 1.2, "dmg": 1.6, "claw": 1.5, "crowd": 1.3, "tough": 1.2, "rest": 12.0, "heal": 3.0, "plates": [1, 1]},
}

static func now() -> Dictionary:
	return LEVELS.get(Settings.v.get("level", "regular"), LEVELS["regular"])

## His life when whole.
static func life() -> float:
	return float(Settings.v.get("life", 100))

## Is it the dead he fights, and is all the map his (no shut ways, nothing to buy)?
static func dead_mode() -> bool:
	return Settings.v["mode"] in ["zombies", "abierto"]

static func open_mode() -> bool:
	return Settings.v["mode"] == "abierto"
