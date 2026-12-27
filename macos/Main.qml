import QtQuick
import Quickshell.Io
import qs.Commons
import Wetter.Native
import "Model.js" as Model

// The macOS edition of BarWidget.qml: the weather in the menu bar, and the
// card in a window below it. Asks for new data every 15 minutes.
Window {
  id: root

  // Every place's weather by key; "" is the place detected from the IP address
  property var cache: ({})
  property var failures: ({})
  property var queue: []
  property string stored: Native.read(storePath)
  readonly property var saved: Model.parsePlaces(stored)
  readonly property string selected: saved.selected
  readonly property var weather: cache[selected] || null
  readonly property bool failed: failures[selected] === true
  readonly property var chosen: saved.places.find(function(p) { return Model.placeKey(p) === selected }) || null
  readonly property string placeName: chosen ? chosen.name : weather ? weather.place : ""
  readonly property var entries: [{ key: "", name: cache[""] && cache[""].place || catalog.t("place.here"), detail: catalog.t("place.auto"), weather: cache[""] || null, auto: true }]
    .concat(saved.places.map(function(p) { var k = Model.placeKey(p); return { key: k, name: p.name, detail: p.region, weather: cache[k] || null, auto: false } }))
  property bool popupOpen: false
  property string demo: ""
  property date now: new Date()
  readonly property var scene: demo !== "" ? Model.demo(demo) : weather ? Model.scene(weather, now) : null
  readonly property alias view: card

  // Rain on the radar changes quickly, so opening asks again after five minutes
  onPopupOpenChanged: {
    Native.highlight(popupOpen)
    if (popupOpen) {
      now = new Date()
      request(selected, 300000)
      place()
      visible = true
      Native.activate(root)
      keys.forceActiveFocus()
    } else {
      visible = false
      Native.giveBackFocus()
      card.picking = false; card.mapping = false; card.openAlert = ""; demo = ""
    }
  }
  onSelectedChanged: request(selected, 900000)

  // ---- places, kept in a small file of their own
  readonly property string storePath: Native.dataPath + "/places.json"
  function save(places, key) {
    var text = JSON.stringify({ places: places, selected: key }, null, 2) + "\n"
    if (!Native.write(storePath, text)) console.warn("could not write", storePath)
    stored = text
  }
  function pick(key) { demo = ""; save(saved.places, key) }
  function add(place) {
    var k = Model.placeKey(place)
    demo = ""
    save(saved.places.filter(function(p) { return Model.placeKey(p) !== k }).slice(0, 11).concat([place]), k)
  }
  function remove(key) {
    save(saved.places.filter(function(p) { return Model.placeKey(p) !== key }), key === selected ? "" : selected)
  }
  function step(by) {
    var i = entries.findIndex(function(e) { return e.key === selected })
    if (entries.length > 1) pick(entries[(i + by + entries.length) % entries.length].key)
  }

  // ---- fetching, one place after the other
  function request(key, maxAge) {
    var w = cache[key]
    if (w && Date.now() - w.fetched < maxAge) return
    if (queue.indexOf(key) < 0 && !(proc.running && proc.key === key)) queue = queue.concat([key])
    next()
  }
  function next() {
    if (proc.running || queue.length === 0) return
    var key = queue[0]
    queue = queue.slice(1)
    var p = saved.places.find(function(p) { return Model.placeKey(p) === key })
    if (key !== "" && !p) { next(); return }
    proc.key = key
    proc.command = [proc.script].concat(p ? [p.lat.toFixed(2), p.lon.toFixed(2), p.name] : [])
    proc.running = true
  }
  function refresh() {
    now = new Date()
    request(selected, 0)
  }
  function stepDemo(by) {
    var i = Model.DEMOS.indexOf(demo)
    demo = Model.DEMOS[(i + by + Model.DEMOS.length) % Model.DEMOS.length]
  }

  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: proc
    property string key: ""
    readonly property string script: Qt.resolvedUrl("fetch").toString().replace(/^file:\/\//, "")
    onExited: Qt.callLater(root.next)
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = text.length > 1048576 ? null : Model.parse(text)
        var f = Object.assign({}, root.failures); f[proc.key] = !parsed; root.failures = f
        if (!parsed) return
        parsed.fetched = Date.now()
        var c = Object.assign({}, root.cache); c[proc.key] = parsed; root.cache = c
      }
    }
  }

  Timer {
    interval: 60000
    running: true
    repeat: true
    property int ticks: 0
    onTriggered: {
      root.now = new Date()
      // Every 15 minutes, or every 2 after a failure
      if (++ticks % (root.failed ? 2 : 15) === 0) root.refresh()
    }
  }
  Component.onCompleted: refresh()

  // ---- the item in the menu bar
  readonly property var status: [weather ? Model.icon(weather.icon) : "\u{F0590}", weather ? Model.number(weather.temp, 0) + "°" : "",
    weather !== null && weather.alerts.length > 0, placeName !== "" ? catalog.t("tooltipPlace").arg(placeName) : catalog.t("tooltip")]
  onStatusChanged: Native.setStatus(status[0], status[1], status[2], status[3])
  property real closedAt: 0
  Connections {
    target: Native
    function onClicked() {
      // The click that took the focus away has closed the card already
      if (!root.popupOpen && Date.now() - root.closedAt < 250) return
      root.popupOpen = !root.popupOpen
    }
    function onClickedElsewhere() { root.dismiss() }
    function onRefreshRequested() { root.refresh() }
    function onPreviewRequested() { root.popupOpen = true; card.picking = false; card.mapping = false; root.demo = Model.DEMOS[0] }
  }

  // ---- the window: below the item, inside the screen, scrolling when it is too long
  flags: Qt.Tool | Qt.FramelessWindowHint
  color: "transparent"
  width: Style.space(400)
  height: 600
  property real room: 2000
  readonly property real wanted: Math.min(room, Math.ceil(card.implicitHeight))
  onWantedChanged: height = wanted
  function place() {
    var a = Native.anchor(), s = Native.screenArea()
    room = s.height - 12
    x = Math.round(Math.max(s.x + 8, Math.min(s.x + s.width - width - 8, a.x + a.width / 2 - width / 2)))
    y = Math.round(s.y + 4)
    height = wanted
  }
  function dismiss() { if (popupOpen && shotsFolder === "") { closedAt = Date.now(); popupOpen = false } }
  onActiveChanged: if (!active) dismiss()

  // Escape closes; left and right step through the places, the preview or
  // the pictures of the radar map; space plays them, plus and minus zoom, 0 goes to the place and back
  Item {
    id: keys
    focus: true
    Keys.onEscapePressed: if (card.mapping) card.mapping = false; else root.popupOpen = false
    Keys.onSpacePressed: if (card.map) { card.map.touched = true; card.map.toggle() }
    Keys.onPressed: function(event) {
      if (!card.map) return
      if (event.text === "+") card.map.zoomBy(2)
      else if (event.text === "-") card.map.zoomBy(0.5)
      else if (event.text === "0") card.map.toggleZoom()
      else return
      event.accepted = true
    }
    function frame(by) { if (card.map && card.map.film) { card.map.touched = true; card.map.step(by) } }
    Keys.onLeftPressed: card.mapping ? frame(-1) : root.demo !== "" ? root.stepDemo(-1) : root.step(-1)
    Keys.onRightPressed: card.mapping ? frame(1) : root.demo !== "" ? root.stepDemo(1) : root.step(1)
  }
  Flickable {
    anchors.fill: parent
    contentHeight: card.height
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    WeatherCard {
      id: card
      width: parent.width
      height: Math.max(implicitHeight, root.height)
      weather: root.weather
      scene: root.scene
      now: root.now
      failed: root.failed
      running: root.visible
      corner: Style.cornerRadius
      strings: catalog
      demo: root.demo
      onStepDemo: function(by) { root.stepDemo(by) }
      onEndDemo: root.demo = ""
      entries: root.entries
      selected: root.selected
      placeName: root.placeName
      onPickingChanged: {
        if (picking) root.entries.forEach(function(e) { root.request(e.key, 900000) })
        else keys.forceActiveFocus()
      }
      onPick: function(key) { root.pick(key) }
      onAdd: function(place) { root.add(place) }
      onRemove: function(key) { root.remove(key) }
      onOpenUrl: function(url) { root.popupOpen = false; Qt.openUrlExternally(url) }
    }
  }

  // Wetter --shots FOLDER, to look at everything after a change
  Loader { active: shotsFolder !== ""; source: "Shots.qml"; onLoaded: { item.app = root; item.folder = shotsFolder } }
}
