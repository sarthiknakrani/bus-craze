extends RefCounted
## Stable IDs follow the twenty supplied model roots. Prices are editable coin costs.
const DEFAULT_ID := 7
const NAMES := ["Retro Ducted", "Twin Turbo", "Hex Armor", "Aero Pod", "Hubless Ion", "Sport Cage", "Golden Steampunk", "Bio Jelly", "Contra Dual", "Solar Prism", "UFO Saucer", "Cyber Saw", "Stealth Facet", "Afterburner", "Ice Cryo", "Magma Lava", "Mecha Halo", "Twin Mini Pod", "Gyro Gimbal", "Candy Pinwheel"]
const PRICES := [100,150,200,250,300,350,0,400,450,500,550,600,650,700,750,800,850,900,950,1000]
const ROOTS := ["Fan1_Imported_Root","Fan2_Imported_Root","Fan3_Imported_Root","Fan4_Imported_Root","Fan5_Imported_Root","Fan6_Imported_Root","Fan7_Steampunk_Root","Fan8_BioJelly_Root","Fan9_ContraDual_Root","Fan10_SolarPrism_Root","Fan11_UFOSaucer_Root","Fan12_CyberSaw_Root","Fan13_StealthFacet_Root","Fan14_Afterburner_Root","Fan15_IceCryo_Root","Fan16_MagmaLava_Root","Fan17_MechaHalo_Root","Fan18_TwinMiniPod_Root","Fan19_GyroGimbal_Root","Fan20_CandyPinwheel_Root"]
static func valid(id: int) -> bool:
	return id >= 1 and id <= NAMES.size()
static func title(id: int) -> String:
	return NAMES[id - 1] if valid(id) else NAMES[DEFAULT_ID - 1]
static func price(id: int) -> int:
	return PRICES[id - 1] if valid(id) else -1
static func thumbnail(id: int) -> String:
	return "res://assets/models/vip_fans/previews/fan_%02d.png" % id
static func baked_path(id: int) -> String:
	return "res://assets/models/vip_fans/baked/fan_%02d.res" % id
