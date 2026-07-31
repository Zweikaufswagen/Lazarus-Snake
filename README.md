# 🐍 Snake Multiplayer

Das klassische Snake – als **Singleplayer** und als **echtes Multiplayer-Spiel** für 2–4 Spieler über TCP. Geschrieben in **Free Pascal / Lazarus**.

> 🎓 **Schulprojekt** – entstanden im **Informatikunterricht der 10. Klasse**.
>
> 📄 **Ein-Datei-Projekt** – das komplette Spiel (UI, Spiellogik, Server, Client und Netzwerkprotokoll) steckt in einer einzigen Quelldatei (`Unit1.pas`, ~3.300 Zeilen).

![Sprache](https://img.shields.io/badge/Free%20Pascal-Lazarus-blue)
![Plattform](https://img.shields.io/badge/Plattform-Windows-lightgrey)
![Projekt](https://img.shields.io/badge/Schulprojekt-Informatik%2010.%20Klasse-green)

## ✨ Features

- 🎮 **Singleplayer** mit lokaler Simulation
- 🌐 **Multiplayer (2–4 Spieler):** ein Spieler hostet, die anderen joinen per IP
- 🖥️ **Server-authoritative Architektur:** Der Server besitzt den einzigen gültigen Spielzustand, alle Clients laufen als exakte Repliken
- 🍎 Fressen & Wachsen auf einem festen 40-px-Raster
- 💀 Kollisionen: Wand, eigener & fremder Körper, Kopf-an-Kopf (beide sterben)
- 🏆 Game Over: grünes Gewinner-Banner, Game-Over-Panel für die Verlierer
- 👀 **Zuschauen** nach dem eigenen Tod oder per **Disconnect** zurück ins Menü
- 🔄 **Restart-Vote:** Erst wenn *alle* Spieler für Neustart gestimmt haben, beginnt eine neue Runde
- 📟 Mitlaufende Log-Konsole für Netzwerk- und Spielereignisse

## 🎹 Steuerung

| Modus | Tasten |
|---|---|
| Multiplayer (eigene Schlange) | `W` `A` `S` `D` |
| Lokal – Spieler 1 / 2 / 3+ | `WASD` / Pfeiltasten / Numpad |

## 🚀 Build & Start

1. [Lazarus IDE](https://www.lazarus-ide.org/) installieren
2. Projekt öffnen & kompilieren (FPC)
3. **Hosten:** Multiplayer → Host → Spielerzahl wählen
4. **Joinen:** Multiplayer → Join → IP des Hosts + Port `5050` eingeben

## 🧱 Technik

- **Netzwerk:** rohe TCP-Sockets, eigenes Protokoll mit längenpräfixierten Nachrichten (`START`, `DIR`, `MOVE`, `GROW`, `DIE`, `GAMEOVER`, `VOTES`, `RESET`, …)
- **Threading:** Accept-Thread, Orchestrator-Thread (Game-Tick à 144 ms) und je ein Thread pro Client
- **Cleverer Trick:** Körpersegmente werden nie übers Netz geschickt – Server und Clients ziehen den Schwanz **deterministisch identisch** nach, Repliken bleiben bitgenau synchron

## 📸 Screenshots

*(folgen)*
