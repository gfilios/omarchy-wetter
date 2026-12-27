import QtQuick
import qs.Commons
import Wetter.Native

// The words of one language from a folder of JSON files, English where one is missing
QtObject {
  id: root
  property url directory
  readonly property var english: load("en")
  readonly property var words: load(I18n.language.slice(0, 2))
  function load(name) {
    var text = Native.read(directory.toString().replace(/^file:\/\//, "") + "/" + name + ".json")
    return text === "" ? {} : JSON.parse(text)
  }
  function t(key) { return words[key] || english[key] || key }
}
