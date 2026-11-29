extends RefCounted
## Événements à choix : un dilemme apparaît de temps en temps et met la partie en pause.

const D := preload("res://scripts/data.gd")
const C := preload("res://scripts/content.gd")
const AI := preload("res://scripts/ai.gd")


static func maybe_trigger(sim) -> void:
	if not sim.pending_decision.is_empty() or sim.day < sim.next_decision_day:
		return
	sim.next_decision_day = sim.day + sim.rng.randi_range(16, 30)
	var pool: Array = []
	var total := 0
	for def in C.DECISIONS:
		if sim.day < def.min_day or def.id == sim.last_decision:
			continue
		var ctx = _context(sim, def)
		if ctx == null:
			continue
		pool.append([def, ctx])
		total += def.weight
	if pool.is_empty():
		return
	var pick = sim.rng.randi_range(1, total)
	for entry in pool:
		pick -= entry[0].weight
		if pick <= 0:
			_open(sim, entry[0], entry[1])
			return


static func _context(sim, def: Dictionary):
	var staff := 0
	for s in sim.player_shops():
		staff += s.bakers + s.sellers
	var ctx := {"staff_cost": sim.format_money(120.0 * staff), "staff_bonus": 120.0 * staff}
	match def.get("needs", ""):
		"rival":
			var r: Array = sim.rivals()
			if r.is_empty():
				return null
			# De préférence un rival présent dans un de vos quartiers.
			var mine: Array = sim.player_shops().map(func(s): return s.district)
			var close: Array = r.filter(func(f): return sim.shops_of(f.id).any(func(s): return s.district in mine))
			var f: Dictionary = (close if close.size() > 0 else r)[sim.rng.randi() % (close.size() if close.size() > 0 else r.size())]
			ctx.rival_id = f.id
			ctx.rival = f.name
		"low_cash":
			if sim.cash() > 4000.0:
				return null
		"distressed_shop":
			for s in sim.shops:
				if s.firm != 0 and sim.distressed(s.firm) and sim.player_shop_in(s.district).is_empty():
					ctx.shop_id = s.id
					ctx.rival_id = s.firm
					ctx.rival = sim.firms[s.firm].name
					ctx.district = D.DISTRICTS[s.district].name
					return ctx
			return null
	return ctx


static func _fmt(text: String, ctx: Dictionary) -> String:
	for k in ctx:
		text = text.replace("{%s}" % k, str(ctx[k]))
	return text


static func _open(sim, def: Dictionary, ctx: Dictionary) -> void:
	var opts: Array = []
	for o in def.options:
		opts.append({"label": o.label, "desc": _fmt(o.desc, ctx)})
	sim.pending_decision = {"id": def.id, "title": def.title, "text": _fmt(def.text, ctx), "options": opts, "ctx": ctx}
	sim.last_decision = def.id
	sim._say("Décision à prendre : %s" % def.title, "event")


static func resolve(sim, index: int) -> void:
	var p: Dictionary = sim.pending_decision
	if p.is_empty():
		return
	var def: Dictionary = C.DECISIONS.filter(func(d): return d.id == p.id)[0]
	var opt: Dictionary = def.options[clampi(index, 0, def.options.size() - 1)]
	sim.pending_decision = {}
	sim.stats.decisions = sim.stats.get("decisions", 0) + 1
	sim._say("%s → %s" % [def.title, opt.label], "info")
	apply(sim, opt.effects, p.ctx)


static func apply(sim, fx: Dictionary, ctx: Dictionary) -> void:
	var me: Dictionary = sim.firms[0]
	if fx.has("cash"):
		me.cash += fx.cash
		if fx.cash < 0:
			sim.pending_fees -= fx.cash
	if fx.has("rep"):
		me.reputation = clampf(me.reputation + fx.rep, 0.0, 100.0)
	if fx.has("flour_fixed"):
		sim.flour_fixed = {"until": sim.day + fx.flour_fixed[0], "price": fx.flour_fixed[1]}
		sim._say("Farine garantie à %.2f €/kg jusqu'au jour %d." % [fx.flour_fixed[1], sim.flour_fixed.until], "good")
	if fx.has("salary_mult"):
		sim.salary_mult *= fx.salary_mult
	if fx.has("staff_bonus"):
		me.cash -= ctx.staff_bonus
		sim.pending_fees += ctx.staff_bonus
	if fx.has("strike"):
		if sim.rng.randf() < fx.strike[0]:
			sim.strike_until = sim.day + fx.strike[1] - 1
			sim._say("Grève ! Production divisée par deux pendant %d jours." % fx.strike[1], "bad")
		else:
			sim._say("Les équipes grognent mais reprennent le travail.", "info")
	if fx.has("boost"):
		sim.boost = {"until": sim.day + fx.boost[0], "mult": fx.boost[1]}
	if fx.has("gamble"):
		var win: bool = sim.rng.randf() < fx.gamble[0]
		var gain: float = fx.gamble[1] if win else fx.gamble[2]
		me.cash += gain
		sim._say("Résultat du salon : %s de ventes." % sim.format_money(gain), "good" if win else "bad")
	if fx.has("risk"):
		if sim.rng.randf() < fx.risk[0]:
			me.reputation = clampf(me.reputation + fx.risk[1], 0.0, 100.0)
			sim._say("Scandale dans la presse : %+d réputation." % int(fx.risk[1]), "bad")
		else:
			sim._say("L'affaire est passée inaperçue… cette fois.", "info")
	if fx.has("apprentices"):
		sim.apprentices_until = sim.day + fx.apprentices[0]
	if fx.has("royalty"):
		sim.royalty = {"until": sim.day + fx.royalty[0], "rate": fx.royalty[1]}
	if fx.has("cartel"):
		sim.cartel = {"firm": ctx.rival_id, "until": sim.day + fx.cartel[0]}
		for s in sim.shops_of(ctx.rival_id):
			AI.set_prices(sim, s, false)
		sim._say("Entente conclue avec %s. Restez discret…" % ctx.rival, "event")
	if fx.has("report_cartel"):
		var f: Dictionary = sim.firms[ctx.rival_id]
		f.cash -= maxf(3000.0, f.cash * 0.25)
		f.reputation = maxf(0.0, f.reputation - 10.0)
		me.reputation = minf(100.0, me.reputation + 4.0)
		sim.stats.cartel_reported = sim.stats.get("cartel_reported", 0) + 1
		sim._say("%s est lourdement sanctionné par l'Autorité de la concurrence." % f.name, "good")
	if fx.has("buy_offer"):
		var shop: Dictionary = sim.shop_by_id(ctx.get("shop_id", -1))
		if not shop.is_empty() and shop.firm != 0:
			sim.buy_shop(shop, 1.0 - fx.buy_offer)


static func weekly(sim) -> void:
	## L'entente peut être découverte.
	if sim.cartel.is_empty():
		return
	if sim.day > sim.cartel.until:
		sim._say("L'entente avec %s prend fin." % sim.firms[sim.cartel.firm].name, "info")
		sim.cartel = {}
		return
	if sim.rng.randf() < 0.12:
		var revenue28 := 0.0
		for s in sim.player_shops():
			revenue28 += s.last.get("revenue", 0.0) * 28.0
		var fine := maxf(2000.0, revenue28 * 0.15)
		sim.firms[0].cash -= fine
		sim.pending_fees += fine
		sim.firms[0].reputation = maxf(0.0, sim.firms[0].reputation - 15.0)
		var f: Dictionary = sim.firms[sim.cartel.firm]
		f.cash -= maxf(2000.0, f.cash * 0.2)
		sim._say("Scandale : l'Autorité de la concurrence découvre l'entente avec %s ! Amende de %s, −15 réputation." \
			% [f.name, sim.format_money(fine)], "bad")
		sim.notify("Entente découverte", "Amende de %s" % sim.format_money(fine), "bad")
		sim.cartel = {}
