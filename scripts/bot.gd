class_name Bot
extends RefCounted
## Bot che gioca da solo: a ogni decisione (ogni K passi) cerca in profondità una sequenza di "tieni / lascia"
## che sopravviva per qualche colonna, clonando la fisica. Serve per il titolo animato, le prove e le catture.
## Con want_coins prova anche a passare sulle monete.

const K := 8               # passi di fisica per decisione (1/30 s)
var HORIZON := 16.0        # colonne di anticipo
var hold := false
var nodes := 0
var want_coins := true
var _visited := {}
var _left := 0


func decide(sim: Sim) -> bool:
	_visited.clear()
	nodes = 0
	var target := sim.x + HORIZON
	var best_first := hold
	var found := false
	var order := [hold, not hold]
	# prima cerca una strada che prenda una moneta in vista, poi una strada qualsiasi
	if want_coins and _coin_ahead(sim, target):
		for a in order:
			_visited.clear()
			if _search(sim, a, target, 0, true):
				best_first = a
				found = true
				break
	if not found:
		for a in order:
			_visited.clear()
			if _search(sim, a, target, 0, false):
				best_first = a
				found = true
				break
	hold = best_first
	return hold


func _coin_ahead(sim: Sim, target: float) -> bool:
	for i in sim.lv.coins.size():
		if not sim.got[i]:
			var c: Vector2i = sim.lv.coins[i]
			if c.x > sim.x and c.x < target:
				return true
	return false


func _coins(s: Sim) -> int:
	var n := 0
	for v in s.got:
		if v:
			n += 1
	return n


func _search(sim: Sim, a: bool, target: float, depth: int, coins: bool) -> bool:
	nodes += 1
	if nodes > 6000:
		return false
	var s := sim.clone()
	s.record = false
	var c0 := _coins(sim)
	for i in K:
		s.step(a)
		if s.dead:
			return false
		if s.done:
			return true
	if coins and _coins(s) > c0:
		coins = false  # moneta presa: ora basta sopravvivere
	if s.x >= target:
		return not coins
	var key := "%d|%d|%d|%d|%d|%s|%d|%d|%d|%d" % [int(s.air_jump), depth, int(round(s.y * (6.0 if s.mode == "razzo" else 64.0))), int(round(s.vy * (0.6 if s.mode == "razzo" else 8.0))), s.grav,
		s.mode, int(s.grounded), int(a), s.used.size(), _coins(s)]
	if _visited.has(key):
		return false
	_visited[key] = true
	for b in [a, not a]:
		if _search(s, b, target, depth + 1, coins):
			return true
	return false
