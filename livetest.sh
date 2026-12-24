#!/bin/bash
# End-to-end check of the built app (needs the terminal to have Accessibility).
# Ignores real keys and touches while it runs (about 5 s).
cd "$(dirname "$0")" && exec build/Edgewise.app/Contents/MacOS/Edgewise --livetest
