import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Weather of Deutscher Wetterdienst in the bar; a click opens the card with
// the live sky, right click fetches again, middle click previews other skies. Asks for new data every 15 minutes.
BarWidget {
  id: root
  moduleName: "gfilios.wetter"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Every place's weather by key; "" is the place Omarchy detects
  property var cache: ({})
  property var failures: ({})
  property var queue: []
  readonly property var saved: Model.parsePlaces(store.text)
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

  function close() { popupOpen = false }
  // Rain on the radar changes quickly, so opening asks again after five minutes
  onPopupOpenChanged: if (popupOpen) request(selected, 300000); else { card.picking = false; card.mapping = false; card.openAlert = "" }
  onSelectedChanged: request(selected, 900000)

  // ---- places, kept in a small file of their own
  readonly property string storePath: Quickshell.env("HOME") + "/.local/state/omarchy/gfilios.wetter.json"
  WatchedFile { id: store; path: root.storePath }
  FileView { id: writer; path: root.storePath; preload: false; printErrors: false; atomicWrites: true }
  function save(places, key) {
    writer.setText(JSON.stringify({ places: places, selected: key }, null, 2) + "\n")
    writer.waitForJob()
    store.reread()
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

  // Follows the language picked in Omarchy; German and English are included
  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  function stepDemo(by) {
    var i = Model.DEMOS.indexOf(demo)
    demo = Model.DEMOS[(i + by + Model.DEMOS.length) % Model.DEMOS.length]
  }

  // `omarchy-shell gfilios.wetter toggle` opens the card, `... refresh` fetches,
  // `... radar` opens the radar map, `... demo storm` shows another sky (clear, clouds, overcast, sunset, rain,
  // storm, snow, fog, night) and `... demo off` the real one again.
  ShellIpc {
    target: "gfilios.wetter"
    function toggle(): void { root.popupOpen = !root.popupOpen }
    function refresh(): void { root.broadcast("refresh") }
    function places(): void { root.popupOpen = true; card.picking = true }
    function radar(): void { root.demo = ""; root.popupOpen = true; card.picking = false; card.mapping = card.canMap }
    function demo(name: string): void { root.demo = Model.demo(name) ? name : "" }
  }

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

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // A bar at the side has room for the temperature only
    text: !root.weather ? "\u{F0590}" : Model.icon(root.weather.icon) + " "
      + (root.vertical ? Model.number(root.weather.temp, 0) + "°" : Model.barText(root.weather, root.now))
    active: root.weather !== null && root.weather.alerts.length > 0
    tooltipText: root.placeName !== "" ? catalog.t("tooltipPlace").arg(root.placeName) : catalog.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.refresh()
      else if (mouseButton === Qt.MiddleButton) { root.demo = Model.DEMOS[0]; root.popupOpen = true }
      else root.popupOpen = !root.popupOpen
    }
  }

  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    padding: 0
    focusTarget: keys
    contentWidth: popup.fittedContentWidth(Style.space(400))
    contentHeight: popup.fittedContentHeight(card.implicitHeight)

    // Escape closes; left and right step through the places, the preview or
    // the pictures of the radar map; space plays them, plus and minus zoom, 0 goes to the place and back
    Item {
      id: keys
      focus: true
      Keys.onEscapePressed: if (card.mapping) card.mapping = false; else root.close()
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
        height: Math.max(implicitHeight, popup.contentHeight - popup.verticalContentInset)
        weather: root.weather
        scene: root.scene
        now: root.now
        failed: root.failed
        running: popup.visible
        corner: Math.max(0, Style.cornerRadius - 1)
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
        onOpenUrl: function(url) { root.close(); Util.execArgv(["omarchy-launch-browser", url]) }
      }
    }
  }
}
