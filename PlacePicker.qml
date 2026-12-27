import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// The list of places and the search for new ones. Searching asks Open-Meteo's
// free geocoder, and only while something is typed here.
Item {
  id: root
  property var entries: []   // { key, name, detail, weather, auto }
  property string selected: ""
  property bool active: false
  required property var strings
  signal picked(string key)
  signal added(var place)
  signal removed(string key)
  signal dismissed()

  property var results: []
  property bool searched: false
  property bool searchFailed: false
  implicitHeight: list.implicitHeight

  onActiveChanged: {
    input.text = ""; results = []; searched = false; searchFailed = false
    if (active) Qt.callLater(function() { input.forceActiveFocus() })
    else input.focus = false
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: "#ffffff"
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }
  component Entry: Rectangle {
    id: entry
    property string glyph
    property string name
    property string detail
    property string side
    property bool current: false
    property bool removable: false
    signal chosen()
    signal dropped()
    width: list.width
    height: Style.space(38)
    radius: Style.space(6)
    color: current ? Qt.rgba(1, 1, 1, 0.20) : area.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: entry.chosen() }
    Label { id: mark; x: Style.space(8); width: Style.space(24); anchors.verticalCenter: parent.verticalCenter; text: entry.glyph; font.pixelSize: Style.space(16) }
    Column {
      anchors { left: mark.right; right: value.left; rightMargin: Style.space(6); verticalCenter: parent.verticalCenter }
      Label { width: parent.width; text: entry.name; font.bold: entry.current }
      Label { width: parent.width; visible: text !== ""; text: entry.detail; font.pixelSize: Style.font.bodySmall; color: "#d5deec" }
    }
    Label { id: value; anchors { right: drop.left; verticalCenter: parent.verticalCenter } text: entry.side; font.pixelSize: Style.space(16) }
    Label {
      id: drop
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      width: Style.space(34)
      horizontalAlignment: Text.AlignHCenter
      text: entry.removable ? "\u{F0156}" : ""
      opacity: dropArea.containsMouse ? 1 : 0.6
      MouseArea { id: dropArea; enabled: entry.removable; anchors.fill: parent; anchors.margins: -Style.space(6); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: entry.dropped() }
    }
  }

  Timer { id: pause; interval: 350; onTriggered: root.search() }
  function search() {
    var q = input.text.trim()
    if (q.length < 2) { results = []; searched = false; return }
    if (geo.running) { pause.restart(); return }
    geo.query = q
    geo.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "8", "--max-filesize", "200000", Model.geocodeUrl(q, Commons.I18n.language)]
    geo.running = true
  }
  Process {
    id: geo
    property string query: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (geo.query !== input.text.trim()) return
        var found = Model.geocodeResults(text)
        root.searchFailed = found === null
        root.results = found || []
        root.searched = true
      }
    }
  }

  Column {
    id: list
    width: parent.width
    spacing: Style.space(2)
    Repeater {
      model: root.entries
      Entry {
        required property var modelData
        glyph: modelData.auto ? "\u{F01A4}" : "\u{F034E}"
        name: modelData.name
        detail: modelData.detail
        side: modelData.weather ? Model.icon(modelData.weather.icon) + " " + Model.number(modelData.weather.temp, 0) + "°" : "…"
        current: modelData.key === root.selected
        removable: !modelData.auto
        onChosen: root.picked(modelData.key)
        onDropped: root.removed(modelData.key)
      }
    }
    Item { width: 1; height: Style.space(6) }
    Rectangle {
      width: list.width
      height: Style.space(36)
      radius: Style.space(6)
      color: Qt.rgba(0, 0, 0, 0.30)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, input.activeFocus ? 0.65 : 0.25)
      Label { id: glass; x: Style.space(8); width: Style.space(24); anchors.verticalCenter: parent.verticalCenter; text: "\u{F0349}"; font.pixelSize: Style.space(16) }
      TextInput {
        id: input
        anchors { left: glass.right; right: parent.right; rightMargin: Style.space(8); verticalCenter: parent.verticalCenter }
        color: "#ffffff"
        selectionColor: "#5b8fd0"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        maximumLength: 60
        clip: true
        onTextEdited: { root.searched = false; pause.restart() }
        onAccepted: if (root.searched && root.results.length > 0) root.added(root.results[0])
        Keys.onEscapePressed: root.dismissed()
        Label { visible: input.text === ""; text: root.strings.t("place.search"); color: "#c3cee0" }
      }
    }
    Repeater {
      model: root.results
      Entry {
        required property var modelData
        glyph: "\u{F0415}"
        name: modelData.name
        detail: modelData.region
        onChosen: root.added(modelData)
      }
    }
    Label {
      visible: root.searched && root.results.length === 0
      x: Style.space(8)
      text: root.strings.t(root.searchFailed ? "place.failed" : "place.none")
      color: "#d5deec"
    }
  }
}
