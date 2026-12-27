const M = require("../Model.js"), assert = require("assert"), fs = require("fs")
assert.strictEqual(M.parse("<html>"), null)
assert.strictEqual(M.parse('{"current":{}}'), null)
// Sun over Kassel, 21 June and 27 December: textbook noon heights
assert(Math.abs(M.sun(new Date("2026-06-21T11:24:00Z"), 51.32, 9.5).elevation - 62.1) < 0.4)
assert(Math.abs(M.sun(new Date("2026-12-27T11:23:00Z"), 51.32, 9.5).elevation - 15.4) < 0.4)
const t = M.sunTimes(new Date("2026-12-27T12:00:00+01:00"), 51.32, 9.5)
console.log("rise", t.rise.toLocaleTimeString("de"), "set", t.set.toLocaleTimeString("de"))
const raw = { place: "<img src=x>", station: "S", lat: 51.32, lon: 9.5, current: { timestamp: "2026-12-27T09:30:00Z", temperature: 1, icon: "evil", condition: "snow", cloud_cover: 90, precipitation_10: 0.2 }, hourly: [], alerts: [{ severity: "severe", onset: "2026-12-27T23:00:00Z", expires: null, de: { headline: "Sturm", description: "a \n  b" } }, { de: {} }, null] }
const w = M.parse(JSON.stringify(raw))
assert.strictEqual(w.icon, "cloudy"); assert.strictEqual(w.alerts.length, 1)
const s = M.scene(w, new Date("2026-12-27T09:30:00Z"))
assert(s.snow > 0.4 && s.rain === 0)
assert.strictEqual(M.demo("constructor"), null)
M.DEMOS.forEach(d => assert(M.demo(d)))
assert.strictEqual(M.number(-0.3, 0), "0"); assert.strictEqual(M.number(-4.5, 1, ","), "\u22124,5"); assert.strictEqual(M.number(4.5, 1), "4.5")
const noon = new Date(2026, 11, 27, 12), hour = (h, temp) => ({ time: new Date(2026, 11, 27, h), temp: temp, rain: 0, chance: null, icon: "cloudy" })
assert.strictEqual(M.barText({ temp: 1.2, hours: [hour(3, -4.2), hour(12, 1), hour(15, 3.4)] }, noon), "1\u00b0  \u22124\u00b0/3\u00b0")
assert.strictEqual(M.barText({ temp: 7, hours: [] }, noon), "7\u00b0")
assert.strictEqual(M.compass(240), "SW"); assert.strictEqual(M.compass(-10), "N")
if (process.argv[2]) {
  const live = M.parse(fs.readFileSync(process.argv[2], "utf8")); assert(live)
  console.log(M.days(live.hours, new Date(), 7).map(d => [d.date.toDateString(), d.min, d.max, d.rain.toFixed(1), d.icon].join(" ")).join("\n"))
  console.log(M.upcoming(live.hours, new Date(), 24).length, "hours", M.scene(live, new Date()))
}
// Plain text only: every Text in the card goes through Label
const card = fs.readFileSync(__dirname + "/../WeatherCard.qml", "utf8")
assert.strictEqual((card.match(/\bText \{/g) || []).length, 1); assert(/textFormat: Text\.PlainText/.test(card))
const pick = fs.readFileSync(__dirname + "/../PlacePicker.qml", "utf8")
assert.strictEqual((pick.match(/\bText \{/g) || []).length, 1); assert(/textFormat: Text\.PlainText/.test(pick))
// Places
assert.deepStrictEqual(M.parsePlaces("nonsense"), { places: [], selected: "" })
const pl = M.parsePlaces(JSON.stringify({ places: [{ name: "<b>Köln</b>", lat: 50.9333, lon: 6.95 }, { name: "x", lat: 99, lon: 0 }, null], selected: "50.93,6.95" }))
assert.strictEqual(pl.places.length, 1); assert(!/[<>]/.test(pl.places[0].name)); assert.strictEqual(pl.selected, "50.93,6.95")
assert.strictEqual(M.parsePlaces('{"places":[],"selected":"1.00,2.00"}').selected, "")
assert.strictEqual(M.geocodeResults("<html>"), null); assert.deepStrictEqual(M.geocodeResults("{}"), [])
assert.strictEqual(M.geocodeResults('{"results":[{"name":"Paris","admin1":"Île-de-France","country":"Frankreich","country_code":"FR","latitude":48.86,"longitude":2.35}]}')[0].region, "Île-de-France, Frankreich")
assert(M.geocodeUrl("a&b c", "pt-BR").endsWith("language=pt&format=json&name=a%26b%20c")); assert(M.geocodeUrl("x", "&evil").includes("language=en&"))
for (const [s, u] of [["Nordrhein-Westfalen", "nrw"], ["Niedersachsen", "nib"], ["Sachsen-Anhalt", "saa"], ["Freistaat Sachsen", "sac"], ["Freie Hansestadt Bremen", "nib"], ["Freie und Hansestadt Hamburg", "shh"], ["Land Berlin", "bbb"], ["Thüringen", "thu"], ["Saarland", "rps"]])
  assert(M.dwdUrl(s).endsWith("/" + u + "_node.html"), s)
assert(M.dwdUrl("").endsWith("vorort/_node.html"))
// Warnings
assert.strictEqual(w.alerts[0].level, 3); assert.strictEqual(w.alerts[0].expires, null)
assert.strictEqual(M.alertWords(w.alerts[0], "de").description, "a\nb"); assert.strictEqual(M.alertWords(w.alerts[0], "fr").title, "Sturm")
// Rain ahead: [rates per five minutes] => kind, minutes
const t0 = new Date("2026-12-27T12:00:00Z")
const radar = rates => Array.from({ length: 25 }, (_, i) => ({ time: new Date(+t0 + i * 300000), rate: rates[i] || 0 }))
const cast = rates => { const n = M.nowcast(radar(rates), t0); return n && [n.kind, n.minutes, n.strength] }
assert.strictEqual(cast([]), null); assert.strictEqual(cast([0.05, 0.05]), null); assert.strictEqual(M.nowcast([], t0), null)
assert.deepStrictEqual(cast([1, 1, 3]), ["until", 15, "moderate"])
assert.deepStrictEqual(cast(Array(25).fill(12)), ["on", 125, "heavy"])
assert.deepStrictEqual(cast([0, 0, 1, 0, 0, 1]), ["from", 20, "light"])       // ten dry minutes: one shower
assert.deepStrictEqual(cast([0, 0, 1, 0, 0, 0, 1]), ["from", 5, "light"])     // fifteen: two
assert.deepStrictEqual(cast([0, 0].concat(Array(23).fill(1))), ["fromOn", 115, "light"])
assert.strictEqual(M.nowcast(radar([1, 1]), new Date(+t0 + 3600000)), null)   // over by now
assert.strictEqual(M.barHeight(0), 0); assert.strictEqual(M.barHeight(500), 1)
assert(M.nowcast(M.demoRadar("rain", t0), t0).kind === "from" && M.nowcast(M.demoRadar("storm", t0), t0).kind === "until" && M.nowcast(M.demoRadar("clear", t0), t0) === null)
// Radar map
const near = (p, x, y) => Math.abs(p.x - x) < 0.002 && Math.abs(p.y - y) < 0.002
assert(near(M.mapPoint(51.32, 9.5), 0.4085, 0.4937)); assert.strictEqual(M.mapPoint(39.57, 2.65), null)
const geo = M.parseMap(fs.readFileSync(__dirname + "/../map/map.json", "utf8")); assert(geo); assert.strictEqual(M.parseMap("{}"), null)
const home = { name: "Kassel", x: 0.4085 * 1120, y: 0.4937 * 1440 }
const whole = M.mapNames(geo, { x: 0, y: 0, w: 1120, h: 1440 }, 0.33, home, 7, 14).map(n => n.name)
assert.strictEqual(whole[0], "Kassel"); assert(whole.includes("Berlin") && whole.includes("Hamburg") && whole.includes("Rhein")); assert(new Set(whole).size === whole.length)
const near7 = M.mapNames(geo, { x: 65, y: 630, w: 160, h: 206 }, 2.32, { name: "Neuss", x: 144.9, y: 733.4 }, 7, 14)
assert(near7.length > 12 && near7.filter(n => n.kind === "river").some(n => n.name === "Rhein"))
const file = "/run/user/1000/gfilios.wetter/1-2.png"
assert.strictEqual(M.parseRadarMap("x"), null)
assert.strictEqual(M.parseRadarMap(JSON.stringify({ run: 1, frames: [{ time: 1, file: "https://evil.example/a.png" }, { time: 1, file: "/gfilios.wetter/../1-2.png" }] })), null)
assert.strictEqual(M.parseRadarMap(JSON.stringify({ run: 1, last: true, frames: [{ time: 2, file }, null] })).frames.length, 1)
const fr = [0, 600, 1200].map(time => ({ time }))
assert.deepStrictEqual(M.framesAt(fr, 900), { first: 1, second: 2, blend: 0.5 }); assert.deepStrictEqual(M.framesAt(fr, 9999), { first: 2, second: 2, blend: 0 })
assert.deepStrictEqual(M.framesAt(fr, -5), { first: 0, second: 1, blend: 0 }); assert.strictEqual(M.framesAt([], 1).first, -1)
for (const f of ["fetch-radar", "build-map.py"]) for (const n of [600000, 5950000, 1720000, 7390000]) assert(fs.readFileSync(__dirname + "/../" + f, "utf8").includes(n), f)
assert.strictEqual((fs.readFileSync(__dirname + "/../RadarMap.qml", "utf8").match(/\bText \{/g) || []).length, 1)
// Both languages have the same strings
const keys = l => Object.keys(JSON.parse(fs.readFileSync(__dirname + "/../i18n/" + l + ".json", "utf8"))).sort()
assert.deepStrictEqual(keys("de"), keys("en"))
console.log("ok")
