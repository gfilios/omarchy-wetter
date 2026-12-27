pragma Singleton
import QtQuick
import Wetter.Native

QtObject {
  readonly property string language: Native.language
  readonly property string formatLocale: Native.language
  readonly property string decimal: Qt.locale(formatLocale).decimalPoint
}
