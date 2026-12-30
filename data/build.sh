#!/bin/sh
# Turns the loca xml and the root templates lsx into game formats inside src, then packs it.
# Run from Git Bash: sh build.sh
set -e
here="$(cd "$(dirname "$0")" && pwd -P)"
src="$here/../src"
mod="SmartBags_69442789-81b7-4f9b-a185-b1f05f97312c"
# a global nothing sets is nil in game and fails quietly, catch it here
python -I "$here/../../tools/lua-globals.py" "$src/Mods/$mod/ScriptExtender/Lua"
divine="${DIVINE:-/c/Users/rboon/Tools/Divine/Divine.exe}"
w() { cygpath -w "$1"; }

# what the quest scripts of the game and installed mods look at, for "needed for a quest"
goals="$(sh "$here/../../tools/pull_goals.sh")" &&
    python -I "$here/quest_notes.py" "$(w "$goals")" "$(w "$src")" ||
    echo "quest item list refresh failed, using the old one"

mkdir -p "$src/Localization/English" "$src/Public/$mod/RootTemplates"
"$divine" -g bg3 -a convert-loca -s "$(w "$here/SmartBags.xml")" -d "$(w "$src/Localization/English/SmartBags.loca")"
# other languages, same handles: loca/<Language>.xml
for f in "$here"/loca/*.xml; do
    [ -f "$f" ] || continue
    lang="$(basename "$f" .xml)"
    mkdir -p "$src/Localization/$lang"
    "$divine" -g bg3 -a convert-loca -s "$(w "$f")" -d "$(w "$src/Localization/$lang/SmartBags.loca")"
done
# Latin American Spanish is a language of its own in the game
mkdir -p "$src/Localization/LatinSpanish"
cp "$src/Localization/Spanish/SmartBags.loca" "$src/Localization/LatinSpanish/"
"$divine" -g bg3 -a convert-resource -s "$(w "$here/_merged.lsx")" -d "$(w "$src/Public/$mod/RootTemplates/_merged.lsf")"
"$divine" -g bg3 -a create-package -c lz4 -s "$(w "$src")" -d "$(w "$here/../../ready/SmartBags.pak")"
