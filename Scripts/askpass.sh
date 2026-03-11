#!/bin/bash
osascript -e 'display dialog "privacy-toggles install needs admin password:" default answer "" with hidden answer buttons {"OK"} default button "OK"' -e 'text returned of result' 2>/dev/null
