.pragma library

// The page's arithmetic, apart from its drawing so it can be tested alone.
// `page` is what bin/usage-scan prints. Kinds are always in this order:
// new input, output, re-read context, cache write.

var DAY = 86400000

function utc(iso) { return Date.parse(iso + "T00:00:00Z") }
function iso(ms) { return new Date(ms).toISOString().slice(0, 10) }
function sum(list) { var t = 0; for (var i = 0; i < list.length; i++) t += list[i]; return t }

// 53 weeks, Monday first, ending with the week of `today`.
function calendarStart(today) {
  var start = utc(today) - 364 * DAY
  return start - ((new Date(start).getUTCDay() + 6) % 7) * DAY
}

// A range is "today", a number of days up to today, or two chosen days: "2026-11-03/2026-12-17".
function isCustom(range) { return range.indexOf("/") > 0 }
function rangeStart(today, range) {
  if (isCustom(range)) return range.split("/")[0]
  return range === "today" ? today : iso(utc(today) - ((Number(range) || 365) - 1) * DAY)
}
function rangeEnd(today, range) { return isCustom(range) ? range.split("/")[1] : today }
function daysIn(from, to) { return (utc(to) - utc(from)) / DAY + 1 }
function addDays(day, n) { return iso(utc(day) + n * DAY) }
// The same day of another month, or that month's last day where it is shorter.
function addMonths(day, n) {
  var first = new Date(utc(day.slice(0, 7) + "-01"))
  first.setUTCMonth(first.getUTCMonth() + n)
  var month = iso(first.getTime()).slice(0, 7)
  return [month + day.slice(7), monthEnd(month + "-01")].sort()[0]
}
// A month's days in weeks from Monday, with "" for the squares before and after them. Always six weeks.
function monthDays(day) {
  var first = utc(day.slice(0, 7) + "-01"), lead = (new Date(first).getUTCDay() + 6) % 7, last = Number(monthEnd(day).slice(8)), out = []
  for (var i = 0; i < 42; i++) out.push(i >= lead && i < lead + last ? iso(first + (i - lead) * DAY) : "")
  return out
}

function inScope(row, scope) {
  return (!scope.agent || row[1] === scope.agent) && (!scope.model || row[1] + "/" + row[2] === scope.model)
}

// What a row adds to a day's colour. Cloud and local money never mix: local
// counts only where the page is showing nothing but local models.
function amount(row, metric, localOnly) {
  if (metric === "cost") return row[4] && (row[1] !== "local" || localOnly) ? sum(row[4]) : 0
  return sum(row[3])
}

function isLocalOnly(page, scope) {
  return scope.agent === "local" || scope.model.indexOf("local/") === 0
}

// A copy of the page with re-read context taken out of every row: its tokens, its cost, and its long extra.
// A row with an unknown cost stays unknown, and rows are never dropped.
function withoutReread(page) {
  var out = {}, key
  for (key in page) out[key] = page[key]
  out.rows = page.rows.map(function(row) {
    var four = row[3].slice(), cost = row[4] && row[4].slice(), extra = row[5].slice()
    four[2] = 0
    if (cost) cost[2] = 0
    extra[2] = 0
    return [row[0], row[1], row[2], four, cost, extra]
  })
  return out
}

// Every day of the calendar: { value, state } with state "used", "prompts"
// (asked, but the tokens' record is gone), "other" (used, not in this
// measure), "idle", or "none" before the first record.
function calendar(page, scope, metric) {
  var days = {}, first = "", localOnly = isLocalOnly(page, scope)
  function day(d) { return days[d] || (days[d] = { value: 0, state: "idle" }) }
  for (var i = 0; i < page.rows.length; i++) {
    var row = page.rows[i]
    if (first === "" || row[0] < first) first = row[0]
    if (metric === "prompts" || !inScope(row, scope)) continue
    day(row[0]).value += amount(row, metric, localOnly)
    day(row[0]).state = "other"
  }
  for (var j = 0; j < page.activity.length; j++) {
    var a = page.activity[j]
    if (first === "" || a[0] < first) first = a[0]
    if (scope.model || (scope.agent && a[1] !== scope.agent) || !a[2]) continue
    if (metric === "prompts") day(a[0]).value += a[2]
    else if (day(a[0]).state === "idle") day(a[0]).state = "prompts"
  }
  var out = [], end = utc(page.today)
  for (var t = calendarStart(page.today); t <= end; t += DAY) {
    var key = iso(t), found = days[key]
    out.push({ day: key, to: key, value: found ? found.value : 0, state: found ? found.state : key < first ? "none" : "idle", level: 0 })
  }
  return shade(out)
}

// The weeks of `calendar`, each with what its days add up to.
function weeks(cells) {
  var out = []
  for (var i = 0; i < cells.length; i += 7) {
    var days = cells.slice(i, i + 7)
    out.push({ day: days[0].day, to: days[days.length - 1].to, value: sum(days.map(function(one) { return one.value })) })
  }
  return out
}

// The month or the week, from Monday, that a day is in.
function around(day, month) {
  if (month) return { from: day.slice(0, 7) + "-01", to: monthEnd(day) }
  var start = utc(day) - (new Date(utc(day)).getUTCDay() + 6) % 7 * DAY
  return { from: iso(start), to: iso(start + 6 * DAY) }
}

// Four shades by quarter of the days used, one scale for the whole grid.
function shade(cells) {
  var values = []
  cells.forEach(function(cell) { if (cell.value > 0) { cell.state = "used"; values.push(cell.value) } })
  values.sort(function(x, y) { return x - y })
  var cuts = [0.25, 0.5, 0.75].map(function(q) { return values[Math.floor(q * (values.length - 1))] || 0 })
  cells.forEach(function(cell) { cuts.forEach(function(cut, c) { if (cell.value > cut) cell.level = c + 1 }) })
  return cells
}

function shadeApart(cells, rows) {
  [true, false].forEach(function(local) { shade(cells.filter(function(cell) { return rows[cell.row].local === local })) })
  return cells
}

// A model's number in one column: null for a price that isn't known, and for a column without numbers.
function figure(m, what) {
  if (what === "tokens") return sum(m.tokens)
  if (what === "cost") return m.cost
  return /^kind[0-3]$/.test(what) ? m.tokens[Number(what.slice(4))] : null
}

// The models whose figures compare with this one's: money spent with money spent, and saved with saved.
function peers(models, m, what) {
  return what !== "cost" ? models : models.filter(function(one) { return one.cost !== null && one.local === m.local })
}

// A model's part of its column, or null where there is none to tell.
function shareOf(models, m, what) {
  var own = figure(m, what), whole = sum(peers(models, m, what).map(function(one) { return figure(one, what) }))
  return own === null || !whole ? null : own / whole
}

// How long a model's bar is, beside the largest of its column: 0 to 1. Money saved has none beside money spent: on
// a scale of its own, cents would look like hundreds of dollars.
function barOf(models, m, what) {
  if (what === "cost" && m.local && models.some(function(one) { return !one.local })) return 0
  var own = figure(m, what), most = Math.max.apply(null, [0].concat(peers(models, m, what).map(function(one) { return figure(one, what) })))
  return own === null || !most ? 0 : own / most
}

// A new list in the order of one column. Equal ones go by name, A to Z, whichever way.
function sorted(models, by, ascending) {
  function key(m) { return by === "name" ? m.name : by === "first" ? m.since : figure(m, by) }
  // Money spent, money saved and no price don't compare, so by cost they stay apart.
  function group(m) { return m.cost === null ? 2 : m.local ? 1 : 0 }
  var way = ascending ? 1 : -1
  return models.slice().sort(function(x, y) {
    if (by === "cost" && group(x) !== group(y)) return group(x) - group(y)
    var a = key(x), b = key(y)
    if (a !== b) return by === "name" ? way * a.localeCompare(b) : a < b ? -way : way
    return x.name.localeCompare(y.name)
  })
}

// The models' ids in the page's order: by their figures over the whole range, so choosing days moves none. Those
// that only a day chosen outside the range has are put among them.
function order(page, agent, range, from, to, by, ascending) {
  var scope = { agent: agent, model: "" }, start = rangeStart(page.today, range), end = rangeEnd(page.today, range)
  function during(first, last) { return summary(page, scope, first, last, "tokens").models }
  var models = during(start, end), ids = models.map(function(m) { return m.id })
  if (from && (from < start || to > end)) models = models.concat(during(from < start ? from : start, to > end ? to : end).filter(function(m) { return ids.indexOf(m.id) < 0 }))
  return sorted(models, by, ascending).map(function(m) { return m.id })
}

// Columns that fit: a day each up to a month, three days up to three months, then weeks from Monday, and two weeks
// for the whole year. They cover the range, and a chosen day outside it.
function spans(page, range, from, to) {
  var start = rangeStart(page.today, range), last = rangeEnd(page.today, range)
  if (from && from < start) start = from
  if (from && to > last) last = to
  var end = utc(last), span = daysIn(start, last), columns = [], columnOf = {}
  var every = range === "365" || (isCustom(range) && span > 183) ? 14 : span > 93 ? 7 : span > 31 ? 3 : 1, weekly = every >= 7
  // Days before the first Monday, which get a shorter column of their own.
  var odd = weekly ? (8 - new Date(utc(start)).getUTCDay()) % 7 : 0
  for (var t = utc(start), n = 0; t <= end; t += DAY, n++) {
    if (!n || (n - odd) % every === 0) columns.push({ day: iso(t), to: iso(t) })
    columns[columns.length - 1].to = iso(t)
    columnOf[iso(t)] = columns.length - 1
  }
  return { start: start, end: last, columns: columns, columnOf: columnOf, weekly: weekly }
}

// One row per model, the newest first unless told otherwise, and a square for each column of `spans`. By cost, what
// local models saved shows only with nothing else, or with one of them as the chosen `model`, in shades of its own.
function modelGrid(page, agent, metric, range, from, to, by, ascending, model) {
  var span = spans(page, range, from, to), columns = span.columns, columnOf = span.columnOf, first = page.today
  page.rows.forEach(function(row) { if (row[0] < first) first = row[0] })
  var scope = { agent: agent, model: "" }, localOnly = isLocalOnly(page, { agent: agent, model: model || "" }), byId = {}
  summary(page, scope, span.start, span.end, metric).models.forEach(function(m) { byId[m.id] = m })
  var rows = order(page, agent, range, from, to, by || "first", !!ascending).map(function(id) { var m = byId[id]; return { id: id, name: m.name, local: m.local, since: m.since } })
  var rowOf = {}, cells = []
  rows.forEach(function(row, n) { rowOf[row.id] = n })
  columns.forEach(function(column) { rows.forEach(function(row, n) { cells.push({ day: column.day, to: column.to, row: n, value: 0, state: column.to < first ? "none" : "idle", level: 0 }) }) })
  page.rows.forEach(function(row) {
    if (columnOf[row[0]] === undefined || !inScope(row, scope)) return
    var cell = cells[columnOf[row[0]] * rows.length + rowOf[row[1] + "/" + row[2]]]
    cell.value += amount(row, metric, localOnly)
    cell.state = "other"
  })
  return { rows: rows, columns: columns, weekly: span.weekly, cells: metric === "cost" ? shadeApart(cells, rows) : shade(cells) }
}

// One bar per column: `value` is everything of the agent, whatever the model, and `part` what the chosen model has
// of it, null when it was used but has no price. `by` is what each agent has of it, for the stack. States as in `calendar`.
function trend(page, scope, metric, range, from, to) {
  var span = spans(page, range, from, to), first = "", agent = scope.agent
  // Savings and money spent never add up: a local model is a part of what was saved.
  if (metric === "cost" && !agent && isLocalOnly(page, scope)) agent = "local"
  var found = span.columns.map(function() { return { value: 0, part: 0, by: {}, rows: false, prompts: false, used: false, priced: false } })
  // What is known of a record's column, or null when it is another agent's or outside the columns.
  function at(record) {
    if (first === "" || record[0] < first) first = record[0]
    return agent && record[1] !== agent ? null : found[span.columnOf[record[0]]] || null
  }
  page.rows.forEach(function(row) {
    var one = at(row)
    if (!one) return
    one.rows = true
    if (metric === "prompts") return
    var value = amount(row, metric, agent === "local")
    one.value += value
    if (value) one.by[row[1]] = (one.by[row[1]] || 0) + value
    if (!scope.model || !inScope(row, scope)) return
    one.part += value
    one.used = true
    if (row[4]) one.priced = true
  })
  page.activity.forEach(function(a) {
    var one = at(a)
    if (!one || !a[2]) return
    one.prompts = true
    if (metric !== "prompts") return
    one.value += a[2]
    one.by[a[1]] = (one.by[a[1]] || 0) + a[2]
  })
  var cells = span.columns.map(function(column, n) {
    var one = found[n]
    return { day: column.day, to: column.to, row: 0, value: one.value, by: one.by, part: metric === "cost" && one.used && !one.priced ? null : one.part,
      state: one.value > 0 ? "used" : one.rows ? "other" : one.prompts ? "prompts" : column.to < first ? "none" : "idle", level: 3 }
  })
  return { columns: span.columns, weekly: span.weekly, cells: cells }
}

// What the bars are split into, from the bottom up: always the same order. `slot` is its shade, of four. An agent keeps
// its own while no more than four are on record; of more than that in the bars, the three largest do and the rest are one.
var FAMILIES = ["claude", "codex", "agy", "opencode", "local"]
function families(cells, agents) {
  var known = FAMILIES.filter(function(id) { return agents.indexOf(id) >= 0 })
  function total(id) { return sum(cells.map(function(cell) { return cell.by && cell.by[id] || 0 })) }
  var used = known.filter(function(id) { return total(id) > 0 })
  // One alone is no stack.
  if (used.length < 2) return []
  if (used.length <= 4) return used.map(function(id, n) { return { id: id, ids: [id], slot: known.length <= 4 ? known.indexOf(id) : n } })
  var top = used.slice().sort(function(a, b) { return total(b) - total(a) }).slice(0, 3)
  return used.filter(function(id) { return top.indexOf(id) >= 0 }).map(function(id, n) { return { id: id, ids: [id], slot: n } })
    .concat({ id: "other", ids: used.filter(function(id) { return top.indexOf(id) < 0 }), slot: 3 })
}
function familyPart(cell, family) { return sum(family.ids.map(function(id) { return cell.by && cell.by[id] || 0 })) }

// How the range compares with the same number of days before it: 0.25 is a quarter more. Null where that would
// mislead: the agent's record starts later, or either period has days with no tokens left or no price.
function change(page, scope, range, metric) {
  var start = rangeStart(page.today, range), end = rangeEnd(page.today, range), days = daysIn(start, end), localOnly = isLocalOnly(page, scope)
  if (days < 2) return null
  var earlier = iso(utc(start) - days * DAY), agent = scope.agent || scope.model.split("/")[0]
  var now = 0, before = 0, first = "", missing = false, counted = {}
  function seen(row) {
    if (row[0] > end || (agent && row[1] !== agent)) return false
    if (first === "" || row[0] < first) first = row[0]
    return row[0] >= earlier
  }
  function add(day, value) { if (day >= start) now += value; else before += value }
  page.rows.forEach(function(row) {
    if (!seen(row)) return
    counted[row[0] + row[1]] = true
    if (metric === "prompts" || !inScope(row, scope)) return
    if (metric === "cost" && !row[4] && (row[1] !== "local" || localOnly)) missing = true
    add(row[0], amount(row, metric, localOnly))
  })
  page.activity.forEach(function(a) {
    if (!seen(a) || !a[2]) return
    if (metric === "prompts") add(a[0], a[2])
    else if (!counted[a[0] + a[1]]) missing = true
  })
  return missing || first === "" || first > earlier || !before ? null : now / before - 1
}

function streak(dates) {
  var best = 0, run = 0, before = 0
  dates.sort()
  for (var i = 0; i < dates.length; i++) {
    var t = utc(dates[i])
    run = t - before === DAY ? run + 1 : 1
    before = t
    if (run > best) best = run
  }
  return best
}

// Totals and models for the days from `from` to `to`, both included. `unknown` is the tokens of each kind without a price.
function summary(page, scope, from, to, metric) {
  var out = { tokens: [0, 0, 0, 0], cost: [0, 0, 0, 0], savedKinds: [0, 0, 0, 0], unknown: { cost: [0, 0, 0, 0], savedKinds: [0, 0, 0, 0] }, saved: 0, cloud: false, priced: false, local: false, savedPriced: false, unpriced: [], prompts: 0, sessions: 0, activeDays: 0, streak: 0, models: [] }
  var models = {}, dates = {}, sessions = {}, lost = {}, since = {}
  // First use is looked for in the whole history, not only the chosen days.
  page.rows.forEach(function(row) {
    var key = row[1] + "/" + row[2]
    if (!since[key] || row[0] < since[key]) since[key] = row[0]
  })
  for (var i = 0; i < page.rows.length; i++) {
    var row = page.rows[i]
    if (row[0] < from || row[0] > to || (scope.agent && row[1] !== scope.agent)) continue
    var id = row[1] + "/" + row[2], about = page.models[id] || {}
    var m = models[id] || (models[id] = { id: id, name: row[2], local: row[1] === "local", since: since[id], as: about.as || "", exact: about.exact !== false, tokens: [0, 0, 0, 0], cost: null, extra: 0 })
    for (var k = 0; k < 4; k++) m.tokens[k] += row[3][k]
    if (row[4]) m.cost = (m.cost || 0) + sum(row[4])
    m.extra += row[5] ? sum(row[5]) : 0
    if (!inScope(row, scope)) continue
    dates[row[0]] = true
    for (var n = 0; n < 4; n++) out.tokens[n] += row[3][n]
    if (row[1] === "local") {
      out.local = true
      if (row[4]) {
        out.savedPriced = true
        out.saved += sum(row[4])
        for (var v = 0; v < 4; v++) out.savedKinds[v] += row[4][v]
      }
    } else {
      out.cloud = true
      if (row[4]) {
        out.priced = true
        for (var c = 0; c < 4; c++) out.cost[c] += row[4][c]
      }
    }
    if (!row[4]) {
      lost[row[2]] = true
      var without = out.unknown[row[1] === "local" ? "savedKinds" : "cost"]
      for (var u = 0; u < 4; u++) without[u] += row[3][u]
    }
  }
  for (var j = 0; j < page.activity.length; j++) {
    var a = page.activity[j]
    if (a[0] < from || a[0] > to || scope.model || (scope.agent && a[1] !== scope.agent)) continue
    out.prompts += a[2]
    if (a[2]) dates[a[0]] = true
    for (var s = 0; s < a[3].length; s++) sessions[a[1] + a[3][s]] = true
  }
  out.unpriced = Object.keys(lost).sort()
  out.sessions = Object.keys(sessions).length
  out.activeDays = Object.keys(dates).length
  out.streak = streak(Object.keys(dates))
  var list = Object.keys(models).map(function(key) {
    var one = models[key]
    one.share = metric === "cost" ? one.cost || 0 : sum(one.tokens)
    return one
  })
  // Local savings aren't money spent, so by cost they come after the cloud models.
  list.sort(function(x, y) { return metric === "cost" && x.local !== y.local ? (x.local ? 1 : -1) : y.share - x.share })
  out.models = list
  return out
}

// How complete the figures are: the part of the tokens shown whose price is known, as text, "" without tokens, and
// the days on which an agent has prompts but none of its tokens are left.
function complete(page, scope, from, to, withoutReread) {
  var known = 0, whole = 0, kept = {}, gone = {}
  function inside(record) { return record[0] >= from && record[0] <= to }
  page.rows.forEach(function(row) {
    if (!inside(row)) return
    if (sum(row[3])) kept[row[0] + row[1]] = true
    if (!inScope(row, scope)) return
    var shown = sum(row[3]) - (withoutReread ? row[3][2] : 0)
    whole += shown
    if (row[4]) known += shown
  })
  // Prompts aren't recorded per model: for one model these are its agent's days.
  var agent = scope.agent || scope.model.split("/")[0]
  page.activity.forEach(function(a) {
    if (inside(a) && a[2] && (!agent || a[1] === agent) && !kept[a[0] + a[1]]) gone[a[0]] = true
  })
  var share = whole ? percent(known, whole) : ""
  // Never rounded up to all of them.
  if (share === "100%" && known < whole) share = Math.floor(1000 * known / whole) / 10 + "%"
  return { share: share, days: Object.keys(gone).length }
}

// What Customise orders and turns off, in the order it starts with.
var NAMES = { sections: ["figures", "kinds", "chart", "table"], columns: ["first", "kind0", "kind1", "kind2", "kind3", "tokens", "cost"] }

function placeOf(list, name) { return list.findIndex(function(one) { return one[0] === name }) }
function isOn(list, name) { return list.some(function(one) { return one[0] === name && one[1] }) }

// The saved choice: for each of NAMES a list of [name, on]. What the file lacks, or has wrong, is as it starts.
function layout(text) {
  var saved = null, out = {}
  try { saved = JSON.parse(text) } catch (e) { }
  for (var kind in NAMES) {
    var names = NAMES[kind], list = saved && saved.version === 1 && Array.isArray(saved[kind]) ? saved[kind] : []
    out[kind] = list.filter(function(one) { return Array.isArray(one) && names.indexOf(one[0]) >= 0 && typeof one[1] === "boolean" })
      .filter(function(one, n, all) { return placeOf(all, one[0]) === n }).map(function(one) { return [one[0], one[1]] })
    names.forEach(function(name, n) { if (placeOf(out[kind], name) < 0) out[kind].splice(n ? placeOf(out[kind], names[n - 1]) + 1 : 0, 0, [name, true]) })
  }
  return out
}

// A copy of such a list with one name turned on or off, or moved up (-1) or down (1) as far as it goes.
function toggled(list, name) { return list.map(function(one) { return one[0] === name ? [name, !one[1]] : one }) }
function moved(list, name, by) {
  var out = list.slice(), at = placeOf(list, name)
  if (out[at + by]) out.splice(at + by, 0, out.splice(at, 1)[0])
  return out
}

function monthEnd(isoDay) {
  var d = new Date(utc(isoDay))
  return iso(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0))
}

// How well one colour can be read on another, from 1 to 21. Colours are { r, g, b } from 0 to 1.
function contrast(one, two) {
  function light(c) {
    var parts = [c.r, c.g, c.b].map(function(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) })
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2] + 0.05
  }
  var a = light(one), b = light(two)
  return a > b ? a / b : b / a
}

// How much of the main colour quiet text needs to be read easily: themes differ too much for one number. It is also
// on the tint of the totals and of a row under the mouse, where it is harder to read.
function quiet(ink, plain, tint) {
  function mix(back, part) { return { r: back.r + (ink.r - back.r) * part, g: back.g + (ink.g - back.g) * part, b: back.b + (ink.b - back.b) * part } }
  var part = 0.7, back = mix(plain, tint)
  while (part < 0.95 && contrast(mix(back, part), back) < 4.5) part += 0.01
  return part
}

// The first few of a list of names, and how many more there are, as [names, more].
function few(names) { return names.length > 4 ? [names.slice(0, 3).join(", "), names.length - 3] : [names.join(", "), 0] }

function count(n) { return String(n).replace(/\B(?=(\d{3})+$)/g, ",") }

function tokens(n) {
  return n >= 1e9 ? (n / 1e9).toFixed(2) + " B" : n >= 1e6 ? (n / 1e6).toFixed(1) + " M" : n >= 1e3 ? (n / 1e3).toFixed(n < 1e4 ? 1 : 0) + " K" : String(n)
}

function money(usd, rate) {
  var value = usd * (rate || 1), sign = rate ? "€" : "$"
  if (value === 0) return sign + "0"
  if (value < 0.0001) return "<" + sign + "0.0001"
  if (value < 0.01) return sign + value.toFixed(4)
  if (value < 100) return sign + value.toFixed(2)
  return sign + count(Math.round(value))
}

function percent(part, whole) {
  if (!(whole > 0)) return "–"
  var p = 100 * part / whole
  if (p === 0) return "0%"
  return p < 0.1 ? "<0.1%" : p.toFixed(p < 10 ? 1 : 0) + "%"
}
