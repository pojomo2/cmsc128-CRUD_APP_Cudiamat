#!/bin/bash
set -e

mkdir -p /data/.config

Xvfb :99 -screen 0 1280x800x24 &
sleep 1

fluxbox &
sleep 1

x11vnc -display :99 -forever -shared -nopw \
    -listen localhost -xkb -rfbport 5900 &
sleep 1

dotnet /app/TodoApp.dll &
sleep 2


exec websockify --web /usr/share/novnc 6080 localhost:5900