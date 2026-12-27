import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// DWD's radar over Germany as a film: the last hour and the next two. Loads
// its pictures while it exists, so it is only created when opened.
Item {
  id: root
  required property var strings
  property real lat: 0
  property real lon: 0
  property string placeName: ""
  property color ground: "#1b2b47"

  readonly property var place: Model.mapPoint(lat, lon)
  property var film: null
  property bool failed: false
  readonly property var frames: film ? film.frames : []
  readonly property real start: frames.length ? frames[0].time : 0
  readonly property real end: frames.length ? frames[frames.length - 1].time : 0
  // The moment on show, in seconds
  property real moment: 0
  property bool playing: false
  readonly property var shown: Model.framesAt(frames, moment)

  // ---- the visible part of the map: middle in kilometres, and how close
  readonly property var geo: Model.parseMap(mapFile.text())
  FileView { id: mapFile; path: Qt.resolvedUrl("map/map.json").toString().replace(/^file:\/\//, ""); blockLoading: true }
  property real zoom: 1
  property real centerX: 560
  property real centerY: 720
  readonly property bool near: zoom > 2.2
  readonly property real pixels: Math.max(0.01, map.width / 1120 * zoom)
  readonly property real viewX: Math.max(0, Math.min(1120 - map.width / pixels, centerX - map.width / pixels / 2))
  readonly property real viewY: Math.max(0, Math.min(1440 - map.height / pixels, centerY - map.height / pixels / 2))
  Behavior on zoom { id: glide; enabled: false; NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  Behavior on centerX { enabled: glide.enabled; NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  Behavior on centerY { enabled: glide.enabled; NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }

  function look(z, x, y) {
    z = Math.max(1, Math.min(14, z))
    var w = 560 / z, h = 720 / z
    zoom = z
    centerX = Math.max(w, Math.min(1120 - w, x)); centerY = Math.max(h, Math.min(1440 - h, y))
    settle.restart()
  }
  // Keeps the spot under the pointer where it is
  function zoomAt(factor, px, py, smooth) {
    glide.enabled = smooth
    var z = Math.max(1, Math.min(14, zoom * factor)), next = map.width / 1120 * z
    var x = viewX + px / pixels, y = viewY + py / pixels
    look(z, x + (map.width / 2 - px) / next, y + (map.height / 2 - py) / next)
  }
  // Buttons and keys: towards the place as long as it is in the picture
  function zoomBy(factor) {
    var px = place ? (place.x * 1120 - viewX) * pixels : -1, py = place ? (place.y * 1440 - viewY) * pixels : -1
    if (px < 0 || py < 0 || px > map.width || py > map.height) { zoomAt(factor, map.width / 2, map.height / 2, true); return }
    glide.enabled = true
    look(zoom * factor, place.x * 1120, place.y * 1440)
  }
  function goHome() { glide.enabled = true; look(7, place ? place.x * 1120 : 560, place ? place.y * 1440 : 720) }
  function toggleZoom() { if (zoom > 1.05) { glide.enabled = true; look(1, 560, 720) } else goHome() }

  // Names are placed again when the view has come to rest
  property var names: []
  function placeNames() {
    names = geo && map.width > 0 ? Model.mapNames(geo, { x: viewX, y: viewY, w: map.width / pixels, h: map.height / pixels }, pixels,
      place ? { name: placeName, x: place.x * 1120, y: place.y * 1440 } : null, metrics.advanceWidth, metrics.height) : []
  }
  TextMetrics { id: metrics; font.family: Style.font.family; font.pixelSize: Style.font.bodySmall; text: "n" }
  Timer { id: settle; interval: 280; onTriggered: root.placeNames() }
  onPlaceNameChanged: settle.restart()
  onWidthChanged: settle.restart()
  Component.onCompleted: placeNames()
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property bool still: Style.duration(100) === 0

  implicitHeight: map.height + controls.height

  function step(by) { playing = false; moment = Math.max(start, Math.min(end, Math.round((moment - film.run) / 600 + by) * 600 + film.run)) }
  function toggle() {
    if (!playing && moment >= end) moment = start
    playing = !playing
  }
  function clock(t) { return locale.toString(new Date(t * 1000), "HH:mm") }

  component Label: Text {
    textFormat: Text.PlainText
    color: "#ffffff"
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }

  Process {
    id: proc
    running: true
    command: [Qt.resolvedUrl("fetch-radar").toString().replace(/^file:\/\//, "")]
    onExited: function(code) { root.failed = code !== 0 && root.film === null }
    stdout: SplitParser {
      onRead: function(line) {
        var next = line.length > 65536 ? null : Model.parseRadarMap(line)
        // A newer film replaces the one on show only when it is complete
        if (!next || root.film && root.film.run !== next.run && !next.last) return
        var first = root.film === null, shift = first ? 0 : next.run - root.film.run
        root.complete = next.last
        if (!first && shift === 0 && next.frames.length === root.frames.length) return
        // Pictures already there stay, so nothing flickers while more arrive
        if (shift !== 0) files.clear()
        next.frames.forEach(function(f, i) { if (i >= files.count || files.get(i).file !== f.file) files.insert(i, { file: f.file }) })
        root.film = next
        root.moment = first ? next.run : Math.max(root.start, Math.min(root.end, root.moment + shift))
        if (next.frames.length > 4 && !root.touched && !root.playing) begin.start()
      }
    }
  }
  property bool touched: false
  property bool complete: false
  // Shows the present for a moment, then starts the film
  Timer { id: begin; interval: 900; onTriggered: if (!root.touched && !root.still) root.playing = true }
  Timer { interval: 300000; running: true; repeat: true; onTriggered: proc.running = true }

  // Ten minutes in 0.45 seconds, with a rest at the end
  FrameAnimation {
    running: root.playing && root.frames.length > 1
    property real rest: 0
    onTriggered: {
      if (root.moment < root.end) { root.moment = Math.min(root.end, root.moment + Math.min(frameTime, 0.1) * 600 / 0.45); rest = 0 }
      else if ((rest += frameTime) > 1.4) { root.moment = root.start; rest = 0 }
    }
  }

  Item {
    id: map
    width: parent.width
    height: Math.round(width * 1440 / 1120)
    clip: true

    // Everything on the map, drawn in kilometres and scaled to the view
    Item {
      id: world
      width: 1120; height: 1440
      transformOrigin: Item.TopLeft
      scale: root.pixels
      x: -root.viewX * scale; y: -root.viewY * scale

      component Lines: Shape {
        id: lines
        property string svg: ""
        property color line: "transparent"
        property color fill: "transparent"
        property real thickness: 1
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: true
        ShapePath {
          strokeColor: lines.line; fillColor: lines.fill; strokeWidth: lines.line.a > 0 ? lines.thickness : -1
          cosmeticStroke: true
          joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap
          PathSvg { path: lines.svg }
        }
      }
      // The whole country in calm lines, and all the detail once zoomed in
      component Ground: Item {
        id: ground
        property var paths: null
        property real thickness: 1
        anchors.fill: parent
        Lines { svg: ground.paths ? ground.paths.land : ""; fill: "#2b3444"; line: "#8d97a8"; thickness: 0.8 }
        Lines { svg: ground.paths ? ground.paths.lakes : ""; fill: "#2f5f9e" }
        Lines { svg: ground.paths && ground.paths.streams || ""; line: "#3a6cab"; thickness: 0.9; opacity: Math.max(0, Math.min(1, root.zoom - 2.6)) }
        Lines { svg: ground.paths ? ground.paths.rivers : ""; line: "#4a86cc"; thickness: ground.thickness }
        Lines { svg: ground.paths && ground.paths.wide || ""; line: "#4a86cc"; fill: "#4a86cc"; thickness: 1.2 }
      }
      Ground { paths: root.geo ? root.geo.far : null; visible: !root.near }
      Loader {
        id: closeUp
        anchors.fill: parent
        active: root.geo !== null && (root.zoom > 1.05 || item !== null)
        visible: root.near
        sourceComponent: Ground { paths: root.geo.near; thickness: 1.2 + 0.15 * Math.min(6, root.zoom) }
      }

      Repeater {
        id: pictures
        model: ListModel { id: files }
        Image {
          required property string file
          visible: false
          asynchronous: true
          cache: false
          smooth: false
          source: "file://" + file
        }
      }
      ShaderEffect {
        anchors.fill: parent
        readonly property var first: pictures.count > 0 ? pictures.itemAt(Math.min(root.shown.first, pictures.count - 1)) : null
        readonly property var second: pictures.count > 0 ? pictures.itemAt(Math.min(root.shown.second, pictures.count - 1)) : null
        readonly property real blend: root.shown.blend
        readonly property point size: Qt.point(700, 900)
        visible: first !== null && second !== null && first.status === Image.Ready && second.status === Image.Ready
        fragmentShader: Qt.resolvedUrl("shaders/radar.frag.qsb")
      }
      Lines { svg: !root.geo ? "" : root.near ? root.geo.near.borders : root.geo.far.borders; line: Qt.rgba(1, 1, 1, 0.6); thickness: 1 }
    }

    Repeater {
      model: root.names
      Item {
        id: spot
        required property var modelData
        readonly property bool river: modelData.kind === "river"
        readonly property bool here: modelData.kind === "place"
        x: (modelData.x - root.viewX) * root.pixels; y: (modelData.y - root.viewY) * root.pixels
        Rectangle {
          visible: !spot.river
          width: spot.here ? Style.space(10) : Style.space(3); height: width; radius: width / 2
          x: -width / 2; y: -width / 2
          color: spot.here ? "#ffb02e" : "#ffffff"
          border.width: spot.here ? 2 : 0; border.color: "#ffffff"
        }
        Label {
          readonly property real off: spot.here ? Style.space(8) : Style.space(4)
          x: spot.river ? -width / 2 : spot.modelData.left ? -width - off : off; y: -height / 2
          text: spot.modelData.name
          color: spot.river ? "#9cc8ff" : "#ffffff"
          font.italic: spot.river; font.bold: spot.here
          opacity: spot.here || spot.river ? 1 : 0.85
          style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.55)
        }
      }
    }

    // Drag to move, scroll or pinch to zoom, click to go to the place and back
    MouseArea {
      anchors.fill: parent
      preventStealing: true
      cursorShape: dragged ? Qt.ClosedHandCursor : root.zoom > 1 ? Qt.OpenHandCursor : Qt.PointingHandCursor
      property bool dragged: false
      property point from
      property point origin
      onPressed: function(mouse) { dragged = false; glide.enabled = false; from = Qt.point(mouse.x, mouse.y); origin = Qt.point(root.centerX, root.centerY) }
      onPositionChanged: function(mouse) {
        if (!dragged && Math.hypot(mouse.x - from.x, mouse.y - from.y) < Style.space(5)) return
        dragged = true
        root.look(root.zoom, origin.x - (mouse.x - from.x) / root.pixels, origin.y - (mouse.y - from.y) / root.pixels)
      }
      onReleased: { if (!dragged) root.toggleZoom(); dragged = false }
      onCanceled: dragged = false
      onWheel: function(wheel) { root.zoomAt(Math.pow(2, wheel.angleDelta.y / 240), wheel.x, wheel.y, false); wheel.accepted = true }
    }
    PinchHandler {
      target: null
      onScaleChanged: function(delta) { root.zoomAt(delta, centroid.position.x, centroid.position.y, false) }
    }

    Label {
      anchors.centerIn: parent
      visible: root.film === null
      text: root.strings.t(root.failed ? "radar.failed" : "radar.loading")
      font.pixelSize: Style.font.body
      style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.6)
    }
    // The time on show
    Column {
      x: Style.space(10); y: Style.space(8)
      visible: root.film !== null
      Label { text: root.clock(Math.round(root.moment / 300) * 300); font.pixelSize: Style.space(22); font.bold: true; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.4) }
      Label { text: root.film ? root.strings.t(root.moment > root.film.run ? "radar.forecast" : "radar.measured") + (root.complete ? "" : " …") : ""; color: root.film && root.moment > root.film.run ? "#ffd76a" : "#dfe6f2" }
    }
    Column {
      anchors { right: parent.right; top: parent.top; margins: Style.space(8) }
      spacing: Style.space(6)
      Repeater {
        model: [["\u{F0415}", 2], ["\u{F0374}", 0.5], ["\u{F01A4}", 0]]
        Rectangle {
          id: knob
          required property var modelData
          visible: modelData[1] !== 0 || root.place !== null
          width: Style.space(26); height: width; radius: Style.space(6)
          color: Qt.rgba(0.05, 0.09, 0.16, 0.75)
          border.width: 1; border.color: Qt.rgba(1, 1, 1, knobArea.containsMouse ? 0.7 : 0.25)
          Label { anchors.centerIn: parent; text: knob.modelData[0]; font.pixelSize: Style.space(16) }
          MouseArea {
            id: knobArea
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: knob.modelData[1] === 0 ? root.goHome() : root.zoomBy(knob.modelData[1])
          }
        }
      }
    }
    Label { anchors { right: parent.right; bottom: parent.bottom; margins: Style.space(6) } text: "DWD · © BKG (dl-de/by-2-0)"; font.pixelSize: Style.space(9); opacity: 0.6 }
  }

  Item {
    id: controls
    anchors.top: map.bottom
    width: parent.width
    height: Style.space(62)
    enabled: root.frames.length > 1

    Label {
      id: play
      x: Style.space(4); y: Style.space(2)
      width: Style.space(34); height: Style.space(34)
      horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
      text: root.playing ? "\u{F03E4}" : "\u{F040A}"
      font.pixelSize: Style.space(20)
      opacity: !controls.enabled ? 0.4 : playArea.containsMouse ? 1 : 0.85
      MouseArea { id: playArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.touched = true; root.toggle() } }
    }
    Item {
      id: slider
      anchors { left: play.right; leftMargin: Style.space(8); right: parent.right; rightMargin: Style.space(14) }
      y: play.y; height: play.height
      function at(t) { return root.end > root.start ? (t - root.start) / (root.end - root.start) * width : 0 }
      Rectangle { width: parent.width; height: Style.space(4); radius: height / 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.22) }
      Rectangle { width: slider.at(root.moment); height: Style.space(4); radius: height / 2; anchors.verticalCenter: parent.verticalCenter; color: "#8fd3ff" }
      Rectangle { visible: root.film !== null; x: slider.at(root.film ? root.film.run : 0) - width / 2; width: 2; height: Style.space(12); anchors.verticalCenter: parent.verticalCenter; color: "#ffffff"; opacity: 0.8 }
      Rectangle { x: slider.at(root.moment) - width / 2; width: Style.space(14); height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter; color: "#ffffff" }
      MouseArea {
        anchors.fill: parent; anchors.margins: -Style.space(4)
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function seek(mouse) { root.touched = true; root.playing = false; root.moment = root.start + Math.max(0, Math.min(1, (mouse.x - Style.space(4)) / slider.width)) * (root.end - root.start) }
        onPressed: function(mouse) { seek(mouse) }
        onPositionChanged: function(mouse) { seek(mouse) }
      }
    }
    // Colors of the rain
    Row {
      anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Style.space(6) }
      spacing: Style.space(14)
      Repeater {
        model: [["light", "#8fd3ff"], ["moderate", "#4fa8ff"], ["heavy", "#c08bff"], ["extreme", "#ff5a7a"]]
        Row {
          id: step
          required property var modelData
          spacing: Style.space(5)
          Rectangle { width: Style.space(9); height: width; radius: width / 2; color: step.modelData[1]; anchors.verticalCenter: parent.verticalCenter }
          Label { text: root.strings.t("rain." + step.modelData[0]); color: "#dfe6f2" }
        }
      }
    }
  }
}
