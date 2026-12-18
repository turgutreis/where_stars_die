extends Node

## Central Game State, Survival Metabolism & Universe Registry for Project Najmafar (Godot 4.6)
## Holds all 7 resources, player vitals, real-time life-support consumption, radiation, crew, and mutations.

signal system_changed(system_id: int, system_data: Dictionary)
signal vitals_updated()
signal log_added(category: String, message: String)
signal target_locked_changed(target_node: Node3D)
signal scan_completed(target_node: Node3D)
signal channel_progress_updated(mode: String, progress: float, target_name: String)
signal dossier_updated(planet_key: String, dossier: Dictionary)
signal crew_updated()
signal mutations_updated()
signal away_mission_updated(mission: Dictionary)
signal player_emergency_revived()

# --- Player Vitals & Environmental Survival ---
var health: float = 100.0
var max_health: float = 100.0
var bio_energy: float = 100.0
var max_bio_energy: float = 100.0
var mental_energy: float = 100.0
var max_mental_energy: float = 100.0
var loneliness: float = 45.0

var ambient_radiation: float = 0.0
var effective_radiation: float = 0.0
var radiation_resistance: float = 0.0
var radiation_source: String = ""

# --- All 7 Core Resources (matching Three.js prototype) ---
var bio_res: int = 0
var silicon_res: int = 0
var water_res: int = 35
var food_res: int = 40
var alloy_res: int = 10
var tech_res: int = 0
var melange_res: int = 0

# --- Bio-Shuttle & Away Missions (Unlocked by liberating Dr. Tariq Jamal's Ar-Riḥla!) ---
var shuttle_unlocked: bool = false
var shuttle_ready: bool = true
var shuttle_hull: float = 100.0
var shuttle_max_hull: float = 100.0
var shuttle_name: String = "Forschungsschiff 'Ar-Riḥla'"
var active_away_mission: Dictionary = {}

# Internal fractional accumulators for smooth per-second life support drain
var _water_accum: float = 35.0
var _food_accum: float = 40.0
var _hud_tick_timer: float = 0.0
var _warn_cooldown_water: float = 0.0
var _warn_cooldown_food: float = 0.0
var _warn_cooldown_rad: float = 0.0
var _warn_cooldown_energy: float = 0.0

# --- Flight & Modes ---
var flight_assist: bool = true
var telepathy_active: bool = false
var stealth_active: bool = false
var prologue_completed: bool = false
var prologue_active: bool = false
var is_map_open: bool = false

# --- Jamal & Quest Flags ---
var jamal_recruited: bool = true
var jamal_decoy_revealed: bool = false
var jamal_ship_liberated: bool = false
var voyager_scanned: bool = false
var voyager_liberated: bool = false
var ftue_step: int = 1
var combat_kills: int = 0

# --- Navigation & Universe (Sektor 1: Lokaler Orion-/Perseus-Sektor) ---
var current_sector_index: int = 1
var current_sector_title: String = "Sektor 1: Lokaler Orion-/Perseus-Sektor"
var universe_data: Dictionary = {}
var systems: Array = []
var current_system_id: int = 1 # Guaranteed start in Perseus-Rand (System 1)
var visited_system_ids: Array[int] = [1]
var locked_target: Node3D = null
var nearest_interactable: Node3D = null

const SECTOR_ONE_REGIONS: Array[Dictionary] = [
	{
		"id": "region_perseus_insan",
		"name": "Perseus-Rand & INSAN-Zone",
		"short_name": "INSAN-Zone",
		"x": -145.0,
		"z": 115.0,
		"radius": 105.0,
		"color": Color(1.0, 0.66, 0.18),
		"desc": "Äußerer Randsektor mit autonomen INSAN-Abschleppdrohnen & Bergungswerften."
	},
	{
		"id": "region_jann_imperium",
		"name": "Jann-Imperium (Sol-Sektor)",
		"short_name": "Jann-Imperium",
		"x": -120.0,
		"z": -135.0,
		"radius": 115.0,
		"color": Color(0.24, 0.76, 1.0),
		"desc": "18 menschliche Kolonien rund um die von Weltraumschrott verdunkelte Erde (Sol)."
	},
	{
		"id": "region_big_trash",
		"name": "Big Trash (Schrottcluster)",
		"short_name": "BIG TRASH",
		"x": 118.0,
		"z": 118.0,
		"radius": 124.0,
		"color": Color(0.96, 0.76, 0.24),
		"desc": "Mehrere Lichtjahre großer Müllcluster aus Wracks, INSAN-Schrott & Vorläufer-Relikten."
	},
	{
		"id": "region_vorakith",
		"name": "Vora'kith-Weidegründe",
		"short_name": "Vora'kith-Sektor",
		"x": 158.0,
		"z": -82.0,
		"radius": 112.0,
		"color": Color(0.28, 0.94, 0.50),
		"desc": "Kahlgefressene Klasse-M-Welten, Gen-Botanik-Stationen & Qahwun-/Herbizid-Labore."
	},
	{
		"id": "region_event_horizon",
		"name": "Sternenfriedhof (Ereignishorizont)",
		"short_name": "Sternenfriedhof",
		"x": 22.0,
		"z": -268.0,
		"radius": 92.0,
		"color": Color(0.72, 0.36, 1.0),
		"desc": "Dunkler Friedhof aus Braunen/Weißen Zwergen rund um das einzige Schwarze Loch in Sektor 1."
	}
]

# --- Core Loop Registries (Scan, Depletion, Wrecks & Dossiers) ---
var scanned_planets: Dictionary = {}   # planet_key -> bool
var depleted_planets: Dictionary = {}  # planet_key -> bool
var salvaged_wrecks: Dictionary = {}   # wreck_key -> bool
var planet_dossiers: Dictionary = {}   # planet_key -> Dictionary
var active_dossier_key: String = ""

# --- Mutations & Evolution Tree ---
var mutations: Dictionary = {
	"organic_siphon": {
		"purchased": false,
		"bioCost": 120,
		"siliconCost": 60,
		"techCost": 0,
		"name": "Organischer Siphon",
		"desc": "+35% Ernte-Ertrag & +25% Strahlungsschutz"
	},
	"chitin_armor": {
		"purchased": false,
		"bioCost": 220,
		"siliconCost": 130,
		"techCost": 0,
		"name": "Chitin-Panzer",
		"desc": "+40 Max-Hülle & +35% Strahlungs-Zellschutz"
	},
	"telepathic_focus": {
		"purchased": false,
		"bioCost": 140,
		"siliconCost": 80,
		"techCost": 0,
		"name": "Telepathischer Fokus",
		"desc": "-35% Mental-Drain & +30 Max-Mentalkraft"
	},
	"vector_tentacles": {
		"purchased": false,
		"bioCost": 360,
		"siliconCost": 240,
		"techCost": 10,
		"name": "Vektor-Tentakel",
		"desc": "+25% Schwimm-Schub & -30% Bio-Energieverbrauch"
	},
	"hivemind": {
		"purchased": false,
		"bioCost": 500,
		"siliconCost": 320,
		"techCost": 15,
		"name": "Schwarm-Synapse (6 Kokons)",
		"desc": "Erweitert Crew-Kapazität auf 6 & verstärkt Crew-Synergien"
	}
}

# --- Quantum Ising Chronicle ---
var galactic_cycle: int = 1
var galactic_year: float = 2242.0
var ising_dataset: Dictionary = {}

# --- Crew Roster ---
var max_crew_capacity: int = 4
var crew: Array[Dictionary] = [
	{
		"id": 101,
		"name": "Dr. Tariq Jamal",
		"species": "Mensch (Sol-Terraner)",
		"role": "Chef-Quantenphysiker & Co-Pilot",
		"roleKey": "scientist",
		"is_abducted": false,
		"buffDesc": "+25% Spektral-Scan & Quanten-Navigation",
		"station": "Traum-Kern",
		"stress": 15.0,
		"thought": "Die Vollbremsung an Sagittarius A* ist real. Wir müssen mein Forschungsschiff Ar-Riḥla finden!"
	}
]

const PROCEDURAL_FIRST_NAMES: Array[String] = [
	"Kaelen", "Lyra", "Vael", "Nyx", "Zoran", "Sora", "Tarek", "Aeliana", "Orin", "Sylph", "Dax", "Elara"
]
const PROCEDURAL_LAST_NAMES: Array[String] = [
	"Vex", "Solis", "Korr", "Maris", "Thane", "Zul", "Aethel", "Noor", "Vane", "Drak", "Seren", "Valen"
]
const PROCEDURAL_SPECIES: Array[String] = [
	"Olyndar-Psioniker", "Vega-Kybernetiker", "Lithoid-Kristallwesen", "Nautiloid-Tiefseewanderer", "Aethelgard-Archivar"
]
const PROCEDURAL_ROLES: Array[Dictionary] = [
	{"role": "navigator", "roleName": "🧭 Kosmischer Navigator", "buffDesc": "-20% Schub-Energieverbrauch & stabile Orbits"},
	{"role": "biologist", "roleName": "🧬 Xenobiologe", "buffDesc": "+25% Biomasse-, Wasser- & Nahrungs-Ertrag"},
	{"role": "psion", "roleName": "🔮 Psionischer Resonator", "buffDesc": "-25% Einsamkeit & +0.6/s Mentalkraft-Fokus"},
	{"role": "engineer", "roleName": "⚙️ Chitin-Ingenieur", "buffDesc": "+25% Silizium/Legierungen & langsame Hüllen-Selbstheilung"}
]

func _ready() -> void:
	_water_accum = float(water_res)
	_food_accum = float(food_res)
	load_universe_data()
	load_ising_data()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if QuestManager.is_dialogue_open:
		return
	_process_survival_metabolism(delta)
	_process_away_mission(delta)

func _process_survival_metabolism(delta: float) -> void:
	var crew_count: int = crew.size()

	# 1. Gentle early-game Water & Food Life-Support Consumption so player can survive on Biomass/Asteroids while liberating Ar-Riḥla
	var water_drain_per_sec: float = 0.025 + float(crew_count) * 0.022
	var food_drain_per_sec: float = 0.028 + float(crew_count) * 0.025

	_water_accum = max(0.0, _water_accum - water_drain_per_sec * delta)
	_food_accum = max(0.0, _food_accum - food_drain_per_sec * delta)
	water_res = int(ceil(_water_accum))
	food_res = int(ceil(_food_accum))

	var is_dehydrated: bool = (water_res <= 0)
	var is_starving: bool = (food_res <= 0)

	if is_dehydrated:
		_warn_cooldown_water -= delta
		if _warn_cooldown_water <= 0.0:
			_warn_cooldown_water = 14.0
			add_log("ÜBERLEBEN", "⚠️ DEHYDRIERUNG: Wasservorräte (💧 0) erschöpft! Ernte Eis-/Habitable Welten oder Monde!")
	else:
		_warn_cooldown_water = max(0.0, _warn_cooldown_water - delta)

	if is_starving:
		_warn_cooldown_food -= delta
		if _warn_cooldown_food <= 0.0:
			_warn_cooldown_food = 14.0
			add_log("ÜBERLEBEN", "⚠️ HUNGER-KRISE: Nährstoff-Gel (🍖 0) aufgebraucht! Bio-Energie regeneriert nicht mehr!")
	else:
		_warn_cooldown_food = max(0.0, _warn_cooldown_food - delta)

	# 2. Loneliness & Mental Energy Drain (Dream Matrix Maintenance)
	var target_loneliness: float = 65.0
	if crew_count == 1:
		target_loneliness = 45.0
	elif crew_count == 2:
		target_loneliness = 25.0
	elif crew_count >= 3:
		target_loneliness = 8.0

	for c in crew:
		if str(c.get("roleKey", "")) == "psion":
			target_loneliness = max(0.0, target_loneliness - 15.0)

	if is_dehydrated or is_starving:
		target_loneliness = min(100.0, target_loneliness + 25.0)

	loneliness = move_toward(loneliness, target_loneliness, delta * 2.5)

	var focus_mult: float = 0.65 if is_mutation_purchased("telepathic_focus") else 1.0
	var mental_drain: float = (0.18 + (loneliness / 100.0) * 0.32) * focus_mult
	if is_dehydrated:
		mental_drain += 0.45

	var mental_regen: float = 0.0
	for c in crew:
		if str(c.get("roleKey", "")) == "psion":
			mental_regen += 0.45
	if crew_count >= 3 and not is_dehydrated and not is_starving:
		mental_regen += 0.25

	mental_energy = clamp(mental_energy + (mental_regen - mental_drain) * delta, 0.0, max_mental_energy)

	# 3. Engineer Chitin Auto-Repair & Starvation/Dehydration Hull Decay
	var eng_count: int = 0
	for c in crew:
		if str(c.get("roleKey", "")) == "engineer":
			eng_count += 1
	if eng_count > 0 and health < max_health and silicon_res > 0 and not is_starving:
		health = min(max_health, health + float(eng_count) * 0.35 * delta)

	if is_dehydrated and is_starving:
		health = max(1.0, health - 0.85 * delta)

	# 4. Cosmic & Solar Radiation Hull Erosion
	var rad_res: float = 0.0
	if is_mutation_purchased("organic_siphon"):
		rad_res += 0.25
	if is_mutation_purchased("chitin_armor"):
		rad_res += 0.35
	radiation_resistance = min(0.85, rad_res)
	effective_radiation = max(0.0, ambient_radiation * (1.0 - radiation_resistance))

	if effective_radiation > 0.15:
		var rad_dmg: float = (effective_radiation - 0.15) * 3.2 * delta
		health = max(1.0, health - rad_dmg)
		_warn_cooldown_rad -= delta
		if _warn_cooldown_rad <= 0.0:
			_warn_cooldown_rad = 10.0
			add_log("STRAHLUNG", "☢️ STRAHLUNGS-EROSION (%s): Hülle nimmt Schaden (%.0f%% Belastung)! Halte Abstand oder mutiere Chitin-Panzer [U]!" % [
				radiation_source,
				effective_radiation * 100.0
			])
	else:
		_warn_cooldown_rad = max(0.0, _warn_cooldown_rad - delta)

	# 5. Periodic HUD refresh (every 0.25s) so resource/vital counters stay live
	_hud_tick_timer += delta
	if _hud_tick_timer >= 0.25:
		_hud_tick_timer = 0.0
		vitals_updated.emit()

func add_water(amount: int) -> void:
	_water_accum = min(999.0, _water_accum + float(amount))
	water_res = int(ceil(_water_accum))

func add_food(amount: int) -> void:
	_food_accum = min(999.0, _food_accum + float(amount))
	food_res = int(ceil(_food_accum))

func consume_water(amount: int) -> bool:
	if water_res < amount:
		return false
	_water_accum = max(0.0, _water_accum - float(amount))
	water_res = int(ceil(_water_accum))
	return true

func consume_food(amount: int) -> bool:
	if food_res < amount:
		return false
	_food_accum = max(0.0, _food_accum - float(amount))
	food_res = int(ceil(_food_accum))
	return true

func is_mutation_purchased(mut_id: String) -> bool:
	if mutations.has(mut_id):
		var m: Dictionary = mutations[mut_id]
		return bool(m.get("purchased", false))
	return false

func buy_mutation(mut_id: String) -> bool:
	if not mutations.has(mut_id):
		return false
	var m: Dictionary = mutations[mut_id]
	if bool(m.get("purchased", false)):
		return false

	var b_cost: int = int(m.get("bioCost", 0))
	var s_cost: int = int(m.get("siliconCost", 0))
	var t_cost: int = int(m.get("techCost", 0))

	if bio_res < b_cost or silicon_res < s_cost or tech_res < t_cost:
		add_log("EVOLUTION", "⚠️ Nicht genug Ressourcen für %s (Benötigt: %d Bio, %d Sil%s)!" % [
			str(m.get("name", mut_id)),
			b_cost,
			s_cost,
			(", %d Tech" % t_cost) if t_cost > 0 else ""
		])
		return false

	bio_res -= b_cost
	silicon_res -= s_cost
	tech_res -= t_cost
	m["purchased"] = true
	mutations[mut_id] = m

	if mut_id == "chitin_armor":
		max_health = 140.0
		health = min(max_health, health + 40.0)
	elif mut_id == "telepathic_focus":
		max_mental_energy = 130.0
		mental_energy = min(max_mental_energy, mental_energy + 30.0)
	elif mut_id == "hivemind":
		max_crew_capacity = 6

	add_log("EVOLUTION", "🧬 MUTATION AKTIVIERT: [%s] — %s!" % [str(m.get("name", mut_id)), str(m.get("desc", ""))])
	vitals_updated.emit()
	mutations_updated.emit()
	return true

func repair_hull_with_alloys() -> bool:
	if health >= max_health:
		add_log("HÜLLE", "Biologische Hülle ist bereits vollständig intakt (%.0f%%)." % health)
		return false
	if alloy_res < 5:
		add_log("WARNUNG", "⚠️ 5 🛡️ Legierungen benötigt für Chitin-Hüllenreparatur (Aktuell: %d)!" % alloy_res)
		return false
	alloy_res -= 5
	health = min(max_health, health + 30.0)
	vitals_updated.emit()
	add_log("HÜLLE", "🛡️ Chitin-Legierungs-Matrix appliziert: +30% Hülle regeneriert (-5 Legierungen)!")
	return true

func synthesize_bio_energy_from_food() -> bool:
	if bio_energy >= max_bio_energy:
		add_log("METABOLISMUS", "⚡ Bio-Energie ist bereits auf Maximum (%.0f%%)." % bio_energy)
		return false
	if food_res < 8:
		add_log("WARNUNG", "⚠️ 8 🍖 Nahrung benötigt für schnelle Bio-Verdauung (Aktuell: %d)!" % food_res)
		return false
	consume_food(8)
	bio_energy = min(max_bio_energy, bio_energy + 40.0)
	vitals_updated.emit()
	add_log("METABOLISMUS", "⚡ Nährstoff-Gel verstoffwechselt: +40% Bio-Energie wiederhergestellt (-8 Nahrung)!")
	return true

func perform_psionic_catharsis() -> bool:
	if mental_energy >= max_mental_energy and loneliness <= 15.0:
		add_log("PSIONIK", "🧠 Geisteszustand ist bereits harmonisiert (Koffeinspiegel stabil).")
		return false
	if melange_res >= 5:
		melange_res -= 5
		mental_energy = max_mental_energy
		bio_energy = min(max_bio_energy, bio_energy + 20.0)
		loneliness = max(0.0, loneliness - 35.0)
		vitals_updated.emit()
		add_log("QAHWUN", "☕ Qahwun-Röstung aufgebrüht: Kosmisches Qahwa-Bunn-Elixier durchströmt Najmafars Synapsen! (100% 🧠 Mental, +20% ⚡ Bio, -35% Einsamkeit)!")
		return true
	if water_res < 6 or bio_res < 10:
		add_log("WARNUNG", "⚠️ Für Psionische Katharsis werden 5 ☕ Qahwun (oder 6 💧 Wasser & 10 🌿 Biomasse) benötigt!")
		return false
	consume_water(6)
	bio_res -= 10
	mental_energy = min(max_mental_energy, mental_energy + 38.0)
	loneliness = max(5.0, loneliness - 20.0)
	vitals_updated.emit()
	add_log("PSIONIK", "🧠 Psionische Katharsis: +38% Mentalkraft & Einsamkeit gesenkt (-6 Wasser, -10 Biomasse)!")
	return true

func repair_shuttle_with_alloys() -> bool:
	if not shuttle_unlocked:
		add_log("WARNUNG", "🔒 Noch kein Shuttle an Bord! Befreie zuerst Dr. Tariq Jamals 'Ar-Riḥla' im INSAN-Depot Zeta-9.")
		return false
	if shuttle_hull >= shuttle_max_hull:
		add_log("SHUTTLE", "🚀 %s ist bereits makellos (100%% Hülle)." % shuttle_name)
		return false
	if alloy_res < 8:
		add_log("WARNUNG", "⚠️ 8 🛡️ Legierungen benötigt für Shuttle-Überholung (Aktuell: %d)!" % alloy_res)
		return false
	alloy_res -= 8
	shuttle_hull = shuttle_max_hull
	vitals_updated.emit()
	add_log("SHUTTLE", "🚀 %s generalüberholt: Hülle auf 100%% wiederhergestellt (-8 🛡️ Legierungen)!" % shuttle_name)
	return true

func get_abducted_crew_count() -> int:
	var count: int = 0
	for c in crew:
		if bool(c.get("is_abducted", false)):
			count += 1
	return count

func unlock_jamal_shuttle() -> void:
	shuttle_unlocked = true
	shuttle_ready = true
	shuttle_hull = shuttle_max_hull
	vitals_updated.emit()
	add_log("SHUTTLE", "🚀 AUSSENMISSIONEN FREIGESCHALTET: Die 'Ar-Riḥla' dient jetzt als Najmafars Lande-Shuttle! Entführte Crew [R] kann auf geeigneten Planeten nach 💧 Wasser, 🍖 Nahrung, 🛡️ Legierungen & ⚙️ Tech suchen!")

func start_away_mission(planet_key: String, deposit_id: String, selected_crew_ids: Array[int]) -> bool:
	if not shuttle_unlocked:
		add_log("WARNUNG", "🔒 Außenmission blockiert: Du hast noch kein Shuttle! Befreie zuerst Jamals 'Ar-Riḥla' in der INSAN-Verwahrstelle Zeta-9!")
		return false
	if not shuttle_ready or not active_away_mission.is_empty():
		add_log("WARNUNG", "🚀 Die 'Ar-Riḥla' befindet sich bereits auf einer Außenmission!")
		return false
	if get_abducted_crew_count() <= 0:
		add_log("WARNUNG", "⚠️ Außenteam benötigt: Entführe zuerst mindestens 1 Lebensform auf einem bewohnbaren Planeten [R], damit du sie steuern und auf Mission schicken kannst!")
		return false
	if not planet_dossiers.has(planet_key):
		return false

	var dossier: Dictionary = planet_dossiers[planet_key]
	var deposits: Array = dossier.get("deposits", [])
	var target_dep: Dictionary = {}
	for d in deposits:
		if typeof(d) == TYPE_DICTIONARY and str(d.get("id", "")) == deposit_id:
			target_dep = d
			break
	if target_dep.is_empty():
		add_log("WARNUNG", "Vorkommen nicht gefunden.")
		return false
	if bool(target_dep.get("depleted", false)):
		add_log("WARNUNG", "🔴 Vorkommen '%s' ist bereits vollständig abgebaut!" % str(target_dep.get("name", "Lagerstätte")))
		return false

	var team: Array[Dictionary] = []
	var has_abducted_in_team: bool = false
	for cid in selected_crew_ids:
		for c in crew:
			if int(c.get("id", -1)) == cid:
				team.append(c)
				if bool(c.get("is_abducted", false)):
					has_abducted_in_team = true
				break
		if team.size() >= 3:
			break

	if team.is_empty():
		add_log("WARNUNG", "⚠️ Wähle mindestens 1 Crew-Mitglied für das Außenteam aus!")
		return false
	if not has_abducted_in_team:
		add_log("WARNUNG", "⚠️ Mindestens 1 entführter Symbiont muss am Außeneinsatz teilnehmen!")
		return false

	shuttle_ready = false
	active_away_mission = {
		"planetKey": planet_key,
		"planetName": str(dossier.get("name", "Planet")),
		"depositId": deposit_id,
		"depositName": str(target_dep.get("name", "Oberflächen-Vorkommen")),
		"depositType": str(target_dep.get("type", "")),
		"yieldResource": str(target_dep.get("yieldResource", "alloys")),
		"yieldAmount": int(target_dep.get("yieldAmount", 25)),
		"hazardType": str(target_dep.get("hazardType", "none")),
		"hazardSeverity": str(target_dep.get("hazardSeverity", "none")),
		"team": team,
		"progress": 0.0,
		"duration": 14.0,
		"timer": 14.0,
		"stage": 0
	}

	var t_names: Array[String] = []
	for m in team:
		t_names.append(str(m.get("name", "Crew")))
	add_log("EXPEDITION", "🚀 AUSSENMISSION GESTARTET: 'Ar-Riḥla' dockt mit [%s] ab — Ziel: %s (%s)!" % [
		", ".join(t_names),
		active_away_mission["depositName"],
		active_away_mission["planetName"]
	])
	away_mission_updated.emit(active_away_mission)
	return true

func _process_away_mission(delta: float) -> void:
	if active_away_mission.is_empty():
		return

	var dur: float = max(1.0, float(active_away_mission.get("duration", 14.0)))
	var timer: float = float(active_away_mission.get("timer", dur)) - delta
	active_away_mission["timer"] = timer
	var prog: float = clamp(1.0 - (timer / dur), 0.0, 1.0)
	active_away_mission["progress"] = prog

	var stage: int = int(active_away_mission.get("stage", 0))
	var team: Array = active_away_mission.get("team", [])
	var has_eng: bool = false
	var has_sci: bool = false
	var has_bio: bool = false
	for m in team:
		var rk: String = str(m.get("roleKey", ""))
		if rk == "engineer": has_eng = true
		elif rk == "scientist": has_sci = true
		elif rk == "biologist": has_bio = true

	if prog >= 0.25 and stage == 0:
		active_away_mission["stage"] = 1
		var h_type: String = str(active_away_mission.get("hazardType", "none"))
		var h_sev: String = str(active_away_mission.get("hazardSeverity", "none"))
		if h_type == "thermal" and h_sev != "none":
			if has_eng:
				add_log("EXPEDITION", "🔧 Ingenieur im Außenteam kalibriert Thermal-Schilde — kein Hitzeschaden an Ar-Riḥla!")
			else:
				shuttle_hull = max(15.0, shuttle_hull - 7.0)
				add_log("WARNUNG", "⚠️ Extreme Hitze/Kälte auf %s! Ar-Riḥla Shuttle-Hülle leicht beschädigt (%.0f%%)." % [str(active_away_mission["planetName"]), shuttle_hull])
		elif h_type == "atmosphere" and h_sev != "none":
			if has_bio:
				add_log("EXPEDITION", "🧬 Xenobiologe filtert toxische Sporen — Außenteam sicher!")
			else:
				shuttle_hull = max(15.0, shuttle_hull - 6.0)
				add_log("WARNUNG", "⚠️ Korrosive Atmosphäre greift Landungsstützen an (%.0f%% Shuttle-Hülle)." % shuttle_hull)
		elif h_type == "radiation" and has_sci:
			add_log("EXPEDITION", "🔬 Wissenschaftler dekodiert Quanten-Strahlungsmuster (+50% Tech-Ausbeute)!")
	elif prog >= 0.65 and stage == 1:
		active_away_mission["stage"] = 2
		add_log("EXPEDITION", "⛏️ Außenteam baut '%s' ab und belädt Frachtraum der Ar-Riḥla..." % str(active_away_mission["depositName"]))
	elif prog >= 0.90 and stage == 2:
		active_away_mission["stage"] = 3
		add_log("EXPEDITION", "🚀 Bergung abgeschlossen — Ar-Riḥla zündet Rückkehrtriebwerke zur Najmafar!")

	away_mission_updated.emit(active_away_mission)

	if prog >= 1.0:
		_complete_away_mission()

func _complete_away_mission() -> void:
	var mission: Dictionary = active_away_mission.duplicate(true)
	active_away_mission.clear()
	shuttle_ready = true

	var p_key: String = str(mission.get("planetKey", ""))
	var dep_id: String = str(mission.get("depositId", ""))
	if planet_dossiers.has(p_key):
		var d_dict: Dictionary = planet_dossiers[p_key]
		var deps: Array = d_dict.get("deposits", [])
		for i in range(deps.size()):
			if typeof(deps[i]) == TYPE_DICTIONARY and str(deps[i].get("id", "")) == dep_id:
				deps[i]["depleted"] = true
				break
		d_dict["deposits"] = deps
		planet_dossiers[p_key] = d_dict
		if active_dossier_key == p_key:
			dossier_updated.emit(p_key, d_dict)

	var team: Array = mission.get("team", [])
	var y_res: String = str(mission.get("yieldResource", "alloys"))
	var base_amt: float = float(mission.get("yieldAmount", 25))
	var mult: float = 1.0
	for m in team:
		var rk: String = str(m.get("roleKey", ""))
		if rk == "engineer": mult += 0.35
		elif rk == "biologist" and y_res in ["food", "water"]: mult += 0.35
		elif rk == "scientist" and y_res == "tech": mult += 0.50

	var final_amt: int = int(round(base_amt * mult))
	var p_name: String = str(mission.get("planetName", "Planet"))

	match y_res:
		"water":
			add_water(final_amt)
			add_log("EXPEDITION", "💧 AUSSENMISSION ERFOLGREICH: +%d 💧 Frischwasser von %s durch Ar-Riḥla geborgen!" % [final_amt, p_name])
		"food":
			add_food(final_amt)
			add_log("EXPEDITION", "🍖 AUSSENMISSION ERFOLGREICH: +%d 🍖 Nahrung & Biomaterie von %s eingelagert!" % [final_amt, p_name])
		"alloys":
			alloy_res += final_amt
			add_log("EXPEDITION", "🛡️ AUSSENMISSION ERFOLGREICH: +%d 🛡️ Titan-Legierungen von %s geborgen!" % [final_amt, p_name])
		"tech":
			tech_res += final_amt
			add_log("EXPEDITION", "⚙️ AUSSENMISSION ERFOLGREICH: +%d ⚙️ Hoch-Technologie & Datenkerne von %s geborgen!" % [final_amt, p_name])
		_:
			bio_res += final_amt
			add_log("EXPEDITION", "🌿 AUSSENMISSION ERFOLGREICH: +%d 🌿 Biomasse geborgen!" % final_amt)

	loneliness = max(0.0, loneliness - 8.0)
	vitals_updated.emit()
	away_mission_updated.emit({})

func load_universe_data() -> void:
	var path := "res://data/universe_data.json"
	if not FileAccess.file_exists(path):
		push_warning("[GameState] universe_data.json not found at " + path)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file:
		var parsed = JSON.parse_string(file.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			universe_data = parsed
			systems = parsed.get("systems", [])
			ensure_lore_systems()
			print("[GameState] Loaded universe with %d star systems." % systems.size())

func load_ising_data() -> void:
	var path := "res://data/quantum_ising_cycles.json"
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var parsed = JSON.parse_string(file.get_as_text())
			if typeof(parsed) == TYPE_DICTIONARY:
				ising_dataset = parsed

func ensure_lore_systems() -> void:
	# Curate Sector 1: Lokaler Orion-/Perseus-Sektor (~180 Star Systems) from the loaded templates
	# with real nearby stars (Jann-Imperium), prominent Big Trash cluster, Vora'kith grazing worlds,
	# and 1 single pilgrimage Black Hole inside the dark Star Graveyard.
	var target_count: int = min(180, systems.size())
	if target_count <= 0:
		return

	var sector_systems: Array = []
	for i in range(target_count):
		var raw_sys: Dictionary = (systems[i] as Dictionary).duplicate(true)
		sector_systems.append(raw_sys)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214

	# Curated real neighbor stars for the Jann-Imperium (18 colonies including Sol)
	var jann_colonies: Array[Dictionary] = [
		{"name": "Sol (Erde)", "x": -118.0, "z": -142.0, "star_type": "Yellow Dwarf", "star_col": "0xfde047", "is_sol": true},
		{"name": "Alpha Centauri", "x": -92.0, "z": -125.0, "star_type": "Yellow Dwarf", "star_col": "0xfef08a"},
		{"name": "Sirius", "x": -146.0, "z": -118.0, "star_type": "Blue-White Main Sequence", "star_col": "0xbae6fd"},
		{"name": "Barnards Stern", "x": -102.0, "z": -172.0, "star_type": "Red Dwarf", "star_col": "0xf87171"},
		{"name": "Tau Ceti", "x": -78.0, "z": -160.0, "star_type": "Yellow Dwarf", "star_col": "0xfcd34d"},
		{"name": "Epsilon Eridani", "x": -155.0, "z": -165.0, "star_type": "Orange Dwarf", "star_col": "0xfb923c"},
		{"name": "Procyon", "x": -168.0, "z": -132.0, "star_type": "White Subgiant", "star_col": "0xf8fafc"},
		{"name": "Vega", "x": -132.0, "z": -85.0, "star_type": "Blue-White Main Sequence", "star_col": "0x93c5fd"},
		{"name": "Altair", "x": -84.0, "z": -96.0, "star_type": "White Main Sequence", "star_col": "0xe0f2fe"},
		{"name": "Wolf 359", "x": -142.0, "z": -192.0, "star_type": "Red Dwarf", "star_col": "0xef4444"},
		{"name": "Ross 128", "x": -65.0, "z": -134.0, "star_type": "Red Dwarf", "star_col": "0xfb7185"},
		{"name": "Lalande 21185", "x": -182.0, "z": -155.0, "star_type": "Red Dwarf", "star_col": "0xf87171"},
		{"name": "61 Cygni", "x": -105.0, "z": -205.0, "star_type": "Orange Binary", "star_col": "0xf97316"},
		{"name": "Lacaille 9352", "x": -178.0, "z": -98.0, "star_type": "Red Dwarf", "star_col": "0xfca5a5"},
		{"name": "Luyten 726-8", "x": -62.0, "z": -186.0, "star_type": "Red Dwarf", "star_col": "0xf87171"},
		{"name": "Gliese 581", "x": -125.0, "z": -220.0, "star_type": "Red Dwarf", "star_col": "0xfb7185"},
		{"name": "Neu-Kairo (GNN-Relais)", "x": -52.0, "z": -108.0, "star_type": "Yellow Dwarf", "star_col": "0xfde047"},
		{"name": "Ceres-9 Menagerie-Sektor", "x": -192.0, "z": -62.0, "star_type": "Orange Dwarf", "star_col": "0xfdba74"}
	]

	var big_trash_names: Array[String] = [
		"Schrott-Ring Ost", "Kielwasser-Halde", "Rostnebel-7", "Trümmerfeld IX", "INSAN-Abladeplatz Nord",
		"Wrack-Archipel", "Kabel-Drift", "Altmetall-Gürtel", "Sektor-Deponie 4", "Platin-Halde",
		"Frachter-Friedhof", "Satelliten-Wirbel", "Schrott-Katarakt", "Bergungsfeld Theta", "Metall-Sturm",
		"Zeta-Abfallstrom", "Rumpf-Korridor", "Stahl-Düne", "Sondenschwarm-Endlager", "Hüllen-Labyrinth",
		"Reaktor-Halde", "Kran-Station Null", "Vorläufer-Schutt", "Spanten-Feld", "Kessel-Drift", "Müll-Horizont"
	]

	var vorakith_names: Array[String] = [
		"Kahlschlag-Prime", "Stumpf-Welt IV", "Dürre-Krone", "Knospen-Rand", "Botanik-Kuppel 3",
		"Herbizid-Sperrzone A", "Laub-Leere", "Wurzel-Stille", "Chlorophyll-Null", "Grün-Asche",
		"Vora-Weide Nord", "Saat-Refugium", "Qahwun-Plantage 7", "Pollen-Sturm", "Sporen-Sektor",
		"Kahl-M-19", "Kaffee-Orbit", "Frucht-Bruch", "Blatt-Verlust", "Öko-Narbe",
		"Treibhaus-Station II", "Keim-Grenzland", "Gift-Nebel Süd", "Myzel-Ring", "Nektar-Drift"
	]

	var graveyard_names: Array[String] = [
		"Asche-Zwerg I", "Kaltstern-Bogen", "Stiller Weißer", "Dunkel-Pilgerpfad", "Horizont-Wacht",
		"Schatten-Orbit", "Erloschene Krone", "Graviton-Schwelle", "Nacht-Relikt", "Bleichstern-9",
		"Kühle Singularität", "Staub-Mönch", "Ruhe-Sektor", "Dämmer-Anker"
	]

	var jann_idx: int = 1 # 0 is Sol -> ID 2
	var trash_idx: int = 0
	var vora_idx: int = 0
	var grave_idx: int = 0

	for i in range(sector_systems.size()):
		var sys: Dictionary = sector_systems[i]
		var sid: int = int(sys.get("id", i))
		sys["id"] = sid
		sys["trashDensity"] = 0.0
		sys["vorakithStripped"] = false
		sys["isBlackHole"] = false
		sys["isCoreAnchor"] = false
		sys["isInsanDepot"] = false
		sys["storyAnchor"] = ""
		sys["y"] = rng.randf_range(-58.0, 58.0)

		if sid == 0:
			# The ONLY stellar Black Hole in Sector 1 (Pilgrimage Shrine of Children of Event Horizon)
			sys["name"] = "Der Stille Horizont (Schwarzes Loch)"
			sys["sectorId"] = "region_event_horizon"
			sys["sectorName"] = "Sternenfriedhof (Ereignishorizont)"
			sys["x"] = 22.0
			sys["y"] = -28.0
			sys["z"] = -278.0
			sys["isCoreAnchor"] = true
			sys["isBlackHole"] = true
			sys["storyAnchor"] = "event_horizon_shrine"
			sys["star"] = {"type": "Black Hole", "size": 16.0, "color": "0x7c3aed"}
		elif sid == 1:
			sys["name"] = "Perseus-Rand"
			sys["sectorId"] = "region_perseus_insan"
			sys["sectorName"] = "Perseus-Rand & INSAN-Zone"
			sys["x"] = -195.0
			sys["y"] = 18.0
			sys["z"] = 145.0
			sys["storyAnchor"] = "start"
		elif sid == 2:
			# Sol (Erde) - Kessler Syndrome Orbital Debris Belt!
			sys["name"] = "Sol (Erde)"
			sys["sectorId"] = "region_jann_imperium"
			sys["sectorName"] = "Jann-Imperium (Sol-Sektor)"
			sys["x"] = -118.0
			sys["y"] = 0.0
			sys["z"] = -142.0
			sys["trashDensity"] = 0.85
			sys["storyAnchor"] = "earth"
			sys["star"] = {"type": "Yellow Dwarf", "size": 13.0, "color": "0xfde047"}
		elif sid == 77:
			sys["name"] = "INSAN-Verwahrstelle Zeta-9"
			sys["sectorId"] = "region_perseus_insan"
			sys["sectorName"] = "Perseus-Rand & INSAN-Zone"
			sys["x"] = -75.0
			sys["y"] = -14.0
			sys["z"] = 95.0
			sys["trashDensity"] = 0.45
			sys["isInsanDepot"] = true
			sys["storyAnchor"] = "insan_depot"
			var pls: Array = sys.get("planets", [])
			if pls.is_empty():
				pls.append({
					"name": "Schrott-Gürtel Alpha-9",
					"type": "Rocky",
					"size": 3.4,
					"distance": 24.0,
					"color": "0x64748b",
					"temp": "+14°C (Abgeschirmte Schrottwerft)",
					"atmos": "Industrielle Werksluft & Subraum-Störfelder",
					"bio": "Keine (Autonome INSAN-Werft)",
					"species": {"hasSentient": false, "techLevel": "Spacefaring", "name": "INSAN-Bürokratie"}
				})
				sys["planets"] = pls
		elif sid == 104:
			# Valeria's Gas-Giant Cloud-Diving Rescue System
			sys["name"] = "Jovianischer Wirbel (Valeria-Notruf)"
			sys["sectorId"] = "region_perseus_insan"
			sys["sectorName"] = "Perseus-Rand & INSAN-Zone"
			sys["x"] = -120.0
			sys["y"] = 32.0
			sys["z"] = 22.0
			sys["storyAnchor"] = "valeria"
			sys["star"] = {"type": "Orange Dwarf", "size": 12.0, "color": "0xfb923c"}
			sys["planets"] = [
				{
					"name": "Sturmriese Boreas-IV",
					"type": "Gas Giant",
					"size": 7.6,
					"distance": 24.0,
					"color": "0xd97706",
					"temp": "-135°C (Cloud-Diving-Zone)",
					"atmos": "Superdichte Wasserstoff-Wirbel & Stratosphären-Böen",
					"bio": "Aktives Cloud-Diving-Notrufsignal geortet (Valeria)"
				},
				{
					"name": "Boreas-Beobachtungsfels",
					"type": "Ice",
					"size": 2.4,
					"distance": 42.0,
					"color": "0x93c5fd"
				}
			]
		elif sid == 120:
			# Big Trash Core — Recycling Organization & Der Anleiter
			sys["name"] = "Big Trash Kern (ReClaim-9)"
			sys["sectorId"] = "region_big_trash"
			sys["sectorName"] = "Big Trash (Schrottcluster)"
			sys["x"] = 122.0
			sys["y"] = 24.0
			sys["z"] = 124.0
			sys["trashDensity"] = 1.0
			sys["storyAnchor"] = "anleiter"
			sys["star"] = {"type": "Orange Dwarf", "size": 11.5, "color": "0xf59e0b"}
		elif sid == 142:
			# Vora'kith Qahwun & Herbicide Research Station
			sys["name"] = "Bio-Station Veridia (Qahwun-Labor)"
			sys["sectorId"] = "region_vorakith"
			sys["sectorName"] = "Vora'kith-Weidegründe"
			sys["x"] = 164.0
			sys["y"] = -22.0
			sys["z"] = -84.0
			sys["vorakithStripped"] = true
			sys["storyAnchor"] = "vorakith"
			sys["star"] = {"type": "Yellow Dwarf", "size": 12.0, "color": "0x86efac"}
			sys["planets"] = [
				{
					"name": "Veridia-Prime (Kahlgefressen)",
					"type": "Habitable",
					"size": 4.2,
					"distance": 26.0,
					"color": "0x65a30d",
					"temp": "+22°C (Öko-Notstand)",
					"atmos": "Sauerstoff abfallend — 88% der Flora durch Vora'kith abgetragen",
					"bio": "Fauna unberührt; Forschungsstation im Orbit (Herbizid- & Qahwun-Tests)"
				},
				{
					"name": "Veridia-Botanikring",
					"type": "Rocky",
					"size": 2.6,
					"distance": 44.0,
					"color": "0x64748b"
				}
			]
		elif sid == 165:
			# Extremely bright Blue Supergiant — Stranded Children of Event Horizon Monk
			sys["name"] = "Helios-Brennspiegel (Strahlungs-Falle)"
			sys["sectorId"] = "region_event_horizon"
			sys["sectorName"] = "Sternenfriedhof (Ereignishorizont)"
			sys["x"] = -24.0
			sys["y"] = 42.0
			sys["z"] = -206.0
			sys["storyAnchor"] = "monk"
			sys["star"] = {"type": "Blue Supergiant", "size": 20.0, "color": "0x38bdf8"}
		elif sid >= 3 and sid <= 19 and jann_idx < jann_colonies.size():
			# Remaining 17 real neighbor stars of the Jann-Imperium
			var col_def: Dictionary = jann_colonies[jann_idx]
			jann_idx += 1
			sys["name"] = str(col_def.get("name", "Jann-Kolonie"))
			sys["sectorId"] = "region_jann_imperium"
			sys["sectorName"] = "Jann-Imperium (Sol-Sektor)"
			sys["x"] = float(col_def.get("x", -120.0))
			sys["z"] = float(col_def.get("z", -135.0))
			sys["star"] = {
				"type": str(col_def.get("star_type", "Yellow Dwarf")),
				"size": rng.randf_range(9.5, 13.5),
				"color": str(col_def.get("star_col", "0xfde047"))
			}
		elif sid >= 20 and sid <= 45:
			# Big Trash Cluster (~26 systems with rising trashDensity toward center (118, 118))
			var ang_t: float = rng.randf() * TAU
			var dist_t: float = sqrt(rng.randf()) * 116.0
			var tx: float = 118.0 + cos(ang_t) * dist_t
			var tz: float = 118.0 + sin(ang_t) * dist_t
			var density: float = clamp(1.0 - (dist_t / 135.0), 0.35, 0.96)
			sys["name"] = big_trash_names[trash_idx % big_trash_names.size()]
			trash_idx += 1
			sys["sectorId"] = "region_big_trash"
			sys["sectorName"] = "Big Trash (Schrottcluster)"
			sys["x"] = tx
			sys["z"] = tz
			sys["trashDensity"] = density
		elif sid >= 46 and sid <= 70:
			# Vora'kith Grazing Grounds (~25 systems)
			var ang_v: float = rng.randf() * TAU
			var dist_v: float = sqrt(rng.randf()) * 104.0
			sys["name"] = vorakith_names[vora_idx % vorakith_names.size()]
			vora_idx += 1
			sys["sectorId"] = "region_vorakith"
			sys["sectorName"] = "Vora'kith-Weidegründe"
			sys["x"] = 158.0 + cos(ang_v) * dist_v
			sys["z"] = -82.0 + sin(ang_v) * dist_v
			sys["vorakithStripped"] = true
		elif sid >= 71 and sid <= 88 and sid != 77:
			# Perseus-Rand & INSAN-Zone (~17 systems around start & Zeta-9)
			var ang_p: float = rng.randf() * TAU
			var dist_p: float = rng.randf_range(26.0, 98.0)
			sys["sectorId"] = "region_perseus_insan"
			sys["sectorName"] = "Perseus-Rand & INSAN-Zone"
			sys["x"] = -145.0 + cos(ang_p) * dist_p
			sys["z"] = 115.0 + sin(ang_p) * dist_p
			sys["trashDensity"] = 0.25 if dist_p < 55.0 else 0.10
		elif sid >= 89 and sid <= 102:
			# Dark Star Graveyard around the 1 Black Hole (Brown / White Dwarfs only — NO extra Black Holes!)
			var ang_g: float = rng.randf() * TAU
			var dist_g: float = rng.randf_range(24.0, 86.0)
			sys["name"] = graveyard_names[grave_idx % graveyard_names.size()]
			grave_idx += 1
			sys["sectorId"] = "region_event_horizon"
			sys["sectorName"] = "Sternenfriedhof (Ereignishorizont)"
			sys["x"] = 22.0 + cos(ang_g) * dist_g
			sys["z"] = -268.0 + sin(ang_g) * dist_g
			var is_white_dwarf: bool = (grave_idx % 2 == 0)
			sys["star"] = {
				"type": "White Dwarf" if is_white_dwarf else "Brown Dwarf",
				"size": 7.5 if is_white_dwarf else 8.5,
				"color": "0xc4b5fd" if is_white_dwarf else "0x7f1d1d"
			}
		else:
			# Open Orion Frontier bridging all 5 Lore Regions cleanly so jumps always connect
			var fx: float = rng.randf_range(-295.0, 295.0)
			var fz: float = rng.randf_range(-305.0, 255.0)
			sys["sectorId"] = "region_frontier"
			sys["sectorName"] = "Unkartierter Orion-Raum"
			sys["x"] = fx
			sys["z"] = fz
			# Gradual trash spill near Big Trash border!
			var dist_trash: float = Vector2(fx, fz).distance_to(Vector2(118.0, 118.0))
			if dist_trash < 170.0:
				sys["trashDensity"] = clamp(0.45 * (1.0 - (dist_trash - 115.0) / 55.0), 0.15, 0.40)

		# Ensure no accidental extra Black Holes anywhere except ID 0
		if sid != 0 and typeof(sys.get("star")) == TYPE_DICTIONARY:
			var st: Dictionary = sys["star"]
			if str(st.get("type", "")).to_lower().contains("black hole"):
				st["type"] = "Red Dwarf"
				st["color"] = "0xf87171"

		sector_systems[i] = sys

	systems = sector_systems

func get_current_system() -> Dictionary:
	for sys in systems:
		if int(sys.get("id", -1)) == current_system_id:
			return sys
	if systems.size() > current_system_id and current_system_id >= 0:
		return systems[current_system_id]
	if systems.size() > 0:
		return systems[0]
	return {
		"id": 1,
		"name": "Perseus-Rand",
		"star": {"type": "Red Dwarf", "size": 10.0, "color": "0xff6b6b"},
		"planets": []
	}

func get_insan_depot_system() -> Dictionary:
	for sys in systems:
		if sys.get("isInsanDepot", false) or String(sys.get("name", "")).contains("INSAN"):
			return sys
	return {}

func make_planet_key(body_name: String) -> String:
	return "%d_%s" % [current_system_id, body_name]

func is_planet_scanned(planet_key: String) -> bool:
	return bool(scanned_planets.get(planet_key, false))

func is_planet_depleted(planet_key: String) -> bool:
	return bool(depleted_planets.get(planet_key, false))

func is_wreck_salvaged(wreck_key: String) -> bool:
	return bool(salvaged_wrecks.get(wreck_key, false))

func mark_wreck_salvaged(wreck_key: String) -> void:
	salvaged_wrecks[wreck_key] = true

func mark_planet_scanned(planet_key: String, dossier: Dictionary) -> void:
	scanned_planets[planet_key] = true
	planet_dossiers[planet_key] = dossier
	active_dossier_key = planet_key
	dossier_updated.emit(planet_key, dossier)

func mark_planet_depleted(planet_key: String) -> void:
	depleted_planets[planet_key] = true
	if planet_dossiers.has(planet_key):
		var d: Dictionary = planet_dossiers[planet_key]
		d["depleted"] = true
		planet_dossiers[planet_key] = d
		if active_dossier_key == planet_key:
			dossier_updated.emit(planet_key, d)

func _extract_temp_celsius(temp_str: String) -> float:
	var regex := RegEx.new()
	regex.compile("([+-]?\\d+)")
	var m: RegExMatch = regex.search(temp_str)
	if m:
		return float(m.get_string(1))
	return 20.0

func get_or_create_planet_dossier(planet_key: String, p_data: Dictionary, is_moon: bool = false) -> Dictionary:
	if planet_dossiers.has(planet_key):
		var existing: Dictionary = planet_dossiers[planet_key]
		existing["depleted"] = is_planet_depleted(planet_key)
		return existing

	var p_name: String = str(p_data.get("name", "Unbekannter Himmelskörper"))
	var p_type: String = str(p_data.get("type", "Kratermond" if is_moon else "Rocky"))
	var h: int = abs(planet_key.hash())

	var atmos: String = str(p_data.get("atmos", ""))
	var temp: String = str(p_data.get("temp", ""))
	var bio: String = str(p_data.get("bio", ""))
	var res: String = str(p_data.get("res", ""))

	if atmos == "":
		if p_type == "Habitable":
			atmos = "Stickstoff & Sauerstoff (Klasse M)" if (h % 2 == 0) else "Dichte Bio-Aerosole & Wasserdampf"
		elif p_type == "Gas Giant":
			atmos = "Superdichtes Wasserstoff- & Helium-Band"
		elif p_type in ["Ice", "Eismond"]:
			atmos = "Dünner Kryo-Stickstoff & Methandunst"
		else:
			atmos = "Dünnes CO2-Vakuum" if (h % 2 == 0) else "Schwefeldioxid & Argon"

	if temp == "":
		if p_type == "Habitable":
			temp = "+%d°C (Gemäßigt)" % (14 + (h % 14))
		elif p_type == "Gas Giant":
			temp = "-%d°C" % (125 + (h % 50))
		elif p_type in ["Ice", "Eismond"]:
			temp = "-%d°C (Kryogen)" % (160 + (h % 60))
		else:
			if h % 4 == 0:
				temp = "%s%d°C (Tolerierbar mit Schutzanzug)" % [("+" if (h % 2 == 0) else "-"), 18 + (h % 28)]
			else:
				temp = "%s%d°C (Extrem)" % [("+" if (h % 2 == 0) else "-"), 110 + (h % 380)]

	var temp_c: float = _extract_temp_celsius(temp)
	var is_extreme_temp: bool = (temp_c > 58.0 or temp_c < -75.0) and p_type != "Vorläufer-Konstrukt"
	var can_support_outpost: bool = (not is_moon) and (p_type in ["Rocky", "Desert"]) and (not is_extreme_temp) and (h % 4 == 0)

	var cur_sys_for_dossier: Dictionary = get_current_system()
	var is_vorakith_region: bool = bool(cur_sys_for_dossier.get("vorakithStripped", false))
	var sys_trash_density: float = float(cur_sys_for_dossier.get("trashDensity", 0.0))

	if bio == "":
		if p_type == "Habitable":
			if is_vorakith_region:
				var stripped_pct: int = 76 + (h % 19)
				bio = "⚠️ Vora'kith-Kahlschlag: %d%% der Flora & Wälder abgetragen — Fauna völlig unberührt!" % stripped_pct
			else:
				bio = "Biolumineszierendes Xeno-Ökosystem & intelligente Signale"
		elif can_support_outpost:
			bio = "Abgeschirmte Oberflächen-Forschungsstation (Kuppelsiedlung)"
		elif p_type == "Gas Giant":
			bio = "Schwebende Aero-Plankton-Kolonien" if (h % 3 == 0) else "Keine festen Bio-Signaturen"
		else:
			bio = "Extremophile Kristall-Flechten" if (h % 2 == 0) else "Steriles Mineralgestein"
	if sys_trash_density >= 0.75 and not is_moon and not bio.contains("Schrott"):
		bio += "  •  🛰️ Extrem dichter Orbital-Schrottgürtel"

	var tech_level: String = ""
	var raw_sp = p_data.get("species", null)
	if typeof(raw_sp) == TYPE_DICTIONARY:
		tech_level = str(raw_sp.get("techLevel", ""))

	# Strict orbital Bio-Siphon [E] preview (NEVER grants Food/Water/Tech/Alloys from orbit!)
	if p_type == "Habitable":
		res = "Orbital-Siphon [E]: 🌿 Biomasse & 💎 Silizium  •  Oberfläche (Shuttle): 🍖 Nahrung, 💧 Wasser" + (", ⚙️ Tech" if tech_level in ["Industrial", "Spacefaring", "Hyper-Advanced", "Automated Bureaucracy"] else "")
	elif p_type in ["Ice", "Eismond"]:
		res = "Orbital-Siphon [E]: 💎 Silizium & 🌿 Biomasse  •  Oberfläche (Shuttle): 💧 Eiskern-Wasser"
	elif p_type == "Gas Giant":
		res = "Orbital-Siphon [E]: 🌿 Aero-Plankton (Biomasse)  •  ⚠️ Keine Landezone für Nahrung/Tech/Legierungen"
	elif p_type == "Desert":
		res = "Orbital-Siphon [E]: 💎 Silizium & ☕ Qahwun-Bohnen  •  Oberfläche (Shuttle): 🛡️ Legierungen"
	elif p_type == "Vorläufer-Konstrukt" or p_type == "custom":
		res = "Orbital-Siphon [E]: 💎 Silizium  •  Oberfläche (Shuttle): ⚙️ Tech & 🛡️ Legierungen"
	else:
		res = "Orbital-Siphon [E]: 💎 Silizium & 🌿 Biomasse  •  Oberfläche (Shuttle): 🛡️ Titan-Legierungen"

	var candidates: Array = []
	var is_habitable_or_construct: bool = (p_type == "Habitable" or p_type == "Vorläufer-Konstrukt")

	if is_habitable_or_construct or can_support_outpost:
		if typeof(raw_sp) == TYPE_DICTIONARY and raw_sp.has("candidates"):
			var raw_cands: Array = raw_sp.get("candidates", [])
			for c in raw_cands:
				if typeof(c) == TYPE_DICTIONARY:
					candidates.append(c.duplicate())
					candidates[candidates.size() - 1]["is_abducted"] = true

		if candidates.is_empty():
			var count: int = 2 if p_type == "Habitable" else 1
			for c_i in range(count):
				var ch: int = abs((h + c_i * 97) * 31)
				var f_name: String = PROCEDURAL_FIRST_NAMES[ch % PROCEDURAL_FIRST_NAMES.size()]
				var l_name: String = PROCEDURAL_LAST_NAMES[(ch / 7) % PROCEDURAL_LAST_NAMES.size()]
				var sp_name: String = PROCEDURAL_SPECIES[(ch / 13) % PROCEDURAL_SPECIES.size()]
				var role_dict: Dictionary = PROCEDURAL_ROLES[(ch / 19) % PROCEDURAL_ROLES.size()]
				candidates.append({
					"id": 200 + (ch % 8000),
					"name": "%s %s" % [f_name, l_name],
					"species": sp_name,
					"role": role_dict["roleName"],
					"roleKey": role_dict["role"],
					"is_abducted": true,
					"buffDesc": role_dict["buffDesc"],
					"station": "Synapsen-Deck",
					"stress": 10.0
				})
		if can_support_outpost and not bio.contains("Forschungsstation") and not bio.contains("Kuppel") and not bio.contains("Siedlung"):
			bio = "%s (Abgeschirmte Forschungs-Kuppel aktiv)" % bio
	else:
		candidates.clear()

	# Build Planet-Specific Surface Deposits (ONLY obtainable via Shuttle + Crew Away Missions!)
	var deposits: Array = []
	if p_type == "Gas Giant" or p_type == "Gefangener Stern" or p_type == "Plasma-Wirbel":
		# Strictly NO food, NO tech, NO alloys, NO solid surface landings on Gas Giants!
		deposits.clear()
	elif p_type == "Habitable":
		deposits.append({
			"id": "dep_%d_food" % h,
			"name": "Biolumineszenter Xeno-Hain",
			"type": "xeno_grove",
			"desc": "Dichte organische Früchte & nährstoffreiche Flora.",
			"yieldResource": "food",
			"yieldAmount": 48 + (h % 22),
			"hazardType": "atmosphere",
			"hazardSeverity": "low",
			"depleted": false
		})
		deposits.append({
			"id": "dep_%d_water" % h,
			"name": "Tiefes Grundwasser-Reservoir",
			"type": "subsurface_water",
			"desc": "Kristallklare Süßwasser-Kavernen unter der Oberfläche.",
			"yieldResource": "water",
			"yieldAmount": 52 + (h % 26),
			"hazardType": "none",
			"hazardSeverity": "none",
			"depleted": false
		})
		if tech_level in ["Industrial", "Spacefaring", "Hyper-Advanced", "Automated Bureaucracy"] or candidates.size() > 0:
			deposits.append({
				"id": "dep_%d_tech" % h,
				"name": "Hoch-Technologie Forschungsanlage / Raumhafen",
				"type": "ruins",
				"desc": "Hochentwickelte Quanten-Schaltkreise & isolierte Datenkerne.",
				"yieldResource": "tech",
				"yieldAmount": 22 + (h % 14),
				"hazardType": "radiation",
				"hazardSeverity": "moderate",
				"depleted": false
			})
	elif p_type in ["Ice", "Eismond"]:
		deposits.append({
			"id": "dep_%d_ice" % h,
			"name": "Subglazialer Eiskern-Ozean",
			"type": "subsurface_water",
			"desc": "Reines gefrorenes Trinkwasser tief unter der Eiskruste.",
			"yieldResource": "water",
			"yieldAmount": 55 + (h % 30),
			"hazardType": "thermal",
			"hazardSeverity": "moderate",
			"depleted": false
		})
	elif p_type == "Vorläufer-Konstrukt" or p_type == "custom":
		deposits.append({
			"id": "dep_%d_tech" % h,
			"name": "Antiker Datenkern / Frachtsektion",
			"type": "derelict_cache",
			"desc": "Intakte Hyper-Technologie & Quantenprozessoren.",
			"yieldResource": "tech",
			"yieldAmount": 26 + (h % 14),
			"hazardType": "radiation",
			"hazardSeverity": "moderate",
			"depleted": false
		})
		deposits.append({
			"id": "dep_%d_alloy" % h,
			"name": "Verstärkte Struktur-Platten",
			"type": "geothermal_vent",
			"desc": "Bergungsfähige Titan-Chitin-Legierungen.",
			"yieldResource": "alloys",
			"yieldAmount": 22 + (h % 12),
			"hazardType": "thermal",
			"hazardSeverity": "low",
			"depleted": false
		})
	else:
		# Rocky, Desert, Vulkanmond, Kratermond -> Alloys (and Tech ONLY if technologically advanced/outpost!)
		deposits.append({
			"id": "dep_%d_alloy" % h,
			"name": "Geothermisches Titan- & Erzfeld" if temp_c > 80.0 else "Schwere Titan-Erzader",
			"type": "geothermal_vent",
			"desc": "Hochfeste Metall-Legierungen für Hülle & Shuttle-Panzerung.",
			"yieldResource": "alloys",
			"yieldAmount": 24 + (h % 18),
			"hazardType": "thermal" if (temp_c > 80.0 or temp_c < -80.0) else "none",
			"hazardSeverity": "moderate" if (temp_c > 80.0 or temp_c < -80.0) else "none",
			"depleted": false
		})
		if can_support_outpost or tech_level in ["Industrial", "Spacefaring", "Hyper-Advanced", "Automated Bureaucracy"]:
			deposits.append({
				"id": "dep_%d_tech" % h,
				"name": "Abgeschirmtes Orbital-/Kuppel-Datenzentrum",
				"type": "ruins",
				"desc": "Fortschrittliche Elektronik & Archivkerne der Stations-Betreiber.",
				"yieldResource": "tech",
				"yieldAmount": 18 + (h % 12),
				"hazardType": "radiation",
				"hazardSeverity": "low",
				"depleted": false
			})

	# Ancient Surface Ruins on ~42% of solid worlds (never on Gas Giants!)
	var has_ancient_ruins: bool = false
	var ruins_title: String = ""
	var is_solid_world: bool = not (p_type in ["Gas Giant", "Gefangener Stern", "Plasma-Wirbel"])
	if is_solid_world and ((h % 100) < 42 or p_type == "Vorläufer-Konstrukt"):
		has_ancient_ruins = true
		var ruin_variants: Array[String] = [
			"Versunkene Vorläufer-Zitadelle",
			"Verlassenes Kolonie-Archiv",
			"Uralter Monolith-Tempel",
			"Abgestürztes Fracht-Relikt"
		]
		ruins_title = ruin_variants[h % ruin_variants.size()]
		var already_has_ruin_dep: bool = false
		for dep_item in deposits:
			if typeof(dep_item) == TYPE_DICTIONARY and str((dep_item as Dictionary).get("id", "")).ends_with("_ruins"):
				already_has_ruin_dep = true
				break
		if not already_has_ruin_dep:
			var ruin_yield_res: String = "tech" if (h % 2 == 0) else "alloys"
			deposits.append({
				"id": "dep_%d_ruins" % h,
				"name": "🏛️ %s" % ruins_title,
				"type": "ruins",
				"desc": "Uralte Oberflächen-Ruinen mit seltenen Artefakten & Strukturplatten (Shuttle-Bergung).",
				"yieldResource": ruin_yield_res,
				"yieldAmount": (16 + (h % 12)) if ruin_yield_res == "tech" else (24 + (h % 16)),
				"hazardType": "radiation" if (h % 3 == 0) else "none",
				"hazardSeverity": "low",
				"depleted": false
			})
		res += "  •  🏛️ Ruinen geortet (%s)" % ruins_title

	var dossier := {
		"key": planet_key,
		"name": p_name,
		"type": p_type,
		"isMoon": is_moon,
		"atmos": atmos,
		"temp": temp,
		"tempC": temp_c,
		"bio": bio,
		"res": res,
		"techLevel": tech_level,
		"hasRuins": has_ancient_ruins,
		"ruinsName": ruins_title,
		"candidates": candidates,
		"deposits": deposits,
		"depleted": is_planet_depleted(planet_key)
	}
	planet_dossiers[planet_key] = dossier
	return dossier

func get_bio_harvest_multiplier() -> float:
	var mult: float = 1.35 if is_mutation_purchased("organic_siphon") else 1.0
	for c in crew:
		if str(c.get("roleKey", "")) == "biologist":
			mult += 0.25
	return mult

func get_silicon_harvest_multiplier() -> float:
	var mult: float = 1.35 if is_mutation_purchased("organic_siphon") else 1.0
	for c in crew:
		if str(c.get("roleKey", "")) == "engineer":
			mult += 0.25
	return mult

func get_thrust_energy_multiplier() -> float:
	var mult: float = 0.7 if is_mutation_purchased("vector_tentacles") else 1.0
	for c in crew:
		if str(c.get("roleKey", "")) == "navigator":
			mult *= 0.8
	return mult

func get_psi_damage_multiplier() -> float:
	var mult: float = 1.0
	if is_mutation_purchased("telepathic_focus"):
		mult += 0.35
	for c in crew:
		if str(c.get("roleKey", "")) == "psion":
			mult += 0.20
	return mult

func apply_combat_damage(raw_amount: float, source_label: String = "Feindfeuer") -> void:
	var armor_mult: float = 0.75 if is_mutation_purchased("chitin_armor") else 1.0
	var dmg: float = max(1.0, raw_amount * armor_mult)
	health -= dmg
	if health <= 0.0:
		health = max_health * 0.45
		bio_energy = max(15.0, bio_energy - 12.0)
		mental_energy = max(15.0, mental_energy - 8.0)
		add_log("NOTFALL", "🚨 CHITIN-NOTSTASIS: Hülle gegen %s kollabiert — Notfall-Regeneration aktiviert (45%% ❤️ Hülle)!" % source_label)
		player_emergency_revived.emit()
	vitals_updated.emit()

func get_system_by_id(sys_id: int) -> Dictionary:
	for raw in systems:
		if typeof(raw) == TYPE_DICTIONARY and int((raw as Dictionary).get("id", -1)) == sys_id:
			return raw as Dictionary
	return {}

func get_max_warp_range() -> float:
	var rng: float = 85.0
	if jamal_ship_liberated:
		rng += 45.0
	if is_mutation_purchased("telepathic_focus"):
		rng += 40.0
	if is_mutation_purchased("vector_tentacles"):
		rng += 35.0
	for c in crew:
		var r_key: String = str(c.get("roleKey", ""))
		if r_key == "navigator" or r_key == "psion":
			rng += 20.0
	return rng

func get_distance_between_systems(from_id: int, to_id: int) -> float:
	var s_from: Dictionary = get_system_by_id(from_id)
	var s_to: Dictionary = get_system_by_id(to_id)
	if s_from.is_empty() or s_to.is_empty():
		return 0.0
	var p1 := Vector2(float(s_from.get("x", 0.0)), float(s_from.get("z", 0.0)))
	var p2 := Vector2(float(s_to.get("x", 0.0)), float(s_to.get("z", 0.0)))
	return p1.distance_to(p2)

func get_warp_cost_for_distance(dist_ly: float) -> Dictionary:
	var ratio: float = clamp(dist_ly / 85.0, 0.15, 2.2)
	var b_cost: float = round(9.0 + ratio * 13.0)
	var m_mult: float = 0.75 if is_mutation_purchased("telepathic_focus") else 1.0
	var m_cost: float = round((7.0 + ratio * 10.0) * m_mult)
	return {
		"bio": b_cost,
		"mental": m_cost
	}

func warp_to_system(target_id: int) -> void:
	if target_id == current_system_id:
		return
	var dist_ly: float = get_distance_between_systems(current_system_id, target_id)
	var max_rng: float = get_max_warp_range()
	if dist_ly > max_rng + 0.5:
		add_log("WARNUNG", "⚠️ Ziel außerhalb der Sprungreichweite (%.0f Lj > %.0f Lj)! Wähle ein Zwischensystem im grünen Kreis [M]!" % [dist_ly, max_rng])
		return

	var costs: Dictionary = get_warp_cost_for_distance(dist_ly)
	var warp_bio_cost: float = float(costs.get("bio", 18.0))
	var warp_mental_cost: float = float(costs.get("mental", 14.0))
	if bio_energy < warp_bio_cost or mental_energy < warp_mental_cost:
		add_log("WARNUNG", "⚠️ Raumfaltung blockiert! Benötigt %.0f ⚡ Bio-Energie & %.0f 🧠 Mentalkraft (Tanke an Asteroiden, Wracks oder Planeten auf!)" % [warp_bio_cost, warp_mental_cost])
		return

	bio_energy = max(0.0, bio_energy - warp_bio_cost)
	mental_energy = max(0.0, mental_energy - warp_mental_cost)
	current_system_id = target_id
	if not visited_system_ids.has(target_id):
		visited_system_ids.append(target_id)
	locked_target = null
	nearest_interactable = null
	active_dossier_key = ""
	is_map_open = false
	var sys: Dictionary = get_current_system()
	vitals_updated.emit()
	add_log("NAV", "🌀 Quantenfeld über %.0f Lj gefaltet (-%.0f ⚡ Bio, -%.0f 🧠 Mental): Ankunft in %s." % [dist_ly, warp_bio_cost, warp_mental_cost, str(sys.get("name", "Unbekannt"))])
	system_changed.emit(current_system_id, sys)

func reset_to_new_game() -> void:
	max_health = 100.0
	health = max_health
	max_bio_energy = 100.0
	bio_energy = max_bio_energy
	max_mental_energy = 100.0
	mental_energy = max_mental_energy
	loneliness = 45.0
	bio_res = 0
	silicon_res = 0
	water_res = 35
	food_res = 40
	alloy_res = 10
	tech_res = 0
	melange_res = 0
	_water_accum = 35.0
	_food_accum = 40.0
	shuttle_unlocked = false
	shuttle_ready = true
	shuttle_hull = shuttle_max_hull
	active_away_mission.clear()
	for k in mutations.keys():
		mutations[k]["purchased"] = false
	max_crew_capacity = 4
	crew = [crew[0]] if crew.size() > 0 else []
	current_system_id = 1
	visited_system_ids = [1]
	scanned_planets.clear()
	depleted_planets.clear()
	salvaged_wrecks.clear()
	planet_dossiers.clear()
	active_dossier_key = ""
	jamal_decoy_revealed = false
	jamal_ship_liberated = false
	voyager_scanned = false
	voyager_liberated = false
	combat_kills = 0
	locked_target = null
	nearest_interactable = null
	is_map_open = false
	vitals_updated.emit()
	system_changed.emit(current_system_id, get_current_system())

func add_log(category: String, message: String) -> void:
	print("[%s] %s" % [category, message])
	log_added.emit(category, message)

func set_locked_target(target: Node3D) -> void:
	locked_target = target
	if target:
		add_log("SENSOR", "🎯 Ziel erfasst: %s" % target.get_meta("display_name", target.name))
	target_locked_changed.emit(locked_target)
