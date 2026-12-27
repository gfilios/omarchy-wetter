import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Everything inside the popup: the sky with the numbers on dark glass.
Item {
  id: root
  property var weather: null
  property var scene: null
  property date now: new Date()
  property bool failed: false
  property bool running: false
  property real corner: 0
  required property var strings
  property string demo: ""
  signal stepDemo(int by)
  signal endDemo()
  property var entries: []
  property string selected: ""
  property string placeName: ""
  property bool picking: false
  signal pick(string key)
  signal add(var place)
  signal remove(string key)
  signal openUrl(string url)

  readonly property var hours: weather ? Model.upcoming(weather.hours, now, 24) : []
  readonly property var days: weather ? Model.days(weather.hours, now, 7) : []
  readonly property var sunTimes: weather ? Model.sunTimes(now, weather.lat, weather.lon) : ({ rise: null, set: null })
  readonly property real weekMin: days.reduce(function(m, d) { return Math.min(m, d.min) }, 99)
  readonly property real weekMax: days.reduce(function(m, d) { return Math.max(m, d.max) }, -99)
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int pad: Style.space(14)

  implicitHeight: column.implicitHeight + pad * 2

  function deg(v) { return Model.number(v, 0) + "°" }
  function clock(d) { return d ? locale.toString(d, "HH:mm") : "–" }
  function value(v, decimals, unit) { return v === null ? "–" : Model.number(v, decimals, Commons.I18n.decimal) + " " + unit }
  function tempColor(t) {
    var stops = [[-10, "#7aa7ff"], [0, "#7fd0ff"], [10, "#8fe3b0"], [20, "#ffd76a"], [30, "#ff8a4c"], [38, "#ff5a4c"]]
    if (t <= stops[0][0]) return stops[0][1]
    for (var i = 1; i < stops.length; i++) if (t <= stops[i][0]) {
      var f = (t - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0])
      var a = Qt.color(stops[i - 1][1]), b = Qt.color(stops[i][1])
      return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1)
    }
    return stops[stops.length - 1][1]
  }

  // The panels take on the color of the weather, so a blue sky stays blue
  readonly property bool gray: scene !== null && (scene.cover > 0.9 || scene.storm > 0 || scene.snow > 0 || scene.fog > 0.3)
  readonly property bool golden: scene !== null && !gray && scene.sunElev > -5 && scene.sunElev < 7
  readonly property color glassColor: scene === null || gray || scene.sunElev <= -5 ? Qt.rgba(0.03, 0.05, 0.10, 0.60)
    : golden ? Qt.rgba(0.27, 0.12, 0.05, 0.56) : Qt.rgba(0.03, 0.13, 0.31, 0.54 + 0.16 * clouded)
  // More white cloud behind the text needs a darker backing
  readonly property real clouded: scene === null ? 0 : Math.max(0, Math.min(1, (scene.cover - 0.45) / 0.3))
  readonly property real shade: gray ? 0.5 : 0.18 + 0.37 * clouded

  // Always light on dark: the sky brings its own colors, whatever the theme
  component Label: Text {
    textFormat: Text.PlainText
    color: "#ffffff"
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }
  component Glass: Rectangle {
    width: column.width
    radius: Math.min(Style.space(10), root.corner + Style.space(4))
    color: root.glassColor
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.14)
  }

  Rectangle { anchors.fill: parent; radius: root.corner; color: "#22304a"; visible: root.scene === null }
  Sky { anchors.fill: parent; scene: root.scene; running: root.running; corner: root.corner }
  // Keeps the headline readable on bright clouds
  Rectangle {
    anchors.fill: parent
    radius: root.corner
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: Qt.rgba(root.glassColor.r, root.glassColor.g, root.glassColor.b, root.shade) }
      GradientStop { position: 0.75; color: Qt.rgba(root.glassColor.r, root.glassColor.g, root.glassColor.b, 0) }
    }
  }

  Column {
    id: column
    x: root.pad
    y: root.pad
    width: root.width - root.pad * 2
    spacing: Style.space(8)

    Column {
      width: parent.width
      bottomPadding: Style.space(26)

      Label {
        id: placeLabel
        width: Math.min(implicitWidth, parent.width)
        text: (root.placeName || root.strings.t("title")) + "  " + (root.picking ? "\u{F0143}" : "\u{F0140}")
        font.pixelSize: Style.font.subtitle
        font.bold: true
        font.underline: placeArea.containsMouse
        MouseArea {
          id: placeArea
          anchors.fill: parent; anchors.margins: -Style.space(6)
          hoverEnabled: true; cursorShape: Qt.PointingHandCursor
          onClicked: root.picking = !root.picking
        }
      }
      Label {
        visible: root.weather !== null
        text: root.weather ? root.deg(root.weather.temp) : ""
        font.pixelSize: Style.space(72)
        font.weight: Font.Light
      }
      Label {
        width: parent.width
        text: root.demo !== "" ? root.strings.t("demo." + root.demo)
          : root.weather ? root.strings.t("icon." + root.weather.icon)
          : root.failed ? root.strings.t("error") : root.strings.t("loading")
        font.pixelSize: Style.font.subtitle
        wrapMode: Text.WordWrap
      }
      Label {
        visible: root.days.length > 0
        text: root.days.length > 0 ? root.strings.t("range").arg(root.deg(root.days[0].max)).arg(root.deg(root.days[0].min)) : ""
      }
    }

    Glass {
      visible: root.picking
      height: picker.implicitHeight + Style.space(16)
      PlacePicker {
        id: picker
        x: Style.space(8); y: Style.space(8)
        width: parent.width - Style.space(16)
        active: root.picking
        entries: root.entries
        selected: root.selected
        strings: root.strings
        onPicked: function(key) { root.pick(key); root.picking = false }
        onAdded: function(place) { root.add(place); root.picking = false }
        onRemoved: function(key) { root.remove(key) }
        onDismissed: root.picking = false
      }
    }

    Repeater {
      model: root.weather && !root.picking ? root.weather.alerts : []
      Glass {
        id: alertBox
        required property var modelData
        height: alertText.implicitHeight + Style.space(14)
        color: modelData.severity === "extreme" || modelData.severity === "severe" ? Qt.rgba(0.62, 0.08, 0.08, 0.88) : Qt.rgba(0.55, 0.30, 0.02, 0.88)
        Label {
          id: alertText
          anchors.verticalCenter: parent.verticalCenter
          x: Style.space(10)
          width: parent.width - Style.space(20)
          text: "\u{F0026}  " + alertBox.modelData.text
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          font.bold: true
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openUrl(Model.DWD_WARNINGS) }
      }
    }

    Glass {
      visible: root.hours.length > 0 && !root.picking
      height: Style.space(root.hours.some(function(h) { return h.chance !== null && h.chance >= 10 }) ? 98 : 84)
      ListView {
        anchors.fill: parent
        anchors.margins: Style.space(6)
        orientation: ListView.Horizontal
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.hours
        delegate: Column {
          id: hour
          required property var modelData
          required property int index
          width: Style.space(46)
          spacing: Style.space(3)
          Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: hour.index === 0 ? root.strings.t("now") : root.locale.toString(hour.modelData.time, "HH")
            font.pixelSize: Style.font.bodySmall
            font.bold: hour.index === 0
          }
          Label { anchors.horizontalCenter: parent.horizontalCenter; text: Model.icon(hour.modelData.icon); font.pixelSize: Style.space(20) }
          Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.deg(hour.modelData.temp); font.bold: true }
          Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: hour.modelData.chance !== null && hour.modelData.chance >= 10 ? Model.number(hour.modelData.chance, 0) + " %" : " "
            color: "#8fd3ff"
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }

    Glass {
      visible: root.days.length > 0 && !root.picking
      height: week.implicitHeight + Style.space(14)
      Column {
        id: week
        x: Style.space(10)
        y: Style.space(7)
        width: parent.width - Style.space(20)
        Repeater {
          model: root.days
          Row {
            id: day
            required property var modelData
            required property int index
            height: Style.space(25)
            Label {
              width: Style.space(74); anchors.verticalCenter: parent.verticalCenter
              text: day.index === 0 ? root.strings.t("today") : root.locale.toString(day.modelData.date, root.strings.t("dayFormat"))
              font.bold: day.index === 0
            }
            Label { width: Style.space(30); anchors.verticalCenter: parent.verticalCenter; text: Model.icon(day.modelData.icon); font.pixelSize: Style.space(18) }
            Label {
              width: Style.space(66); anchors.verticalCenter: parent.verticalCenter
              text: day.modelData.rain >= 0.1 ? root.value(day.modelData.rain, 1, "mm") : ""
              color: "#8fd3ff"; font.pixelSize: Style.font.bodySmall
            }
            Label { width: Style.space(34); anchors.verticalCenter: parent.verticalCenter; text: root.deg(day.modelData.min); horizontalAlignment: Text.AlignRight; color: "#d5deec" }
            Item {
              id: track
              width: week.width - Style.space(238); height: parent.height
              readonly property real span: Math.max(1, root.weekMax - root.weekMin)
              Rectangle { x: Style.space(8); width: parent.width - Style.space(16); height: Style.space(5); radius: height / 2; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.18) }
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: Style.space(5); radius: height / 2
                x: Style.space(8) + (track.width - Style.space(16)) * (day.modelData.min - root.weekMin) / track.span
                width: Math.max(height, (track.width - Style.space(16)) * (day.modelData.max - day.modelData.min) / track.span)
                gradient: Gradient {
                  orientation: Gradient.Horizontal
                  GradientStop { position: 0; color: root.tempColor(day.modelData.min) }
                  GradientStop { position: 1; color: root.tempColor(day.modelData.max) }
                }
              }
            }
            Label { width: Style.space(34); anchors.verticalCenter: parent.verticalCenter; text: root.deg(day.modelData.max); font.bold: true }
          }
        }
      }
    }

    Glass {
      visible: root.weather !== null && !root.picking
      height: details.implicitHeight + Style.space(16)
      Grid {
        id: details
        x: Style.space(10)
        y: Style.space(8)
        width: parent.width - Style.space(20)
        columns: 3
        rowSpacing: Style.space(8)
        Repeater {
          model: root.weather ? [
            { name: "wind", text: root.value(root.weather.wind, 0, "km/h") + (root.weather.windDir !== null ? " " + root.strings.t("dir." + Model.compass(root.weather.windDir)) : "") },
            { name: "gusts", text: root.value(root.weather.gust, 0, "km/h") },
            { name: "humidity", text: root.value(root.weather.humidity, 0, "%") },
            { name: "pressure", text: root.value(root.weather.pressure, 0, "hPa") },
            { name: "sunrise", text: root.clock(root.sunTimes.rise) },
            { name: "sunset", text: root.clock(root.sunTimes.set) }
          ] : []
          Column {
            id: detail
            required property var modelData
            width: details.width / 3
            Label { width: parent.width; text: root.strings.t(detail.modelData.name); font.pixelSize: Style.font.bodySmall; color: "#c3cee0" }
            Label { width: parent.width; text: detail.modelData.text; font.bold: true }
          }
        }
      }
    }

    // Preview: step through the skies in place of the source line
    Glass {
      visible: root.demo !== "" && !root.picking
      height: Style.space(30)
      component Tap: Label {
        id: tap
        signal tapped()
        height: parent.height
        width: Style.space(44)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: Style.space(18)
        opacity: area.containsMouse ? 1 : 0.8
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tap.tapped() }
      }
      Tap { id: back; anchors.left: parent.left; text: "\u{F0141}"; onTapped: root.stepDemo(-1) }
      Tap { id: next; anchors.left: back.right; text: "\u{F0142}"; onTapped: root.stepDemo(1) }
      Label {
        anchors.left: next.right; anchors.right: quit.left; anchors.verticalCenter: parent.verticalCenter
        text: root.strings.t("preview").arg(Model.DEMOS.indexOf(root.demo) + 1).arg(Model.DEMOS.length)
        horizontalAlignment: Text.AlignHCenter
      }
      Tap { id: quit; anchors.right: parent.right; text: "\u{F0156}"; onTapped: root.endDemo() }
    }

    Glass {
      visible: root.weather !== null && root.demo === "" && !root.picking
      height: Style.space(30)
      border.color: Qt.rgba(1, 1, 1, linkArea.containsMouse ? 0.6 : 0.14)
      MouseArea { id: linkArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openUrl(Model.dwdUrl(root.weather.region)) }
      Label {
        id: link
        anchors { right: parent.right; rightMargin: Style.space(10); verticalCenter: parent.verticalCenter }
        text: root.strings.t("link") + " \u{F03CC}"
        font.bold: true
        font.underline: linkArea.containsMouse
      }
      Label {
        id: source
        anchors { left: parent.left; leftMargin: Style.space(10); right: link.left; rightMargin: Style.space(8); verticalCenter: parent.verticalCenter }
        text: root.weather ? root.strings.t(root.failed ? "sourceOld" : root.weather.forecast ? "sourceForecast" : "source").arg(root.weather.station).arg(root.clock(root.weather.time)) : ""
        font.pixelSize: Style.font.bodySmall
        color: "#dfe6f2"
      }
    }
  }
}
