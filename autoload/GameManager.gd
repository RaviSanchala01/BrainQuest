extends Node
## Player progress, currencies, daily challenge, login calendar and JSON save.

signal currency_changed
signal progress_changed
signal settings_changed

const SAVE_PATH := "user://save_data.json"
const LEVELS_PATH := "res://data/levels.json"
const SAVE_VERSION := 1

const VEHICLES := {
	"patrol_suv": {"name": "Patrol SUV", "price": 0, "currency": "coins", "capacity_bonus": 0},
	"swat_truck": {"name": "SWAT Armored Truck", "price": 1500, "currency": "coins", "capacity_bonus": 0},
	"undercover": {"name": "Undercover Interceptor", "price": 3000, "currency": "coins", "capacity_bonus": 0},
	"chopper": {"name": "Police Chopper", "price": 60, "currency": "gems", "capacity_bonus": 0},
}

# --- Saved state -----------------------------------------------------------
var coins: int = 150
var gems: int = 10
var iq_score: int = 100
var hints: int = 3
var unlocked_level: int = 1
var level_stars: Dictionary = {}          # "1" -> 3
var equipped_vehicle: String = "patrol_suv"
var owned_vehicles: Array[String] = ["patrol_suv"]
var sound_on: bool = true
var no_ads: bool = false
var is_payer: bool = false
var rated: bool = false
var first_play_unix: int = 0
var levels_played: int = 0              # completed plays (wins), used for ad / review pacing
var losses_in_row: int = 0
var daily: Dictionary = {"last_done": "", "streak": 0, "best": 0, "claimed_milestones": []}
var login: Dictionary = {"last_date": "", "day": 0}
var stats: Dictionary = {"escort_wins": 0, "trick_wins": 0, "daily_wins": 0, "fails": 0, "hints_used": 0}

# --- Static data -----------------------------------------------------------
var chapter: Dictionary = {}
var levels: Array[Dictionary] = []
var daily_pool: Array[Dictionary] = []


func _ready() -> void:
	load_levels()
	load_game()
	if first_play_unix == 0:
		first_play_unix = int(Time.get_unix_time_from_system())
		save_game()


# --- Levels ----------------------------------------------------------------
func load_levels() -> void:
	var f := FileAccess.open(LEVELS_PATH, FileAccess.READ)
	if f == null:
		push_error("levels.json missing")
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("levels.json is not valid JSON")
		return
	chapter = parsed.get("chapter", {})
	levels.clear()
	for l in parsed.get("levels", []):
		levels.append(l)
	daily_pool.clear()
	for d in parsed.get("daily_pool", []):
		daily_pool.append(d)


func level_count() -> int:
	return levels.size()


func get_level(id: int) -> Dictionary:
	for l in levels:
		if int(l.get("id", 0)) == id:
			return l
	return {}


func stars_for(id: int) -> int:
	return int(level_stars.get(str(id), 0))


func total_stars() -> int:
	var t := 0
	for k in level_stars:
		t += int(level_stars[k])
	return t


func solved_count() -> int:
	return level_stars.size()


func is_unlocked(id: int) -> bool:
	return id <= unlocked_level


## First unlocked, unsolved level of a mode ("escort" or "trick"); falls back to first of that mode.
func next_level_of(kind: String) -> int:
	var first := 0
	for l in levels:
		var id := int(l["id"])
		if l.get("type", "") != kind:
			continue
		if first == 0:
			first = id
		if is_unlocked(id) and stars_for(id) == 0:
			return id
	for l in levels:
		if l.get("type", "") == kind and is_unlocked(int(l["id"])):
			return int(l["id"])
	return first


## Applies a win. Returns reward info for the victory modal.
func complete_level(id: int, stars: int, is_daily: bool = false) -> Dictionary:
	var old := stars_for(id)
	var first_clear := (old == 0) and not is_daily
	var coins_won: int = LiveOps.get_int("economy.coinsPerWin", 20) + stars * LiveOps.get_int("economy.coinsPerStar", 5)
	var iq_gain := 0
	if not is_daily and stars > old:
		level_stars[str(id)] = stars
		iq_gain = (stars - old) * 2
		if id >= unlocked_level and id < level_count():
			unlocked_level = id + 1
		elif id >= unlocked_level:
			unlocked_level = max(unlocked_level, id)
	var streak_bonus := 0
	if is_daily:
		var res := _complete_daily()
		coins_won += res.get("coins", 0)
		streak_bonus = res.get("streak_bonus", 0)
		coins_won += streak_bonus
		iq_gain += 1
		stats["daily_wins"] = int(stats.get("daily_wins", 0)) + 1
	iq_score += iq_gain
	coins += coins_won
	levels_played += 1
	losses_in_row = 0
	var lvl: Dictionary = get_level(id) if not is_daily else {}
	if lvl.get("type", "") == "escort":
		stats["escort_wins"] = int(stats.get("escort_wins", 0)) + 1
	elif lvl.get("type", "") == "trick":
		stats["trick_wins"] = int(stats.get("trick_wins", 0)) + 1
	save_game()
	currency_changed.emit()
	progress_changed.emit()
	return {"coins": coins_won, "iq": iq_gain, "first_clear": first_clear, "stars": stars, "streak_bonus": streak_bonus}


func record_fail() -> void:
	losses_in_row += 1
	stats["fails"] = int(stats.get("fails", 0)) + 1
	save_game()


# --- Currency --------------------------------------------------------------
func add_coins(n: int) -> void:
	coins += n
	save_game()
	currency_changed.emit()


func spend_coins(n: int) -> bool:
	if coins < n:
		return false
	coins -= n
	save_game()
	currency_changed.emit()
	return true


func add_gems(n: int) -> void:
	gems += n
	save_game()
	currency_changed.emit()


func spend_gems(n: int) -> bool:
	if gems < n:
		return false
	gems -= n
	save_game()
	currency_changed.emit()
	return true


func add_hints(n: int) -> void:
	hints += n
	save_game()
	currency_changed.emit()


func use_hint() -> bool:
	if hints <= 0:
		return false
	hints -= 1
	stats["hints_used"] = int(stats.get("hints_used", 0)) + 1
	save_game()
	currency_changed.emit()
	return true


func buy_vehicle(id: String) -> bool:
	if owned_vehicles.has(id) or not VEHICLES.has(id):
		return false
	var v: Dictionary = VEHICLES[id]
	var ok := spend_gems(int(v["price"])) if v["currency"] == "gems" else spend_coins(int(v["price"]))
	if ok:
		owned_vehicles.append(id)
		equipped_vehicle = id
		save_game()
		progress_changed.emit()
	return ok


func equip_vehicle(id: String) -> void:
	if owned_vehicles.has(id):
		equipped_vehicle = id
		save_game()
		progress_changed.emit()


func set_sound(on: bool) -> void:
	sound_on = on
	save_game()
	settings_changed.emit()


func mark_payer() -> void:
	is_payer = true
	save_game()
	LiveOps.recompute()


# --- Rank ------------------------------------------------------------------
func rank_name() -> String:
	if iq_score >= 140:
		return "Chief Inspector"
	if iq_score >= 128:
		return "Senior Detective"
	if iq_score >= 115:
		return "Detective"
	return "Rookie Detective"


# --- Dates / engagement ----------------------------------------------------
func today() -> String:
	return Time.get_date_string_from_system(true)  # UTC, matches Live Ops schedules


func _day_number(date: String) -> int:
	if date == "":
		return -99999
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400)


func install_days() -> int:
	return int((Time.get_unix_time_from_system() - first_play_unix) / 86400.0)


func engagement() -> String:
	var per_day := float(levels_played) / float(max(1, install_days() + 1))
	if per_day < 3.0:
		return "light"
	if per_day >= 15.0:
		return "heavy"
	return "normal"


# --- Daily challenge (studio rule) ----------------------------------------
func daily_level() -> Dictionary:
	if daily_pool.is_empty():
		return levels[0] if levels.size() > 0 else {}
	var idx := posmod(_day_number(today()), daily_pool.size())
	return daily_pool[idx]


func is_daily_done() -> bool:
	return daily.get("last_done", "") == today()


func daily_streak() -> int:
	var last: String = daily.get("last_done", "")
	var gap := _day_number(today()) - _day_number(last)
	if gap <= 1:
		return int(daily.get("streak", 0))
	return 0


func _complete_daily() -> Dictionary:
	if is_daily_done():
		return {"coins": 0, "streak_bonus": 0}
	var streak := daily_streak() + 1
	daily["streak"] = streak
	daily["best"] = max(int(daily.get("best", 0)), streak)
	daily["last_done"] = today()
	var bonus := 0
	var marks := [3, 7, 14, 30]
	var rewards: Array = LiveOps.get_list("streak.rewards", [50, 200, 500, 1000])
	for i in marks.size():
		if streak == marks[i] and i < rewards.size():
			bonus = int(rewards[i])
			gems += 1 + i
	return {"coins": LiveOps.get_int("daily.reward", 100), "streak_bonus": bonus}


## 7-day login calendar. Returns {} if already claimed today.
func check_login_reward() -> Dictionary:
	if not LiveOps.get_bool("features.loginCalendar", true):
		return {}
	if login.get("last_date", "") == today():
		return {}
	var gap := _day_number(today()) - _day_number(login.get("last_date", ""))
	var day := int(login.get("day", 0))
	day = (day % 7) + 1 if gap == 1 else 1
	var rewards: Array = LiveOps.get_list("login.rewards", [50, 75, 100, 125, 150, 200, 300])
	var amount := int(rewards[min(day - 1, rewards.size() - 1)])
	return {"day": day, "coins": amount, "hint": day == 7}


func claim_login_reward(info: Dictionary, multiplier: int = 1) -> void:
	login["last_date"] = today()
	login["day"] = int(info.get("day", 1))
	coins += int(info.get("coins", 0)) * multiplier
	if info.get("hint", false):
		hints += 1
	save_game()
	currency_changed.emit()


# --- Save / load -----------------------------------------------------------
func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": coins, "gems": gems, "iq_score": iq_score, "hints": hints,
		"unlocked_level": unlocked_level, "level_stars": level_stars,
		"equipped_vehicle": equipped_vehicle, "owned_vehicles": owned_vehicles,
		"sound_on": sound_on, "no_ads": no_ads, "is_payer": is_payer, "rated": rated,
		"first_play_unix": first_play_unix, "levels_played": levels_played,
		"losses_in_row": losses_in_row, "daily": daily, "login": login, "stats": stats,
	}


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Save file unreadable, starting fresh")
		return
	coins = int(d.get("coins", coins))
	gems = int(d.get("gems", gems))
	iq_score = int(d.get("iq_score", iq_score))
	hints = int(d.get("hints", hints))
	unlocked_level = int(d.get("unlocked_level", 1))
	level_stars = {}
	var ls: Dictionary = d.get("level_stars", {})
	for k in ls:
		level_stars[str(k)] = int(ls[k])
	equipped_vehicle = str(d.get("equipped_vehicle", "patrol_suv"))
	owned_vehicles.clear()
	for v in d.get("owned_vehicles", ["patrol_suv"]):
		owned_vehicles.append(str(v))
	if not owned_vehicles.has("patrol_suv"):
		owned_vehicles.append("patrol_suv")
	sound_on = bool(d.get("sound_on", true))
	no_ads = bool(d.get("no_ads", false))
	is_payer = bool(d.get("is_payer", false))
	rated = bool(d.get("rated", false))
	first_play_unix = int(d.get("first_play_unix", 0))
	levels_played = int(d.get("levels_played", 0))
	losses_in_row = int(d.get("losses_in_row", 0))
	daily = d.get("daily", daily)
	login = d.get("login", login)
	stats = d.get("stats", stats)


func reset_progress() -> void:
	var keep_payer := is_payer
	var keep_no_ads := no_ads
	var keep_first := first_play_unix
	coins = 150
	gems = 10
	iq_score = 100
	hints = 3
	unlocked_level = 1
	level_stars = {}
	equipped_vehicle = "patrol_suv"
	owned_vehicles.assign(["patrol_suv"])
	levels_played = 0
	losses_in_row = 0
	daily = {"last_done": "", "streak": 0, "best": 0, "claimed_milestones": []}
	stats = {"escort_wins": 0, "trick_wins": 0, "daily_wins": 0, "fails": 0, "hints_used": 0}
	is_payer = keep_payer        # purchases survive a progress reset
	no_ads = keep_no_ads
	first_play_unix = keep_first
	save_game()
	currency_changed.emit()
	progress_changed.emit()
