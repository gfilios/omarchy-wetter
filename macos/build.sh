#!/bin/bash
# Builds macos/build/Wetter.app. Needs the Command Line Tools and
#   brew install qtbase qtdeclarative cmake
set -e
cd "$(dirname "$0")"
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$(brew --prefix)" >/dev/null
cmake --build build -j "$(sysctl -n hw.ncpu)"
res=build/Wetter.app/Contents/Resources
rm -rf "$res"
mkdir -p "$res/wetter"
cp -R qml fonts "$res/"
# The card is the same as on Omarchy; only what surrounds it is different
cp -R ../{WeatherCard,Sky,RadarMap,PlacePicker}.qml ../Model.js ../i18n ../map ../shaders ../LICENSE "$res/wetter/"
cp Main.qml Shots.qml fetch fetch-radar "$res/wetter/"
codesign --force --sign - build/Wetter.app
echo "macos/build/Wetter.app"
