# Smart Bags

Source for Smart Bags, a Baldur's Gate 3 mod: https://www.nexusmods.com/baldursgate3/mods/26920

Bags that sort themselves. Each bag gets its own rules (potions, scrolls, common gear, swords, whatever you set up), and Sort Inventory puts everything where it belongs. Needs Script Extender, MCM is optional.

`src` is the mod as it goes in the pak. The Lua is under `src/Mods/SmartBags_.../ScriptExtender/Lua`.

`data` has the loca xml and root templates that get converted at build time, plus `quest_notes.py`, which reads the game's quest scripts so bags leave quest items alone. `data/build.sh` converts and packs everything with LSLib's Divine, set `DIVINE` to your Divine.exe. Run it from Git Bash.

MIT licensed, see LICENSE. If you want to use something from here in your own mod, go for it no need to ask.
