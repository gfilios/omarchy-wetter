import QtQuick
import "Model.js" as Model

// Steps through the card and saves a picture of each state
QtObject {
  id: root
  property var app: null
  property string folder: ""
  property int at: -1
  property bool failed: false
  readonly property var steps: [["card", function() {}]]
    .concat(Model.DEMOS.map(function(d) { return [d, function() { root.app.demo = d }] }))
    .concat([
      ["alert", function() { root.app.demo = ""; var a = root.app.weather.alerts; if (a.length) root.app.view.openAlert = Model.alertKey(a[0]) }],
      ["places", function() { root.app.view.picking = true }],
      ["radar", function() { root.app.view.picking = false; root.app.view.mapping = true }],
      ["radar-near", function() { root.app.view.map.touched = true; root.app.view.map.playing = false; root.app.view.map.goHome() }]
    ])
  property Timer timer: Timer {
    interval: 900; running: root.app !== null; repeat: true
    onTriggered: {
      if (!root.app.weather) return
      if (root.at < 0) root.app.popupOpen = true
      else {
        var name = root.steps[root.at][0]
        root.app.contentItem.grabToImage(function(r) { if (!r.saveToFile(root.folder + "/" + name + ".png")) root.failed = true })
      }
      root.at++
      advance.start()
    }
  }
  property Timer advance: Timer {
    id: advance
    interval: 150
    onTriggered: {
      if (root.at >= root.steps.length) { Qt.exit(root.failed ? 1 : 0); return }
      root.steps[root.at][1]()
      root.timer.interval = root.steps[root.at][0] === "radar" ? 7000 : 900
      root.timer.restart()
    }
  }
}
