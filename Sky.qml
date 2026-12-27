import QtQuick
import qs.Commons

// The live sky. Draws only while `running`; stands still when the user has
// turned animations off.
Item {
  id: root
  property var scene: null
  property bool running: false
  property real corner: 0
  property real time: 40
  property real flash: 0
  property real boltSeed: 1
  readonly property bool thunder: animated && scene !== null && scene.thunder
  readonly property bool animated: running && Style.duration(100) > 0

  Timer {
    interval: 33
    repeat: true
    running: root.animated
    onTriggered: root.time = (root.time + 0.033) % 3600
  }

  // Lightning: two quick flickers, then a pause of a few seconds
  onThunderChanged: { if (thunder) { storm.interval = 700; storm.restart() } else { storm.stop(); bolt.stop(); flash = 0 } }
  Timer {
    id: storm
    onTriggered: {
      root.boltSeed = 1 + Math.floor(Math.random() * 500)
      bolt.restart()
      interval = 2500 + Math.random() * 3500
      restart()
    }
  }
  SequentialAnimation {
    id: bolt
    NumberAnimation { target: root; property: "flash"; to: 1; duration: 50 }
    NumberAnimation { target: root; property: "flash"; to: 0.25; duration: 80 }
    NumberAnimation { target: root; property: "flash"; to: 1; duration: 40 }
    NumberAnimation { target: root; property: "flash"; to: 0; duration: 750; easing.type: Easing.OutQuad }
  }

  ShaderEffect {
    id: sky
    width: root.width
    height: root.height
    visible: root.scene !== null
    readonly property real time: root.time
    readonly property real aspect: root.width / Math.max(1, root.height)
    readonly property real sunElev: root.scene ? root.scene.sunElev : 0
    readonly property real cover: root.scene ? root.scene.cover : 0
    readonly property real storm: root.scene ? root.scene.storm : 0
    readonly property real wind: root.scene ? root.scene.wind : 0
    readonly property real flash: root.flash
    readonly property real boltSeed: root.boltSeed
    readonly property real moonLit: root.scene ? root.scene.moonLit : 0
    readonly property point sunPos: root.scene ? Qt.point(root.scene.sunX, root.scene.sunY) : Qt.point(0.8, 0.2)
    fragmentShader: Qt.resolvedUrl("shaders/sky.frag.qsb")
  }

  ShaderEffectSource {
    id: skyTexture
    sourceItem: sky
    hideSource: true
    live: true
    smooth: true
    visible: false
    // Clouds are soft: one pixel per point is plenty and costs a quarter
    textureSize: Qt.size(Math.max(1, Math.round(root.width)), Math.max(1, Math.round(root.height)))
  }

  ShaderEffect {
    anchors.fill: parent
    visible: root.scene !== null
    readonly property var source: skyTexture
    readonly property real time: root.time
    readonly property real rain: root.scene ? root.scene.rain : 0
    readonly property real snow: root.scene ? root.scene.snow : 0
    readonly property real fog: root.scene ? root.scene.fog : 0
    readonly property real wind: root.scene ? root.scene.wind : 0
    readonly property real glow: root.scene ? root.scene.glow : 0
    readonly property real corner: root.corner
    readonly property point res: Qt.point(root.width, root.height)
    fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
  }
}
