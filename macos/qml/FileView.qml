import QtQuick
import Wetter.Native

QtObject {
  property string path
  property bool blockLoading: true
  function text() { return path === "" ? "" : Native.read(path) }
}
