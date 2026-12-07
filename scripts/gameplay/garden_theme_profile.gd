extends RefCounted
## Independent art direction for the 250-level campaign.
## Garden-only palettes; road, parking, passenger colors and geometry stay unchanged.
const CAMPAIGN_LEVELS := 250
const THEMES := [
	{"id":"rose","label":"Rose Meadow","ground":"E1ABAA","tuft":"D49C9D","flower":"F9D3DC","accent":"E38BA9"},
	{"id":"mint","label":"Mint Meadow","ground":"A8D9BB","tuft":"86BE9A","flower":"FFF0D6","accent":"E7BD83"},
	{"id":"lavender","label":"Lavender Park","ground":"C2B5DF","tuft":"AA9ACB","flower":"F6E9FF","accent":"E6B3CC"},
	{"id":"peach","label":"Peach Orchard","ground":"EBC3A5","tuft":"D5AD8E","flower":"FFF0CE","accent":"DD9D91"},
	{"id":"sage","label":"Sage Garden","ground":"B9CF9B","tuft":"9FB884","flower":"FFF2DA","accent":"D3AA97"},
	{"id":"blue","label":"Blue Lagoon","ground":"B2D4E6","tuft":"97BACF","flower":"F3F5FF","accent":"D8B6D9"},
	{"id":"amber","label":"Golden Meadow","ground":"DCC28E","tuft":"C7AD79","flower":"FFF1CA","accent":"E2A38E"},
	{"id":"lilac","label":"Lilac Valley","ground":"D8BEDB","tuft":"BFA7C5","flower":"FFF0F5","accent":"B8A8D5"},
	{"id":"frost","label":"Frost Garden","ground":"DDE8EF","tuft":"C0D2DE","flower":"FFFFFF","accent":"B8D4E8"},
	{"id":"jade","label":"Jade Paradise","ground":"9CCDB2","tuft":"7DB79A","flower":"FFF3D9","accent":"F0BEC0"},
]

static func for_level(level_id: int) -> Dictionary:
	# Cycle through our original palettes on every level; stable on retry.
	# Ten palettes are reused 25 times over the finite 250-level campaign.
	var theme_index := posmod(clampi(level_id, 1, CAMPAIGN_LEVELS) - 1, THEMES.size())
	return THEMES[theme_index].duplicate()
