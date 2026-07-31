# Plan: Multiplayer Snake – Phase 6 + Latenz-Fixes

## Analyse (erledigt durch Orchestrator)

### Phase 6 laut Roadmap (Härtung & Polish)
1. **180°-Schutz serverseitig** – Orchestrator verwirft Umkehr-Inputs (TODO in `Execute`, Zeile 1420)
2. **Ein Richtungswechsel pro Tick** – Server akzeptiert nur ersten Input pro Spieler pro Tick (Analog zu `next_gameTick`)
3. **Disconnect mitten im Spiel** – Snake stirbt → DIE-Broadcast aus `UnregisterClient`
   - ⚠️ WIDERSPRUCH: Code-Header (v6, Zeile 48) sagt "Snake bleibt stehen, verliert Koerper, Reconnect bei 0"
   - → Rückfrage an User (Stage 1)
4. **Eigene Snake visuell hervorheben** (`MyPlayerIndex` liegt bereit) → Rückfrage: welche Optik
5. ~~Neue Runde / RESET~~ – bereits durch Restart-Vote (v6) gelöst
6. ~~L_length-Labels~~ – bereits implizit über GROW/Renderer gelöst

### Identifizierte Latenz-Ursachen (Hauptverdächtige)
- **L1: Kein TCP_NODELAY** → Nagle-Algorithmus puffert die winzigen MOVE-Pakete bis zu ~200 ms (Windows delayed ACK). DAS erzeugt exakt "Latenz + Ruckler" (Pakete kommen in Schüben). → größter Fix
- **L2: Sleep(10) + GetTickCount64-Granularität ~15,6 ms** → Server-Tick jittert 144–160 ms, Inputs bis ~15 ms verzögert → `timeBeginPeriod(1)` + Sleep(2)
- **L3: Render-Timer 144 ms** → empfangene MOVEs werden bis zu 144 ms nicht angezeigt → MP-Render-Intervall 33 ms (SP bleibt 144)
- **L4: 2 fpSend pro Nachricht** (Länge + Payload) → doppelte Paket-/Syscall-Zahl → ein Puffer, ein Send
- **L5: DIR-Autorepeat-Spam** → Windows sendet ~30 KeyDowns/s; jeder wird broadcastet + geloggt → Redundanz-Filter client- UND serverseitig
- **L6: TMemo-Log unbegrenzt** → wächst pro Input, bremst Hauptthread nach wenigen Minuten → Begrenzung + DIR-Empfangslog raus
- **L7: Broadcast hält FPlayerListLock während fpSend** → Lock-Contention; Socket-Snapshot + separates Net-Send-Lock (fixt auch mögliches Protokoll-Interleaving bei WelcomeMsg vs. Broadcast)

### Nebenbei-Bugs
- B1: Tippfehler `'rigth'` (4×, Zeilen 2139/2166/2194/2222) → 180°-Schutz im Singleplayer wirkungslos
- B2: Input-Queue + Wechsel-Flags müssen bei RESET/Spielstart geleert werden (sonst erster Input der neuen Runde verworfen)

## Stages

### Stage 1 – Klärung (ask_user)
- Disconnect-Verhalten: Roadmap (stirbt) vs. v6-Kommentar (bleibt stehen)?
- Optik der Eigenhebe-Hervorhebung

### Stage 2 – Umsetzung (coder-Subagent, Skill: vibecoding-general-swarm)
- Komplette neue `unit1.pas` auf Basis des Uploads erzeugen
- Output: `/mnt/agents/output/unit1.pas`
- Briefing enthält: alle Touchpoints mit exaktem Alt-/Neu-Code-Muster, Protokoll-Constraints, Free-Pascal/Lazarus-Konventionen

### Stage 3 – Review (reviewer-Subagent)
- Prüfung: Thread-Safety, Protokoll-Konsistenz Server↔Client, Pascal-Syntax, keine Regressionen SP/MP
- Bei FAIL: Fix-Subagent

### Stage 4 – Auslieferung
- `/mnt/agents/output/unit1.pas` + Änderungsübersicht auf Deutsch
