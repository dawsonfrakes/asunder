# Asunder

A whole game as a gamemode for Graybox: islands in the sky, and ships that are built and flown between them.

1. Get `asunder.zip` from the [latest release](https://github.com/dawsonfrakes/asunder/releases/latest).
2. Open the zip, and drag the folder `asunder` into `%LOCALAPPDATA%\Gbox\gamemodes`, or `~/.local/share/Gbox/gamemodes` on Linux. In the menu, **Start New Game** has a button **Folder** above the gamemodes that opens it.
3. Play it on the map `blank`. It makes its own islands.

Tab is the pack, F6 has the settings, and F7 is for whoever runs the server. Every key can be changed in the menu, under **Options**, Keys, while you play. Only whoever starts the game needs these files. Those who join get everything from there. With git, in `%LOCALAPPDATA%\Gbox`, or in `~/.local/share/Gbox` on Linux:

    git clone https://github.com/dawsonfrakes/asunder gamemodes/asunder

`data/` is made by `.pack/pack_all.jai`, which the engine skips.

License: [MIT](LICENSE), but for the letters in `data/letters.bin`, which are made from Open Sans, under the Apache License 2.0 in `data/font-license.bin`.
