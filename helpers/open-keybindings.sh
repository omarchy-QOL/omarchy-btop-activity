#!/bin/bash

set -euo pipefail

# Omarchy's launcher opens the user's own editor and takes only a file.
exec omarchy-launch-editor "${1:-$HOME/.config/hypr/bindings.lua}"
