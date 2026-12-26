#!/bin/zsh
set -eu
cd "${0:A:h}"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
exec /usr/bin/python3 Tools/install.py
