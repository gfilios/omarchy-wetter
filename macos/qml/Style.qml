pragma Singleton
import QtQuick
import Wetter.Native

// Sizes and speeds that Omarchy's theme sets on Linux
QtObject {
  readonly property int cornerRadius: 12
  readonly property QtObject font: QtObject {
    readonly property string family: "JetBrains Mono"
    readonly property int bodySmall: 11
    readonly property int body: 12
    readonly property int subtitle: 13
  }
  function space(v) { return v }
  // 0 when the user has turned on "reduce motion"
  function duration(ms) { return Native.reduceMotion ? 0 : ms }
}
