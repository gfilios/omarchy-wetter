import QtQuick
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
  property bool zoomed: false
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
        root.film = next
        root.moment = first ? next.run : Math.max(root.start, Math.min(root.end, root.moment + shift))
        if (next.last && first) begin.start()
        else if (next.last && !root.touched) begin.start()
      }
    }
  }
  property bool touched: false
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

    Item {
      id: world
      readonly property real zoom: root.zoomed ? 3 : 1
      width: map.width * zoom
      height: map.height * zoom
      x: root.place ? Math.max(map.width - width, Math.min(0, map.width / 2 - root.place.x * width)) : 0
      y: root.place ? Math.max(map.height - height, Math.min(0, map.height / 2 - root.place.y * height)) : 0

      Image { id: land; anchors.fill: parent; source: Qt.resolvedUrl("map/land.svg"); sourceSize: Qt.size(1120, 1440); mipmap: true; asynchronous: true; opacity: 0.13 }
      Repeater {
        id: pictures
        model: root.frames
        Image {
          required property var modelData
          visible: false
          asynchronous: true
          cache: false
          smooth: false
          source: "file://" + modelData.file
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
      Image { anchors.fill: parent; source: Qt.resolvedUrl("map/borders.svg"); sourceSize: Qt.size(1120, 1440); mipmap: true; asynchronous: true; opacity: 0.55 }

      Repeater {
        model: Model.mapCities(root.zoomed ? null : root.place)
        Item {
          id: city
          required property var modelData
          x: modelData.x * world.width; y: modelData.y * world.height
          Rectangle { width: Style.space(3); height: width; radius: width / 2; x: -width / 2; y: -width / 2; color: "#ffffff"; opacity: 0.8 }
          Label { x: Style.space(4); y: -height / 2; text: city.modelData.name; opacity: 0.75; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.45) }
        }
      }
      Item {
        visible: root.place !== null
        x: root.place ? root.place.x * world.width : 0
        y: root.place ? root.place.y * world.height : 0
        Rectangle { width: Style.space(10); height: width; radius: width / 2; x: -width / 2; y: -width / 2; color: "#ffb02e"; border.width: 2; border.color: "#ffffff" }
        Label { x: Style.space(8); y: -height / 2; text: root.placeName; font.bold: true; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.6) }
      }
    }

    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.zoomed = !root.zoomed }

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
      Label { text: root.film ? root.strings.t(root.moment > root.film.run ? "radar.forecast" : "radar.measured") : ""; color: root.film && root.moment > root.film.run ? "#ffd76a" : "#dfe6f2" }
    }
    Label { anchors { right: parent.right; top: parent.top; margins: Style.space(8) } text: root.zoomed ? "\u{F06EC}" : "\u{F06ED}"; font.pixelSize: Style.space(18); opacity: 0.85 }
    Label { anchors { right: parent.right; bottom: parent.bottom; margins: Style.space(6) } text: "DWD · GeoBasis-DE / BKG"; font.pixelSize: Style.space(9); opacity: 0.6 }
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
