class_name Scores
extends RefCounted
## Classifica della serie (come torre-hype/src/scores.ts e runeway): solo sul web, quando il totale migliora.
## Punteggio = 10 per punto percentuale migliore di ogni livello + 50 per moneta; floor = livelli finiti,
## combo = monete.
## Stesso id anonimo "vg-player" in localStorage degli altri giochi; punteggio = più alto è meglio.

const GAME := "pixelish"
static var _cb: JavaScriptObject
static var _target: Object


## Nick facoltativo (come germoglio): salvato in "vg-player", condiviso da tutti i giochi della serie.
static func set_nick(nick: String) -> void:
	if not OS.has_feature("web"):
		return
	var js := """
(function(){
  var h = location.hostname;
  var API = h === 'videogiochi.davideghiotto.it' ? '/api' : (h === 'localhost' ? 'http://localhost:8790/api' : 'https://videogiochi.davideghiotto.it/api');
  var p = null;
  try { p = JSON.parse(localStorage.getItem('vg-player') || 'null'); } catch (e) {}
  if (!p || typeof p.id !== 'string') {
    var id = (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2));
    p = { id: id, nick: null };
  }
  var n = %s.replace(/\\s+/g, ' ').trim().slice(0, 16) || null;
  p.nick = n;
  try { localStorage.setItem('vg-player', JSON.stringify(p)); } catch (e) {}
  fetch(API + '/players/' + p.id, { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ nick: n }) }).catch(function(){});
})();
""" % JSON.stringify(nick)
	JavaScriptBridge.eval(js, true)


## Nick salvato nel browser (se il giocatore l'ha già scelto in un altro gioco della serie).
static func stored_nick() -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("(function(){try{var p=JSON.parse(localStorage.getItem('vg-player')||'null');return p&&p.nick?p.nick:'';}catch(e){return '';}})()", true)
	return str(v) if v != null else ""


static func submit(score: int, floor_: int, combo: int, target: Object) -> void:
	if not OS.has_feature("web"):
		return
	_target = target
	_cb = JavaScriptBridge.create_callback(_on_rank)
	var win := JavaScriptBridge.get_interface("window")
	win.__pixelishRank = _cb
	var js := """
(function(){
  var GAME = '%s';
  var h = location.hostname;
  var API = h === 'videogiochi.davideghiotto.it' ? '/api' : (h === 'localhost' ? 'http://localhost:8790/api' : 'https://videogiochi.davideghiotto.it/api');
  var p = null;
  try { p = JSON.parse(localStorage.getItem('vg-player') || 'null'); } catch (e) {}
  if (!p || typeof p.id !== 'string') {
    var id = (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2));
    p = { id: id, nick: null };
    try { localStorage.setItem('vg-player', JSON.stringify(p)); } catch (e) {}
  }
  fetch(API + '/scores', { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ player: p.id, game: GAME, nick: p.nick || null, score: %d, floor: %d, combo: %d }) })
    .then(function(r){ return r.ok ? r.json() : null; })
    .then(function(j){ if (j && window.__pixelishRank) window.__pixelishRank(j.rank || 0); })
    .catch(function(){});
})();
""" % [GAME, score, floor_, combo]
	JavaScriptBridge.eval(js, true)


static func _on_rank(args: Array) -> void:
	if _target != null and is_instance_valid(_target) and args.size() > 0:
		_target.on_rank(int(args[0]))
