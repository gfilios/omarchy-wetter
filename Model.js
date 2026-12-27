// Pure helpers: reading the fetched data, the position of the sun, and what
// the sky should look like. Tested by tests/model.test.js.

var ICONS = {
  "clear-day": "\u{F0599}", "clear-night": "\u{F0594}",
  "partly-cloudy-day": "\u{F0595}", "partly-cloudy-night": "\u{F0F31}",
  "cloudy": "\u{F0590}", "fog": "\u{F0591}", "wind": "\u{F059D}",
  "rain": "\u{F0597}", "sleet": "\u{F067F}", "snow": "\u{F0598}",
  "hail": "\u{F0592}", "thunderstorm": "\u{F0593}"
}

function icon(name) { return ICONS.hasOwnProperty(name) ? ICONS[name] : ICONS["cloudy"] }
function knownIcon(name) { return ICONS.hasOwnProperty(name) ? name : "cloudy" }
function num(v) { return typeof v === "number" && isFinite(v) ? v : null }
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
function first() {
  for (var i = 0; i < arguments.length; i++) if (num(arguments[i]) !== null) return arguments[i]
  return null
}

function parse(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (!raw || !raw.current || num(raw.current.temperature) === null || !Array.isArray(raw.hourly)) return null
  var c = raw.current
  var time = new Date(c.timestamp)
  if (isNaN(time)) return null
  var hours = []
  raw.hourly.slice(0, 240).forEach(function(h) {
    var t = new Date(h.timestamp)
    if (isNaN(t) || num(h.temperature) === null) return
    hours.push({ time: t, temp: h.temperature, rain: Math.max(0, num(h.precipitation) || 0),
      chance: num(h.precipitation_probability), cover: num(h.cloud_cover), icon: knownIcon(h.icon) })
  })
  return {
    place: clean(raw.place), station: clean(raw.station), region: clean(raw.region), forecast: raw.forecast === true, lat: num(raw.lat) || 0, lon: num(raw.lon) || 0,
    time: time, temp: c.temperature, icon: knownIcon(c.icon), condition: String(c.condition || "dry"),
    cover: first(c.cloud_cover, 50), humidity: num(c.relative_humidity), pressure: num(c.pressure_msl),
    visibility: num(c.visibility),
    wind: first(c.wind_speed_10, c.wind_speed_30, c.wind_speed_60),
    gust: first(c.wind_gust_speed_10, c.wind_gust_speed_30, c.wind_gust_speed_60),
    windDir: first(c.wind_direction_10, c.wind_direction_30, c.wind_direction_60),
    // mm per hour right now, from the last ten minutes where there are any
    rate: Math.max((num(c.precipitation_10) || 0) * 6, num(c.precipitation_60) || 0),
    hours: hours,
    radar: (Array.isArray(raw.radar) ? raw.radar : []).slice(0, 30).map(function(r) {
      return { time: new Date(r && r.timestamp), rate: Math.max(0, num(r && r.rate) || 0) }
    }).filter(function(r) { return !isNaN(r.time) }),
    alerts: (Array.isArray(raw.alerts) ? raw.alerts : []).slice(0, 5).map(alert).filter(function(a) { return a.de.title !== "" || a.en.title !== "" })
  }
}

// ---- official warnings, in German and English
var LEVELS = ["minor", "moderate", "severe", "extreme"]
function alert(a) {
  a = a || {}
  function date(v) { var d = new Date(v); return v && !isNaN(d) ? d : null }
  function words(t) {
    t = t || {}
    function tidy(v) { return String(v || "").replace(/[ \t]*\r?\n\s*/g, "\n").trim().slice(0, 900) }
    return { title: tidy(t.headline).slice(0, 160), description: tidy(t.description), instruction: tidy(t.instruction) }
  }
  return { level: Math.max(0, LEVELS.indexOf(a.severity)) + 1, onset: date(a.onset), expires: date(a.expires), de: words(a.de), en: words(a.en) }
}
function alertWords(a, language) {
  var first = /^de/.test(language || "") ? a.de : a.en
  return first.title !== "" ? first : first === a.de ? a.en : a.de
}
function alertKey(a) { return a.level + "|" + (a.onset ? a.onset.getTime() : "") + "|" + a.de.title + a.en.title }

// ---- rain in the next two hours, from the radar. null when it stays dry.
// kind: "until" (raining, ends at `end`), "on" (raining, no end in sight),
// "from" (starts at `start`, lasts `minutes`), "fromOn" (starts, no end in sight)
var WET = 0.1
function nowcast(radar, now) {
  var bars = radar.filter(function(r) { return r.time.getTime() > now.getTime() - 150000 }).slice(0, 25)
  if (bars.length < 4) return null
  var wet = bars.map(function(b) { return b.rate >= WET })
  var from = wet.indexOf(true)
  if (from < 0) return null
  // Breaks of up to ten minutes belong to the same rain
  var to = from
  for (var i = from + 1; i < bars.length && i - to <= 3; i++) if (wet[i]) to = i
  var ends = to < bars.length - 1
  var raining = from === 0
  return {
    bars: bars, start: bars[from].time, end: bars[to].time, last: bars[bars.length - 1].time,
    minutes: (to - from + 1) * 5, kind: raining ? (ends ? "until" : "on") : (ends ? "from" : "fromOn"),
    strength: strength(bars.slice(from, to + 1).reduce(function(m, b) { return Math.max(m, b.rate) }, 0))
  }
}
// DWD's steps for rain: light below 2.5 mm/h, heavy from 10 mm/h
function strength(rate) { return rate < 2.5 ? "light" : rate < 10 ? "moderate" : "heavy" }
// Bar height 0..1: light rain stays visible, a downpour fills the chart
function barHeight(rate) { return rate < WET ? 0 : clamp(0.1 + 0.9 * Math.sqrt(rate / 25), 0.1, 1) }

function upcoming(hours, now, count) {
  var from = now.getTime() - 3600000
  return hours.filter(function(h) { return h.time.getTime() > from }).slice(0, count)
}

var RANK = ["clear", "partly-cloudy", "cloudy", "wind", "fog", "rain", "sleet", "snow", "hail", "thunderstorm"]

function days(hours, now, count) {
  var out = [], byKey = {}
  var today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
  hours.forEach(function(h) {
    var d = new Date(h.time.getFullYear(), h.time.getMonth(), h.time.getDate())
    if (d.getTime() < today) return
    var k = d.getTime()
    if (!byKey[k]) { byKey[k] = { date: d, min: h.temp, max: h.temp, rain: 0, chance: 0, n: 0, votes: {} }; out.push(byKey[k]) }
    var e = byKey[k]
    e.n++
    e.min = Math.min(e.min, h.temp); e.max = Math.max(e.max, h.temp)
    e.rain += h.rain
    if (h.chance !== null) e.chance = Math.max(e.chance, h.chance)
    var hr = h.time.getHours()
    if (hr >= 7 && hr <= 20) {
      var name = h.icon.replace(/-(day|night)$/, "")
      e.votes[name] = (e.votes[name] || 0) + 1
    }
  })
  return out.filter(function(e) { return e.n >= 3 }).slice(0, count).map(function(e) {
    // The worst weather that lasts three hours, else what was seen most
    var best = "", wet = ""
    Object.keys(e.votes).forEach(function(k) {
      if (best === "" || e.votes[k] > e.votes[best]) best = k
      if (RANK.indexOf(k) >= 4 && e.votes[k] >= 3 && RANK.indexOf(k) > RANK.indexOf(wet)) wet = k
    })
    var name = wet || best || "cloudy"
    // Short but heavy showers still make it a wet day
    if (wet === "" && e.rain >= 2) name = e.max < 1 ? "snow" : "rain"
    if (name === "clear" || name === "partly-cloudy") name += "-day"
    return { date: e.date, min: e.min, max: e.max, rain: e.rain, chance: e.chance, icon: name }
  })
}

// Elevation and azimuth of the sun in degrees (good to a fraction of a degree)
function sun(date, lat, lon) {
  var rad = Math.PI / 180
  var n = date.getTime() / 86400000 - 10957.5
  var g = (357.528 + 0.9856003 * n) * rad
  var l = (280.460 + 0.9856474 * n + 1.915 * Math.sin(g) + 0.020 * Math.sin(2 * g)) * rad
  var e = (23.439 - 0.0000004 * n) * rad
  var ra = Math.atan2(Math.cos(e) * Math.sin(l), Math.cos(l))
  var dec = Math.asin(Math.sin(e) * Math.sin(l))
  var ha = ((280.46062 + 360.98564737 * n + lon) * rad - ra)
  var alt = Math.asin(Math.sin(lat * rad) * Math.sin(dec) + Math.cos(lat * rad) * Math.cos(dec) * Math.cos(ha))
  var az = Math.atan2(-Math.sin(ha), Math.tan(dec) * Math.cos(lat * rad) - Math.sin(lat * rad) * Math.cos(ha))
  return { elevation: alt / rad, azimuth: ((az / rad) + 360) % 360 }
}

// Sunrise and sunset of the local day, null where the sun doesn't cross the horizon
function sunTimes(now, lat, lon) {
  var start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
  var res = { rise: null, set: null }
  var prev = sun(new Date(start), lat, lon).elevation + 0.833
  for (var m = 2; m <= 1440; m += 2) {
    var cur = sun(new Date(start + m * 60000), lat, lon).elevation + 0.833
    if (prev <= 0 && cur > 0 && !res.rise) res.rise = new Date(start + (m - 1) * 60000)
    if (prev > 0 && cur <= 0) res.set = new Date(start + (m - 1) * 60000)
    prev = cur
  }
  return res
}

function moonLit(date) {
  var phase = ((date.getTime() - Date.UTC(2000, 0, 6, 18, 14)) / 86400000 / 29.530589) % 1
  return (1 - Math.cos(2 * Math.PI * phase)) / 2
}

// What the shaders draw. The sun keeps to the right half, clear of the text.
function scene(w, now) {
  var s = sun(now, w.lat, w.lon)
  var icon = w.icon, cond = w.condition
  var thunder = cond === "thunderstorm" || icon === "thunderstorm"
  var snowing = cond === "snow" || icon === "snow"
  var mixed = cond === "sleet" || icon === "sleet" || cond === "hail" || icon === "hail"
  var raining = thunder || cond === "rain" || icon === "rain" || (w.rate > 0 && !snowing && !mixed)
  var strength = clamp(0.3 + 0.7 * Math.sqrt(Math.max(0, w.rate) / 8), 0.3, 1)
  if (thunder) strength = Math.max(strength, 0.75)
  var cover = clamp(w.cover / 100, 0, 1)
  if (raining || snowing || mixed) cover = Math.max(cover, 0.8)
  var foggy = cond === "fog" || icon === "fog"
  var haze = w.visibility !== null ? clamp((6000 - w.visibility) / 6000, 0, 1) * 0.7 : 0
  var up = s.elevation > -4
  return {
    sunElev: s.elevation, cover: cover,
    storm: thunder ? 1 : (raining ? strength * 0.6 : 0),
    rain: raining ? strength : (mixed ? strength * 0.6 : 0),
    snow: snowing ? Math.max(strength, 0.45) : (mixed ? 0.4 : 0),
    fog: foggy ? Math.max(0.75, haze) : haze * 0.6,
    wind: clamp((w.wind || 0) / 70, 0, 1), thunder: thunder,
    glow: clamp((s.elevation + 6) / 14, 0, 1), moonLit: moonLit(now),
    sunX: up ? clamp(0.55 + (s.azimuth - 90) / 180 * 0.35, 0.55, 0.9) : 0.78,
    sunY: up ? clamp(0.36 - s.elevation / 60 * 0.27, 0.08, 0.24) : 0.13
  }
}

// Numbers the German way, never "-0"
function number(v, decimals, separator) {
  var s = v.toFixed(decimals || 0)
  if (parseFloat(s) === 0) s = s.replace("-", "")
  return s.replace(".", separator || ".").replace("-", "\u2212")
}

// For the bar: the temperature now, then today's lowest and highest as in the card
function barText(weather, now) {
  var deg = function(v) { return number(v, 0) + "°" }, today = days(weather.hours, now, 1)[0]
  return deg(weather.temp) + (today ? "  " + deg(today.min) + "/" + deg(today.max) : "")
}

// Names from the network: no markup, no control characters, bounded
function clean(v) { return String(v === null || v === undefined ? "" : v).replace(/[<>&\u0000-\u001f\u007f]/g, "").trim().slice(0, 60) }

// ---- places
var MAX_PLACES = 12
function place(p) {
  if (!p || num(p.lat) === null || num(p.lon) === null || Math.abs(p.lat) > 90 || Math.abs(p.lon) > 180) return null
  var name = clean(p.name)
  return name === "" ? null : { name: name, region: clean(p.region), lat: Math.round(p.lat * 100) / 100, lon: Math.round(p.lon * 100) / 100 }
}
// The key of the detected place is ""
function placeKey(p) { return p.lat.toFixed(2) + "," + p.lon.toFixed(2) }
function parsePlaces(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { raw = null }
  var list = [], seen = {}
  ;(raw && Array.isArray(raw.places) ? raw.places : []).slice(0, MAX_PLACES).forEach(function(p) {
    p = place(p)
    if (p && !seen[placeKey(p)]) { seen[placeKey(p)] = true; list.push(p) }
  })
  var selected = raw && typeof raw.selected === "string" && seen[raw.selected] ? raw.selected : ""
  return { places: list, selected: selected }
}
function geocodeUrl(q, language) {
  var lang = /^[a-z]{2}/.exec(language || "")
  return "https://geocoding-api.open-meteo.com/v1/search?count=6&language=" + (lang ? lang[0] : "en") + "&format=json&name=" + encodeURIComponent(q)
}
// Places found, [] for none, null when the answer is not one
function geocodeResults(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  if (!raw || typeof raw !== "object") return null
  var out = [], seen = {}
  ;(Array.isArray(raw.results) ? raw.results : []).slice(0, 6).forEach(function(r) {
    if (!r) return
    var parts = [r.admin1, r.country_code === "DE" ? "" : r.country].map(clean).filter(function(s) { return s !== "" })
    var p = place({ name: r.name, region: parts.join(", "), lat: r.latitude, lon: r.longitude })
    if (p && !seen[placeKey(p)]) { seen[placeKey(p)] = true; out.push(p) }
  })
  return out
}

// ---- pages of Deutscher Wetterdienst, one for each part of the country
var DWD = "https://www.dwd.de/DE/wetter/"
var DWD_WARNINGS = DWD + "warnungen_gemeinden/warnWetter_node.html"
var DWD_REGIONS = [
  [/nordrhein/i, "nordrhein-westfalen/nrw"], [/niedersachsen|bremen/i, "niedersachsen_bremen/nib"],
  [/sachsen-anhalt/i, "sachsen-anhalt/saa"], [/sachsen/i, "sachsen/sac"], [/th(ü|ue)ringen/i, "thueringen/thu"],
  [/bayern/i, "bayern/bayern"], [/baden/i, "baden-wuerttemberg/bawue"], [/hessen/i, "hessen/hessen"],
  [/berlin|brandenburg/i, "berlin-brandenburg/bbb"], [/mecklenburg/i, "mecklenburg-vorpommern/mvp"],
  [/schleswig|hamburg/i, "schleswig-holstein_hamburg/shh"], [/rheinland|saarland/i, "rheinland-pfalz-saarland/rps"]
]
function dwdUrl(state) {
  for (var i = 0; i < DWD_REGIONS.length; i++)
    if (DWD_REGIONS[i][0].test(state || "")) return DWD + "wetterundklima_vorort/" + DWD_REGIONS[i][1] + "_node.html"
  return DWD + "wetterundklima_vorort/_node.html"
}

var DEMOS = ["clear", "clouds", "overcast", "sunset", "rain", "storm", "snow", "fog", "night"]

// A shower for the previews, so the chart can be seen on a dry day
function demoRadar(name, now) {
  if (name !== "rain" && name !== "storm") return []
  var out = [], base = Math.floor(now.getTime() / 300000) * 300000
  for (var i = 0; i < 25; i++) {
    var x = name === "rain" ? (i - 4) / 13 : (i + 3) / 20
    var rate = x < 0 || x > 1 ? 0 : Math.sin(x * Math.PI) * (name === "rain" ? 4 : 22) * (0.75 + 0.25 * Math.sin(i * 1.9))
    out.push({ time: new Date(base + i * 300000), rate: rate })
  }
  return out
}

// ---- radar map: Web Mercator metres, same as in fetch-radar and build-map.py
var MAP = { west: 600000, south: 5950000, east: 1720000, north: 7390000 }
// Position on the map, 0..1 from the top left; null outside
function mapPoint(lat, lon) {
  var r = 6378137, rad = Math.PI / 180
  var x = (lon * rad * r - MAP.west) / (MAP.east - MAP.west)
  var y = (MAP.north - r * Math.log(Math.tan(Math.PI / 4 + lat * rad / 2))) / (MAP.north - MAP.south)
  return x >= 0 && x <= 1 && y >= 0 && y <= 1 ? { x: x, y: y } : null
}
// The detail map: vector paths and names made by build-map.py, in kilometres
// from the top left corner (1120 x 1440)
function parseMap(text) {
  var raw
  try { raw = JSON.parse(text) } catch (e) { return null }
  return raw && raw.far && raw.near && Array.isArray(raw.towns) && Array.isArray(raw.riverNames) ? raw : null
}
// Names for the visible part: the place itself, then the largest towns, then
// rivers, each only where it covers no other. `view` is {x, y, w, h} in
// kilometres, `scale` pixels per kilometre, `letter` the width of a letter and
// `line` the height of a line in pixels.
function mapNames(map, view, scale, place, letter, line) {
  var taken = [], out = []
  function put(name, x, y, kind, gap) {
    return kind === "river" ? set(name, x, y, kind, gap, false) : set(name, x, y, kind, gap, false) || set(name, x, y, kind, gap, true)
  }
  function set(name, x, y, kind, gap, left) {
    var px = (x - view.x) * scale, py = (y - view.y) * scale, w = name.length * letter + 10
    var box = kind === "river" ? [px - w / 2, py - line / 2, px + w / 2, py + line / 2] : left ? [px - w, py - line / 2, px + 5, py + line / 2] : [px - 5, py - line / 2, px + w, py + line / 2]
    if (box[0] < 2 || box[1] < 2 || box[2] > view.w * scale - 2 || box[3] > view.h * scale - 2) return false
    for (var i = 0; i < taken.length; i++) {
      var t = taken[i]
      if (box[0] < t[2] + gap && box[2] > t[0] - gap && box[1] < t[3] + gap && box[3] > t[1] - gap) return false
    }
    taken.push(box)
    out.push({ name: name, x: x, y: y, kind: kind, left: left })
    return true
  }
  // Corners with the clock, the buttons and the source
  taken.push([0, 0, 96, 58], [view.w * scale - 44, 0, view.w * scale, 112], [view.w * scale - 160, view.h * scale - 20, view.w * scale, view.h * scale])
  if (place) {
    // On the side where it hides no larger town
    var hides = map.towns.slice(0, 200).some(function(t) {
      var dx = (t[1] - place.x) * scale
      return t[0] !== place.name && dx > 0 && dx < place.name.length * letter + 14 && Math.abs(t[2] - place.y) * scale < line
    })
    if (!set(place.name, place.x, place.y, "place", 0, hides)) put(place.name, place.x, place.y, "place", 0)
  }
  var close = scale > 1, next = 0
  function towns(count) {
    for (; next < map.towns.length && count > 0; next++) {
      var t = map.towns[next]
      if (place && t[0] === place.name && Math.abs(t[1] - place.x) + Math.abs(t[2] - place.y) < 12) continue
      if (put(t[0], t[1], t[2], "town", close ? 5 : 12)) count--
    }
  }
  towns(close ? 7 : 13)
  var cx = view.x + view.w / 2, cy = view.y + view.h / 2
  map.riverNames.forEach(function(r) {
    var spots = r.slice(1).filter(function(p) { return p[0] > view.x && p[0] < view.x + view.w && p[1] > view.y && p[1] < view.y + view.h })
    if (spots.length < (close ? 1 : 20) || !close && /kanal/i.test(r[0])) return
    spots.sort(function(a, b) { return Math.hypot(a[0] - cx, a[1] - cy) - Math.hypot(b[0] - cx, b[1] - cy) })
    for (var k = 0; k < spots.length; k++) if (put(r[0], spots[k][0], spots[k][1], "river", 4)) return
  })
  if (close) towns(20)
  return out
}
function parseRadarMap(line) {
  var raw
  try { raw = JSON.parse(line) } catch (e) { return null }
  if (!raw || num(raw.run) === null || !Array.isArray(raw.frames)) return null
  var frames = raw.frames.slice(0, 40).filter(function(f) {
    return f && num(f.time) !== null && /^\/[\w\/.-]+\/gfilios\.wetter\/\d+-\d+\.png$/.test(f.file)
  }).map(function(f) { return { time: f.time, file: f.file } })
  return frames.length === 0 ? null : { run: raw.run, last: raw.last === true, frames: frames }
}
// The two pictures around a moment and how far it is between them
function framesAt(frames, time) {
  if (frames.length === 0) return { first: -1, second: -1, blend: 0 }
  var i = 0
  while (i < frames.length - 1 && frames[i + 1].time <= time) i++
  var j = Math.min(i + 1, frames.length - 1)
  var f = j === i ? 0 : clamp((time - frames[i].time) / (frames[j].time - frames[i].time), 0, 1)
  return { first: i, second: j, blend: f }
}

function demo(name) {
  var base = { sunElev: 32, cover: 0.05, storm: 0, rain: 0, snow: 0, fog: 0, wind: 0.2, thunder: false, glow: 1, moonLit: 0.7, sunX: 0.76, sunY: 0.15 }
  var sets = {
    clear: {}, clouds: { cover: 0.5 }, overcast: { cover: 1 },
    sunset: { sunElev: 2, cover: 0.45, glow: 0.6, sunX: 0.78, sunY: 0.22 },
    rain: { cover: 0.95, rain: 0.7, storm: 0.4, wind: 0.35 },
    storm: { cover: 1, rain: 1, storm: 1, wind: 0.7, thunder: true, glow: 0.45, sunElev: 8 },
    snow: { cover: 0.9, snow: 0.8, sunElev: 12 }, fog: { cover: 0.8, fog: 0.85, sunElev: 10 },
    night: { sunElev: -30, cover: 0.25, glow: 0, sunX: 0.78, sunY: 0.13 }
  }
  if (!sets.hasOwnProperty(name)) return null
  for (var k in sets[name]) base[k] = sets[name][k]
  return base
}

function compass(deg) { return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Math.round((((deg % 360) + 360) % 360) / 45) % 8] }

if (typeof module !== "undefined") module.exports = { mapPoint: mapPoint, parseMap: parseMap, mapNames: mapNames, parseRadarMap: parseRadarMap, framesAt: framesAt, nowcast: nowcast, barHeight: barHeight, demoRadar: demoRadar, alertWords: alertWords, alertKey: alertKey, clean: clean, parsePlaces: parsePlaces, placeKey: placeKey, geocodeUrl: geocodeUrl, geocodeResults: geocodeResults, dwdUrl: dwdUrl, DWD_REGIONS: DWD_REGIONS, DWD_WARNINGS: DWD_WARNINGS, DEMOS: DEMOS, number: number, barText: barText, parse: parse, upcoming: upcoming, days: days, sun: sun, sunTimes: sunTimes, scene: scene, demo: demo, compass: compass, icon: icon, moonLit: moonLit }
