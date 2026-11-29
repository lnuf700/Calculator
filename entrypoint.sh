#!/bin/bash
set -e

Xvfb :0 -screen 0 1024x768x16 &
sleep 1

fluxbox &
x11vnc -display :0 -nopw -listen localhost -xkb -forever &
websockify --web=/usr/share/novnc/ 8080 localhost:5900 &

exec java Calculator
