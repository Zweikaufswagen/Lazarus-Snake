unit Unit1;

{$mode objfpc}{$H+}

{============================================================================}
{  v6 - TOD & GAME OVER + RESTART-VOTE (Roadmap Phase 0+1+2+3+4+5)             }
{                                                                              }
{  SERVER-AUTHORITATIVE:                                                       }
{    - TGameState ist der einzige gueltige Spielzustand                        }
{    - Host: Orchestrator schreibt ihn direkt (Original)                       }
{    - Clients: Broadcasts schreiben ihn (Replik), via GameStateLock           }
{    - MP-Render liest NUR noch den State (keine lokale Simulation)            }
{                                                                              }
{  PROTOKOLL v3 (Laenge als SizeInt + Payload):                                }
{    Server -> Client:  IDX:<index>:<mode>    (Startnummer + PlayerMode)       }
{                       COUNT:<x>:<y>         (Lobby-Stand)                    }
{                       START:<mode>          (Lobby voll -> Spielstart)       }
{                       DIR:<index>:<dir>     (validierter Input-Broadcast)    }
{                       APPLE:<x>:<y>         (Apfel-Position, serverseitig)   }
{                       MOVE:<idx>:<x>:<y>    (Kopf-Position pro Tick)         }
{                       GROW:<idx>            (Laenge +1, beim Fressen)        }
{                       DIE:<idx>             (Snake gestorben)         [aktiv]}
{                       GAMEOVER:<winnerIdx>  (Runde vorbei, -1=alle) [aktiv]  }
{                       VOTES:<v>:<n>         (Restart-Votes v von n) [aktiv]  }
{                       RESET                 (neue Runde)            [aktiv]  }
{    Client -> Server:  DIR:<dir>             (eigener Input)                  }
{                       RESTART               (eigene Restart-Stimme)          }
{                       !DISCONNECT                                            }
{                                                                              }
{  TICK: GAME_TICK_MS = 144 (= T_gameLoop.Interval). GameTick() im             }
{        Orchestrator: Bewegung -> Fressen -> Kollision (Phase 5).             }
{                                                                              }
{  ENTSCHEIDUNGEN (User):                                                      }
{    - Tickrate 144 ms                                                         }
{    - Kollision (v6): Wand (gleiche Grenzen wie der lokale Check), eigener +  }
{      fremder Koerper (tote Snakes werden uebersprungen), Kopf-an-Kopf ->     }
{      BEIDE sterben. Checks NACH allen Bewegungen (Bitmaske), dann DIE.       }
{    - Game Over: <=1 Snake lebt -> GAMEOVER. Gewinner = letzte lebende Snake, }
{      -1 wenn alle im selben Tick gestorben sind.                             }
{    - Death-UI (v6, User-Vorgabe): Tote sehen sofort P_gameover +             }
{      Zuschauen- + Disconnect-Button + Neustart-Button + Vote-Label.          }
{      Der Gewinner sieht ein Winner-Banner ueber die volle Breite (gruener    }
{      Hintergrund, schwarzer Name mittig) + Neustart-Button. (v6.1)           }
{    - Restart-Vote (v6, User-Vorgabe): Neustart erst wenn ALLE verbundenen    }
{      Spieler gevotet haben (Host eingeschlossen, Gewinner ueber seinen       }
{      Button). Disconnect senkt die noetige Stimmenzahl. Server zaehlt,       }
{      broadcastet VOTES:<v>:<n> und startet bei v=n per RESET neu.            }
{    - Disconnect: Snake BLEIBT STEHEN (User-Vorgabe v7, s. v7-Block unten)    }
{    - Neue Controls (Winner-Label, Zuschauen/Disconnect/Neustart-Buttons,     }
{      Vote-Label) werden zur LAUFZEIT in FormCreate erzeugt -> keine          }
{      .lfm-Aenderung noetig.                                                  }
{                                                                              }
{  v4 (Phase 3): GameTick bewegt die Snakes serverseitig + MOVE-Broadcast an  }
{  alle Remote-Clients. T_gameLoopTimer ist im MP ein reiner Renderer (liest  }
{  nur noch GameState; Host = Original, Client = Replik).                     }
{  PHASE-2-FIX: Apfel wird serverseitig gewuerfelt (SpawnApple + APPLE-       }
{  Broadcast), generate_apple laeuft nur noch im Singleplayer.                }
{                                                                              }
{  v5 (Phase 4): Server erkennt Fressen im Tick (Kopf == Apfel): GROW wird    }
{  VOR MOVE angewendet/gesendet (Schwanz bleibt im Fress-Tick stehen,         }
{  klassisches Snake), danach sofort SpawnApple. Renderer aktualisiert die    }
{  Laengen-Labels aus dem State.                                              }
{                                                                              }
{  v5.1 (Bugfix): Aepfel liessen sich nicht sammeln - generate_apple und      }
{  SpawnApple nutzten P_stats.Height als Y-Offset (Raster-Bruch, sobald die   }
{  Panel-Hoehe nicht exakt auf dem 40px-Raster lag) und der SP-Eat-Check      }
{  pruefte die ALTE Kopfposition. Jetzt: einheitliches Raster (GRID_*) fuer   }
{  SP + MP und Eat-Check gegen die Zielzelle (SP = MP-Semantik).              }
{                                                                              }
{  v5.2 (Bugfix): Aepfel erscheinen nur noch auf Zellen, die voll sichtbar    }
{  UND ohne Wand-Tod erreichbar sind: GridAppleCols/Rows werden in FormCreate }
{  aus ClientWidth/ClientHeight + Wand-Check-Grenzen berechnet (statt fix     }
{  19x19) - SP (generate_apple) und MP (SpawnApple) nutzen beide dieselben.   }
{                                                                              }
{  v6 (Phase 5): Server prueft nach den Bewegungen Wand-/Koerper-/Kopf-       }
{  Kollisionen (GS_CheckDeaths -> Bitmaske), sendet DIE pro toter Snake und   }
{  GAMEOVER bei <=1 lebender Snake. Der Renderer zeichnet den Tod aus dem     }
{  State (Panels weg, Label rot) und zeigt lokal die Death-UI. Restart-       }
{  Vote: RESTART (C->S) -> VOTES (S->alle) -> RESET bei Vollzahl; alle        }
{  Instanzen bauen danach dieselbe neue Runde auf (GameStateInit +            }
{  SpawnApple + StartGame).                                                   }
{                                                                              }
{  v6.1 (Layout, User): Buttons unter dem Panel in der Mitte der X-Achse       }
{  zentriert; Winner-Label ist jetzt ein Banner ueber die gesamte Breite:      }
{  gruener Hintergrund, schwarzer Name horizontal + vertikal mittig.           }
{                                                                              }
{  v6.2 (Bugfix): L_winner bekam seine Breite verworfen (AutoSize wurde erst   }
{  NACH Width/Height auf False gesetzt -> Mini-Box links); L_votes schnitt     }
{  Text ab (festes Width 120). Zusaetzlich werden die Button-Zeilen beim       }
{  Anzeigen per CenterVisibleRow aus den SICHTBAREN Controls zentriert         }
{  (beim Gewinner steht Disconnect allein in Zeile 1 -> jetzt mittig).         }
{                                                                              }
{  v7 (Phase 6 + Latenz):                                                      }
{    PHASE 6 (Roadmap, User-Entscheidungen):                                   }
{    - 180°-Schutz serverseitig: Orchestrator verwirft Umkehr-Inputs gegen     }
{      die State-Richtung (IsOppositeDir)                                      }
{    - Ein Richtungswechsel pro Tick je Spieler (FInputAccepted, Reset nach    }
{      jedem GameTick) - Analog zu next_gameTick im lokalen Spiel              }
{    - Disconnect mitten im Spiel: Snake BLEIBT STEHEN (User-Vorgabe, kein     }
{      DIE-Broadcast): UnregisterClient setzt die State-Richtung auf ' ' ->    }
{      GameTick laesst sie stehen; Vote-Zahl passt sich an (v6)               }
{    - Eigene Snake hervorgehoben: Rahmen ums Kopf-Panel (bsSingle) + eigenes  }
{      Laengen-Label fett                                                      }
{    - Redundanz-Filter: DIR == State-Richtung wird serverseitig verworfen     }
{      (kein Broadcast-Spam mehr bei Tasten-Autorepeat)                        }
{    LATENZ-FIXES:                                                             }
{    - TCP_NODELAY auf Client- UND Server-Client-Sockets (Nagle aus: bis zu    }
{      ~200 ms Pufferung pro Paket entfaellt -> Hauptursache Ruckler)          }
{    - timeBeginPeriod(1) in FormCreate + Orchestrator-Sleep 10 -> 2 ms        }
{      (Sleep/GetTickCount64 erst damit ms-genau, sonst ~15,6 ms Raster)       }
{    - MP-Render-Timer 144 -> 33 ms (empfangene MOVEs sofort sichtbar)         }
{    - Laenge+Payload in EINEM Puffer/Send statt 2 fpSend pro Nachricht        }
{    - Broadcast: Socket-Snapshot, Senden ausserhalb FPlayerListLock;          }
{      FNetSendLock serialisiert alle Sends (kein Protokoll-Interleaving)      }
{    - Log-Bremse: kein Empfangs-Log pro DIR mehr; Console-Memo auf 500        }
{      Zeilen begrenzt (BeginUpdate) - bremste den Hauptthread                 }
{    BUGFIX: 'rigth' -> 'right' (SP-180°-Schutz war wirkungslos, 4 Stellen)    }
{    Protokoll: unveraendert v3-kompatibel (keine neuen Messages).             }
{                                                                              }
{  v8 (Wartebildschirm + Weiterspielen, User):                                 }
{    - L_waiting (zur Laufzeit erzeugt, zentriert, fett): zeigt in der Lobby   }
{      'Warte auf Spieler: x/y verbunden' - Host ueber PendingCount (kein      }
{      Socket!), Clients ueber den COUNT-Broadcast (SyncHandleCount)           }
{    - Weiterspielen: Bei eindeutigem Gewinner (GAMEOVER:<idx>) darf dieser    }
{      per Btn_continue weiterspielen (Bonus-Runde): CONTINUE (C->S) ->        }
{      RequestContinue (nur der Gewinner, nur 1x) -> RESUME (S->alle) ->       }
{      End-UI wird ueberall ausgeblendet, Zuschauer behalten Disconnect.       }
{      Stirbt der Gewinner, endet die Runde mit GAMEOVER:<-1>; alle Toten      }
{      bekommen die Death-UI (idempotent) zurueck -> normaler Neustart-Vote.   }
{    - Robustheit: Fehlschlagender Connect loest jetzt PendingConnLost aus     }
{      (Wartebildschirm 'Verbinde...' haengt nicht mehr ewig).                 }
{    Protokoll v3.1: + RESUME (S->C), + CONTINUE (C->S).                       }
{                                                                              }
{  v8.1 (Review-Fixes):                                                        }
{    - PendingCount wird IMMER konsumiert (Guard verhinderte das Loeschen ->   }
{      Stale-Stand zeigte das Warte-Label nach Menue-Rueckkehr faelschlich)    }
{    - Neustart-Vote waehrend der Fortsetzung gesperrt (FResumeActive): ein    }
{      Disconnect konnte sonst per DoReset die laufende Bonus-Runde abbrechen. }
{      Stimmen bleiben stehen und zaehlen nach dem finalen GAMEOVER weiter.    }
{    - Replik setzt Active bei RESUME ebenfalls zurueck (GS_ResumeGame).       }
{                                                                              }
{  v8.2 (Bugfixes, User-Report):                                               }
{    - Weiterspielen blockiert: Der Game-Over-Check (AliveCount <= 1) feuerte  }
{      nach RESUME sofort wieder (Gewinner = einzige lebende Snake) -> jetzt   }
{      endet die Fortsetzung erst bei AliveCount = 0 (Gewinner stirbt).        }
{    - Disconnect des Gewinners waehrend der Fortsetzung: FResumeActive wird   }
{      sofort geloest -> der Tick beendet die Runde (kein ewiges Zuschauen).   }
{    - Wartebildschirm nicht sichtbar: L_waiting bekommt eigenen weissen       }
{      Hintergrund (Transparent := false) + BringToFront bei jeder Anzeige.    }
{============================================================================}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls, LCLType, LCLIntf, Sockets, winsock, SyncObjs, MMSystem, Unit3;

type

  { TF_Window }

  TF_Window = class(TForm)
    Btn_close: TButton;
    Btn_host: TButton;
    Btn_singleplayer: TButton;
    Btn_multiplayer: TButton;
    Btn_restart: TButton;
    Btn_2player: TButton;
    Btn_3player: TButton;
    Btn_4player: TButton;
    Btn_join: TButton;
    Edt_portinput: TEdit;
    Edt_ipinput: TEdit;
    I_apple: TImage;
    L_portinput: TLabel;
    L_ipadresse: TLabel;
    L_length1: TLabel;
    L_length2: TLabel;
    L_length3: TLabel;
    L_length4: TLabel;
    P_stats: TPanel;
    P_gameover: TPanel;
    T_gameLoop: TTimer;
    procedure Btn_2playerClick(Sender: TObject);
    procedure Btn_3playerClick(Sender: TObject);
    procedure Btn_4playerClick(Sender: TObject);
    procedure Btn_closeClick(Sender: TObject);
    procedure Btn_hostClick(Sender: TObject);
    procedure Btn_joinClick(Sender: TObject);
    procedure Btn_multiplayerClick(Sender: TObject);
    procedure Btn_restartClick(Sender: TObject);
    procedure Btn_singleplayerClick(Sender: TObject);
    procedure Edt_ipinputKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure T_gameLoopTimer(Sender: TObject);
    procedure Pclose;
  private
    FClosing: Boolean;              // Schutz gegen Doppel-Aufruf/Rekursion
    FLogFlushTimer: TTimer;         // leert die Thread-Log-Queue im Hauptthread
    { === v6 (Phase 5): Laufzeit-Controls (kein .lfm-Eintrag noetig!) ======== }
    Btn_spectate: TButton;          // Zuschauen: Death-Panel ausblenden
    Btn_disconnect: TButton;        // Disconnect: zurueck in die Startauswahl
    Btn_revote: TButton;            // Neustart: Restart-Vote abgeben
    L_votes: TLabel;                // 'Neustart: x/y'
    L_winner: TLabel;               // Winner-Banner: volle Breite, gruen, schwarz
    Btn_continue: TButton;          // v8: Weiterspielen (nur der Gewinner)
    L_waiting: TLabel;              // v8: Wartebildschirm 'x/y verbunden'
    procedure LogFlushTimerTick(Sender: TObject);
    procedure Btn_spectateClick(Sender: TObject);
    procedure Btn_disconnectClick(Sender: TObject);
    procedure Btn_revoteClick(Sender: TObject);
    procedure Btn_continueClick(Sender: TObject);   // v8: Weiterspielen
    procedure ResetToMenuUI;        // Panels aufraeumen + Startauswahl zeigen
  public

  end;

  { Vorwärtsdeklaration, damit der Orchestrator den Server kennt }
    TServerThread = class;

    { === Spieler-Metadaten === }
    PPlayerInfo = ^TPlayerInfo;
    TPlayerInfo = record
      Socket: LongInt;
      PlayerIndex: Integer;
      IP: string;
      Active: Boolean;
    end;

    { === Input-Nachricht aus dem Netzwerk === }
    TInputMessage = record
      PlayerIndex: Integer;
      Direction: string;   // 'up', 'down', 'left', 'right'
    end;

    { === Server-authoritative Spielzustand (Roadmap Abschnitt 1) ========== }
    { EIN Typ fuer beide Seiten:                                             }
    {  - Host:   Orchestrator schreibt (Original)                            }
    {  - Client: Broadcast-Handler schreiben (Replik)                        }
    { Alle Zugriffe NUR ueber die GS_*-Helfer (GameStateLock)!               }
    TSnakeState = record
      Alive: Boolean;
      Direction: string;         // 'up'/'down'/'left'/'right'/' '
      Length: Integer;
      HeadX, HeadY: Integer;     // Pixel (wie Panel.Top/Left)
      Body: array of TPoint;     // Koerpersegmente in Pixel (Phase 3 aktiv)
    end;

    TGameState = record
      Mode: Integer;                       // PlayerMode (2..4)
      Snakes: array[0..3] of TSnakeState;
      AppleX, AppleY: Integer;             // -1 = noch nicht gesetzt (SpawnApple)
      Active: Boolean;                     // true zwischen START und GAMEOVER
    end;

    { === Thread-sichere FIFO-Queue für Inputs === }
    TInputQueue = class
    private
      FLock: TCriticalSection;
      FMessages: array of TInputMessage;
      FCount: Integer;
      FHead: Integer;
      FTail: Integer;
      procedure Grow;
    public
      constructor Create;
      destructor Destroy; override;
      procedure Enqueue(const Msg: TInputMessage);
      function  Dequeue(out Msg: TInputMessage): Boolean;
      function  Count: Integer;
      procedure Clear;
    end;

    {======================================================================}
    {  ORCHESTRATOR-THREAD                                                 }
    {  - Verwaltet die Spieler-Liste (Socket ↔ Startnummer)                }
    {  - Host = Index 0 lokal, Remote-Clients ab Index 1                   }
    {  - Besitzt den server-authoritative GameState (einzige Wahrheit)     }
    {  - Validiert Inputs, broadcastet, schreibt State, tickt (144 ms)     }
    {======================================================================}
    TOrchestratorThread = class(TThread)
    private
      FServer: TServerThread;            // Referenz auf den Server
      FInputQueue: TInputQueue;          // Thread-sichere Input-Schlange
      FPlayerList: TList;                // Liste von PPlayerInfo (NUR Remote-Clients!)
      FPlayerListLock: TCriticalSection;
      FMaxPlayers: Integer;
      FNextPlayerIndex: Integer;         // startet bei 1 (Host = 0)
      FStartedSent: Boolean;             // START nur einmal senden
      FLastTick: QWord;                  // Zeitpunkt des letzten Game-Ticks
      FRestartVotes: array[0..3] of Boolean;  // Restart-Votes je Index (v6)
      FVoteDirty: Boolean;               // Execute: neu zaehlen + VOTES senden
      FVoteLock: TCriticalSection;       // AddVote laeuft aus fremden Threads
      { v7 (Phase 6): ein Richtungswechsel pro Tick je Spieler (Reset im Tick) }
      FInputAccepted: array[0..3] of Boolean;
      { v7: serialisiert ALLE Socket-Sends (Broadcast sendet jetzt ausserhalb  }
      { FPlayerListLock -> ohne diesen Lock koennten sich Sends vermischen)    }
      FNetSendLock: TCriticalSection;
      { v8: Fortsetzung nach GAMEOVER (Weiterspielen des Gewinners) }
      FResumePossible: LongInt;          // 1 = darf fortsetzen (InterLocked)
      FResumeActive: LongInt;            // v8.1: 1 = Fortsetzung laeuft (Vote gesperrt)
      FWinnerIdx: Integer;               // letzter eindeutiger Gewinner (-1=keiner)

      { Protokoll-Helfer: sendet Länge (SizeInt) + Payload }
      procedure SendMessageToSocket(Socket: LongInt; const Msg: string);
      { Sendet an alle aktiven Spieler }
      procedure Broadcast(const Msg: string);

      { === Protokoll v3: Broadcast-Helfer (Phase 3/4/5 rufen diese auf) === }
      procedure BroadcastApple(X, Y: Integer);
      procedure BroadcastMove(idx, X, Y: Integer);
      procedure BroadcastGrow(idx: Integer);
      procedure BroadcastDie(idx: Integer);
      procedure BroadcastGameOver(WinnerIdx: Integer);
      procedure BroadcastVotes(Voted, Needed: Integer);

      { === Apfel serverseitig wuerfeln (Phase-2-Fix): State + Broadcast ====== }
      procedure SpawnApple;
      { === Game-Tick: Phase 3+4+5 = bewegen + fressen + kollidieren (aktiv) = }
      procedure GameTick;
      { === Phase 5: Restart-Vote (User-Vorgabe) ============================= }
      procedure VoteStatus(out Voted, Needed: Integer);
      procedure DoReset;                 // alle haben gevotet -> neue Runde
    protected
      procedure Execute; override;
    public
      constructor Create(CreateSuspended: Boolean; Server: TServerThread; MaxPlayers: Integer);
      destructor Destroy; override;

      { Wird von TServerThread.Execute aufgerufen (nach fpAccept) }
      procedure RegisterClient(Socket: LongInt; const ClientIP: string; out PlayerIndex: Integer);
      { Wird von THandleClientThread aufgerufen (beim Disconnect) }
      procedure UnregisterClient(Socket: LongInt);
      { Wird von THandleClientThread UND vom Host (FormKeyDown) aufgerufen }
      procedure AddInput(PlayerIndex: Integer; const Direction: string);
      { Wird von THandleClientThread (RESTART) UND vom Host (Btn_revote) aufgerufen }
      procedure AddVote(PlayerIndex: Integer);
      { v8: Weiterspielen-Request (Btn_continue / CONTINUE) - nur der Gewinner }
      procedure RequestContinue(PlayerIndex: Integer);

      function GetPlayerCount: Integer;       // nur Remote-Clients
      function GetTotalPlayerCount: Integer;  // Remote + 1 (Host)
      function GetPlayerIndexBySocket(Socket: LongInt): Integer;
    end;

  TServerThread = class(TThread)
    private
      const
           PORT = 5050;
           BUFFER_SIZE = 1023;
      var
         FServerIp: string;
         FServerSocket: LongInt;
         FServerAddress: TInetSockAddr;
         FBuffer: TBytes;
         FReceivedMessage: string;

    protected
             procedure Execute; override;
    public
             var
                FClientListLock: TCriticalSection;
                FClientList: TList;

                FOrchestrator: TOrchestratorThread;

             constructor Create(CreateSuspended : boolean; playerMode:integer);
             destructor Destroy; override;

             function GetClientCount: Integer;

             procedure AddClient(Sock: LongInt);
             procedure RemoveClient(Sock: LongInt);
             procedure Shutdown;
  end;

  THandleClientThread = class(TThread)
  private
    FclSock: LongInt;
    FclAddr: TInetSockAddr;
    FBuffer: TBytes;              // <-- Jeder Client braucht seinen eigenen Buffer
    FReceivedMessage: string;
    FPlayerIndex: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(CreateSuspended: boolean; cclSock: LongInt; cclAddr: TInetSockAddr; PlayerIndex: Integer);
  end;

  TClientThread = class(TThread)
    private
      var
           FClientSocket: LongInt;
           FConnectAddr: TInetSockAddr;
           Fmsg: string;
           FSendLock: TCriticalSection;  // Senden ist von Empfangsthread + Hauptthread moeglich
           FConnected: Boolean;
           FPendingMsg: string;          // Uebergabe an die Synchronize-Handler

      procedure sendMsg;                  // alt/unbenutzt
      procedure HandleMessage(const Msg: string);
      procedure SyncHandleIdx;            // laeuft via Synchronize im Hauptthread
      procedure SyncHandleStart;          // laeuft via Synchronize im Hauptthread
      procedure SyncHandleGameOver;       // v6: Gewinner-UI im Hauptthread
      procedure SyncHandleVotes;          // v6: Vote-Label im Hauptthread
      procedure SyncHandleReset;          // v6: neue Runde im Hauptthread
      procedure SyncHandleCount;          // v8: Wartebildschirm (Lobby-Stand)
      procedure SyncHandleResume;         // v8: Gewinner spielt weiter

    protected
      procedure Execute; override;

    public
      constructor Create(CreateSuspended : boolean; ip: string; port: integer);
      destructor Destroy; override;

      { Thread-sicheres Senden (Laenge + Payload, wie Server es erwartet) }
      procedure SendMessage(const Msg: string);
      procedure SendDirection(const Dir: string);
      { Beendet die Empfangsschleife (Terminate + Socket schliessen) }
      procedure Disconnect;
  end;

var
   //Game Vars
  F_Window: TF_Window;
  cell_size: integer = 40;
  last_len_label: array[0..3] of Integer = (-1, -1, -1, -1);   // MP-Renderer: Label-Cache (Phase 4)
  GridAppleCols: Integer = 19;   // Fallback (= GRID_COLS); Ist-Wert berechnet FormCreate
  GridAppleRows: Integer = 19;   // Fallback (= GRID_ROWS); Ist-Wert berechnet FormCreate
  direction: array[0..3] of string;
  dic:string;
  game_speed: integer;
  snakesY, snakesX, lngth: array[0..3] of integer;
  snakes: array of TPanel;
  snake: TPanel;
  bodys: array[0..3] of array of TPanel;
  body: TPanel;
  next_gameTick, total_game_over: boolean;
  colors: array[0..3] of TColor = (clLime,clFuchsia,clRed, clYellow) ;
  isDead: array[0..3] of boolean;
  deletet_snakes : integer;

  //Server/online Vars
  Server: TServerThread;
  server_on: boolean;
  Client: TClientThread;
  ThreadCount: Integer;
  ThreadCountLock: TCriticalSection;

  //Multiplayer-Status
  multiplayer_active: Boolean;   // true = gehostet oder gejoint
  is_host: Boolean;              // true = diese Instanz ist der Host (Index 0)
  game_started: Boolean;         // true = StartGame wurde ausgefuehrt
  MyPlayerIndex: Integer;        // eigener Index (Host = 0, Clients per IDX)

  // v6 (Phase 5): eigener Vote + aktueller MP-Modus + Renderer-Tod-Tracking
  my_voted: Boolean;                       // true = eigener Restart-Vote abgegeben
  mp_mode: Integer;                        // aktueller PlayerMode (fuer RESET)
  render_alive: array[0..3] of Boolean;    // Renderer: alive->dead Transition
  last_winner: Integer;                // v8: letzter GAMEOVER-Gewinner (-1 = keiner)

  // v6 (Phase 5): Wand-Grenzen fuer den serverseitigen Check = exakt die
  // Werte des lokalen Wand-Checks; einmalig in FormCreate berechnet, damit
  // der Server-Thread keine GUI-Werte lesen muss.
  FieldWallL: Integer;
  FieldWallT: Integer;
  FieldWallR: Integer;
  FieldWallB: Integer;

  //Server-authoritative Spielzustand (Host = Original, Client = Replik)
  GameState: TGameState;

  procedure IncThreadCount;
  procedure DecThreadCount;
  procedure StartGame;
  procedure ShowDeathUI;                         // v6: eigene Snake gestorben
  procedure ShowGameOverUI(WinnerIdx: Integer);  // v6: Gewinner-Anzeige
  procedure ResetMPGameUI(Mode: Integer);        // v6: MP-Runde neu aufbauen
  procedure ShowWaiting(const Txt: string);        // v8: Wartebildschirm (Lobby)
  procedure HideEndgameUI(Spectator: Boolean);     // v8: End-UI aus (RESUME)

const
     HEADER = 64; //<------- Anzahl der Bytes von der ersten nachricht die der Server von einem Client empfängt
     DISCONNECT_MESSAGE = '!DISCONNECT';
     UNINITIALIZED_INT = -999; //<------- Spezieller Wert für "nicht initialisiert" (integer)

     { === Protokoll v3: Message-Prefixe === }
     MSG_DIR      = 'DIR:';
     MSG_IDX      = 'IDX:';
     MSG_COUNT    = 'COUNT:';
     MSG_START    = 'START:';
     MSG_APPLE    = 'APPLE:';
     MSG_MOVE     = 'MOVE:';
     MSG_GROW     = 'GROW:';
     MSG_DIE      = 'DIE:';
     MSG_GAMEOVER = 'GAMEOVER:';
     MSG_RESET    = 'RESET';
     MSG_VOTES    = 'VOTES:';      // Server -> alle: '<voted>:<needed>' (Restart-Vote)
     MSG_RESTART  = 'RESTART';     // Client -> Server: eigene Restart-Stimme
     MSG_RESUME   = 'RESUME';    // v8: Server -> alle: Gewinner spielt weiter
     MSG_CONTINUE = 'CONTINUE';  // v8: Client -> Server: Weiterspielen-Request

     GAME_TICK_MS = 144;   // Server-Tickrate = T_gameLoop.Interval (Vorgabe User)

     { === v7: Latenz-Fixes === }
     MP_RENDER_MS   = 33;    // Render-Intervall im MP (Anzeige folgt State schneller)
     OPT_IPPROTO_TCP = 6;    // IPPROTO_TCP (robust gegen Unit-Unterschiede)
     OPT_TCP_NODELAY = 1;    // TCP_NODELAY (Nagle-Algorithmus aus)

implementation

{$R *.lfm}

{ === Thread-sichere Infrastruktur ======================================== }

var
  LogQueue: TStringList = nil;
  LogLock: TCriticalSection = nil;
  GameStateLock: TCriticalSection = nil;
  PendingGameStart: LongInt = 0;   // >0 = PlayerMode, mit dem der Host starten soll
  PendingGameOver: LongInt = 0;    // >0 = WinnerIdx+2 (Host hat keinen Socket!)
  PendingGameReset: LongInt = 0;   // >0 = Host baut die Runde neu auf (RESET)
  PendingVotes: LongInt = 0;       // >0 = voted*16 + needed + 1 (Vote-Stand Host)
  PendingConnLost: LongInt = 0;    // >0 = Client hat die Server-Verbindung verloren
  PendingCount: LongInt = 0;       // v8: >0 = x*16+y+1 (Lobby-Stand fuer Host)
  PendingResume: LongInt = 0;      // v8: >0 = Gewinner spielt weiter (Host-UI)

procedure ThreadLog(const Msg: string);
begin
  if not Assigned(LogLock) then Exit;
  LogLock.Enter;
  try
    LogQueue.Add(Msg);
  finally
    LogLock.Leave;
  end;
end;

{ Darf NUR im Hauptthread aufgerufen werden! }
procedure FlushThreadLog;
var
  Msgs: TStringList;
begin
  if not Assigned(LogLock) then Exit;

  Msgs := nil;
  LogLock.Enter;
  try
    if LogQueue.Count > 0 then
    begin
      Msgs := TStringList.Create;
      Msgs.Assign(LogQueue);
      LogQueue.Clear;
    end;
  finally
    LogLock.Leave;
  end;

  if Msgs <> nil then
  try
    if Assigned(Form2) and Assigned(Form2.M_Console) then
    begin
      // v7 (Latenz): Memo NICHT unbegrenzt wachsen lassen - jedes AddStrings
      // zeichnet das ganze Memo neu und bremst den Hauptthread nach wenigen
      // Minuten spuerbar. Auf die letzten 500 Zeilen begrenzen, ein Update.
      Form2.M_Console.Lines.BeginUpdate;
      try
        Form2.M_Console.Lines.AddStrings(Msgs);
        while Form2.M_Console.Lines.Count > 500 do
          Form2.M_Console.Lines.Delete(0);
      finally
        Form2.M_Console.Lines.EndUpdate;
      end;
    end;
  finally
    Msgs.Free;
  end;
end;

{ HINWEIS (v4): direction[] wird nur noch im LOKALEN Spiel vom Hauptthread
  geschrieben. Richtungen aus Threads landen per GS_SetDirection im
  GameState - SetDirectionLocal/DirectionLock sind mit Phase 3 entfallen. }

{ === GameState-Helfer (einzige erlaubten Zugriffe auf GameState) ========= }

const
  SPAWN_X: array[0..3] of Integer = (40, 720, 720, 40);
  SPAWN_Y: array[0..3] of Integer = (80, 80, 720, 720);

  { === Spielfeld-Raster: EINE Wahrheit fuer Aepfel UND Schlangen ========== }
  { Schlangen bewegen sich auf einem 40px-Raster (Spawns 40/720 bzw. 80/720, }
  { Schritt = cell_size). Aepfel MUESSEN exakt auf diesem Raster liegen -    }
  { sonst kann sie kein Kopf je erreichen (das war der v5-Sammel-Bug).       }
  GRID_COLS = 19;               // X = GRID_X0 .. GRID_X0 + 18*cell_size
  GRID_ROWS = 19;               // Y = GRID_Y0 .. GRID_Y0 + 18*cell_size
  GRID_X0   = 0;
  GRID_Y0   = 80;               // oberste Schlangen-Zeile (= SPAWN_Y[0])
  // Anzahl Zellen: GridAppleCols/GridAppleRows (FormCreate), NICHT fix GRID_COLS/ROWS!

procedure GameStateInit(Mode: Integer);
var
  i: Integer;
begin
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.Mode := Mode;
    GameState.Active := True;
    GameState.AppleX := -1;   // wird per APPLE-Message / Server-Phase-2 gesetzt
    GameState.AppleY := -1;
    for i := 0 to 3 do
    begin
      GameState.Snakes[i].Alive := (i < Mode);
      GameState.Snakes[i].Direction := ' ';
      GameState.Snakes[i].Length := 1;
      GameState.Snakes[i].HeadX := SPAWN_X[i];
      GameState.Snakes[i].HeadY := SPAWN_Y[i];
      SetLength(GameState.Snakes[i].Body, 0);
    end;
  finally
    GameStateLock.Leave;
  end;
end;

procedure GameStateStop;
begin
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.Active := False;
  finally
    GameStateLock.Leave;
  end;
end;

procedure GS_SetDirection(idx: Integer; const Dir: string);
begin
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.Snakes[idx].Direction := Dir;
  finally
    GameStateLock.Leave;
  end;
end;

{ v7 (Phase 6): aktuelle State-Richtung einer Snake (fuer 180°-Schutz/Filter). }
function GS_GetDirection(idx: Integer): string;
begin
  Result := ' ';
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    Result := GameState.Snakes[idx].Direction;
  finally
    GameStateLock.Leave;
  end;
end;

{ v7: Spiel aktiv? (statt bisherigem ungelocktem Feldzugriff in Execute) }
function GS_IsActive: Boolean;
begin
  Result := False;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    Result := GameState.Active;
  finally
    GameStateLock.Leave;
  end;
end;

{ v8: Fortsetzung nach GAMEOVER (Weiterspielen) - Tick wieder aktivieren. }
procedure GS_ResumeGame;
begin
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.Active := True;
  finally
    GameStateLock.Leave;
  end;
end;

{ v7 (Phase 6): true, wenn NewDir die exakte Umkehr von CurDir waere. }
function IsOppositeDir(const CurDir, NewDir: string): Boolean;
begin
  Result := ((CurDir = 'up')    and (NewDir = 'down'))  or
            ((CurDir = 'down')  and (NewDir = 'up'))    or
            ((CurDir = 'left')  and (NewDir = 'right')) or
            ((CurDir = 'right') and (NewDir = 'left'));
end;

procedure GS_SetApple(X, Y: Integer);
begin
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.AppleX := X;
    GameState.AppleY := Y;
  finally
    GameStateLock.Leave;
  end;
end;

{ Prueft, ob auf (X, Y) der Apfel liegt (fuer den Game-Tick, Phase 4). }
function GS_IsAppleAt(X, Y: Integer): Boolean;
begin
  Result := False;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    Result := (GameState.AppleX = X) and (GameState.AppleY = Y);
  finally
    GameStateLock.Leave;
  end;
end;

{ Liest die Basisdaten einer Snake (fuer den Game-Tick). }
procedure GS_GetSnakeBase(idx: Integer; out Alive: Boolean; out Dir: string;
  out X, Y: Integer);
begin
  Alive := False;
  Dir := ' ';
  X := 0;
  Y := 0;
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    Alive := GameState.Snakes[idx].Alive;
    Dir := GameState.Snakes[idx].Direction;
    X := GameState.Snakes[idx].HeadX;
    Y := GameState.Snakes[idx].HeadY;
  finally
    GameStateLock.Leave;
  end;
end;

{ Wendet EINEN Tick-Schritt an: das alte Kopf-Feld wird erstes              }
{ Koerpersegment, der Rest rueckt nach, gekuerzt auf (Laenge - 1)           }
{ Segmente (der Kopf zaehlt nicht als Segment), dann Kopf neu.              }
{ Wird vom Server (GameTick) UND vom Client (MOVE-Handler) benutzt -        }
{ dadurch ziehen Original und Replik den Koerper deterministisch            }
{ identisch nach, ohne dass Segmente uebers Netz muessen.                   }
procedure GS_ApplyMove(idx, NewX, NewY: Integer);
var
  j: Integer;
begin
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    if GameState.Snakes[idx].Alive then
    begin
      SetLength(GameState.Snakes[idx].Body, Length(GameState.Snakes[idx].Body) + 1);
      for j := High(GameState.Snakes[idx].Body) downto 1 do
        GameState.Snakes[idx].Body[j] := GameState.Snakes[idx].Body[j - 1];
      GameState.Snakes[idx].Body[0] := Point(GameState.Snakes[idx].HeadX, GameState.Snakes[idx].HeadY);
      if Length(GameState.Snakes[idx].Body) > GameState.Snakes[idx].Length - 1 then
        SetLength(GameState.Snakes[idx].Body, GameState.Snakes[idx].Length - 1);
      GameState.Snakes[idx].HeadX := NewX;
      GameState.Snakes[idx].HeadY := NewY;
    end;
  finally
    GameStateLock.Leave;
  end;
end;

procedure GS_Grow(idx: Integer);
begin
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    Inc(GameState.Snakes[idx].Length);
  finally
    GameStateLock.Leave;
  end;
end;

procedure GS_Kill(idx: Integer);
begin
  if (idx < 0) or (idx > 3) then Exit;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    GameState.Snakes[idx].Alive := False;
  finally
    GameStateLock.Leave;
  end;
end;

{ === Phase 5: Kollisions-Checks (nur Server, NACH allen Bewegungen) ======== }
{ Liefert eine Bitmaske: Bit i = 1 -> Snake i ist in diesem Tick gestorben.  }
{  - Wand:        Kopf ausserhalb FieldWallL/T/R/B (gleiche Grenzen wie der  }
{                 lokale Wand-Check in T_gameLoopTimer)                      }
{  - Koerper:     Kopf trifft EIGENES oder FREMDES Segment. Snakes, die in   }
{                 FRUEHEREN Ticks starben (Alive=False), werden uebersprungen}
{                 - ihre Leiber liegen nicht mehr auf dem Feld. Snakes, die  }
{                 erst in DIESEM Check sterben, zaehlen noch (die Bewegung   }
{                 war simultan!).                                            }
{  - Kopf-an-Kopf: zwei Koepfe auf derselben Zelle -> BEIDE sterben          }
{ Der Aufrufer (GameTick) wendet das Ergebnis per GS_Kill + BroadcastDie an. }
function GS_CheckDeaths: Integer;
var
  i, k, j: Integer;
  HX, HY: array[0..3] of Integer;
begin
  Result := 0;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    // Koepfe zwischenspeichern
    for i := 0 to GameState.Mode - 1 do
    begin
      HX[i] := GameState.Snakes[i].HeadX;
      HY[i] := GameState.Snakes[i].HeadY;
    end;

    for i := 0 to GameState.Mode - 1 do
    begin
      if not GameState.Snakes[i].Alive then Continue;

      // --- Wand ---
      if (HX[i] < FieldWallL) or (HX[i] > FieldWallR) or
         (HY[i] < FieldWallT) or (HY[i] > FieldWallB) then
      begin
        Result := Result or (1 shl i);
        Continue;                        // tot -> keine weiteren Checks noetig
      end;

      // --- Koerper (eigener + fremder) ---
      for k := 0 to GameState.Mode - 1 do
      begin
        if not GameState.Snakes[k].Alive then Continue;   // Leichname zaehlen nicht
        for j := 0 to High(GameState.Snakes[k].Body) do
          if (HX[i] = GameState.Snakes[k].Body[j].X) and
             (HY[i] = GameState.Snakes[k].Body[j].Y) then
          begin
            Result := Result or (1 shl i);
            Break;
          end;
        if (Result and (1 shl i)) <> 0 then Break;
      end;

      // --- Kopf-an-Kopf (beide sterben) ---
      for k := i + 1 to GameState.Mode - 1 do
        if GameState.Snakes[k].Alive and
           (HX[i] = HX[k]) and (HY[i] = HY[k]) then
          Result := Result or (1 shl i) or (1 shl k);
    end;
  finally
    GameStateLock.Leave;
  end;
end;

{ Anzahl lebender Snakes (fuer die Game-Over-Bedingung, Phase 5). }
function GS_AliveCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    for i := 0 to GameState.Mode - 1 do
      if GameState.Snakes[i].Alive then
        Inc(Result);
  finally
    GameStateLock.Leave;
  end;
end;

{ Index der ersten lebenden Snake, -1 wenn keine lebt (fuer GAMEOVER). }
function GS_FirstAliveSnake: Integer;
var
  i: Integer;
begin
  Result := -1;
  if not Assigned(GameStateLock) then Exit;
  GameStateLock.Enter;
  try
    for i := 0 to GameState.Mode - 1 do
      if GameState.Snakes[i].Alive then
      begin
        Result := i;
        Exit;
      end;
  finally
    GameStateLock.Leave;
  end;
end;

{ TCP ist ein Stream: ein fpRecv garantiert NICHT, dass alles auf einmal    }
{ ankommt. Diese Helfer lesen/schreiben exakt Len Bytes (oder brechen ab).  }
function RecvExactly(Sock: LongInt; Buf: Pointer; Len: Integer): Boolean;
var
  total, got: ssize_t;
begin
  total := 0;
  while total < Len do
  begin
    got := fpRecv(Sock, PAnsiChar(Buf) + total, Len - total, 0);
    if got <= 0 then Exit(False);
    Inc(total, got);
  end;
  Result := True;
end;

function SendExactly(Sock: LongInt; Buf: Pointer; Len: Integer): Boolean;
var
  total, sent: ssize_t;
begin
  total := 0;
  while total < Len do
  begin
    sent := fpSend(Sock, PAnsiChar(Buf) + total, Len - total, 0);
    if sent <= 0 then Exit(False);
    Inc(total, sent);
  end;
  Result := True;
end;

procedure IncThreadCount;
begin
  ThreadCountLock.Enter;
  try
    Inc(ThreadCount);
  finally
    ThreadCountLock.Leave;
  end;
end;

procedure DecThreadCount;
begin
  ThreadCountLock.Enter;
  try
    Dec(ThreadCount);
  finally
    ThreadCountLock.Leave;
  end;
end;

{--------------------------------------------------------------------}
{ TInputQueue                                                        }
{--------------------------------------------------------------------}

constructor TInputQueue.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FCount := 0;
  FHead := 0;
  FTail := 0;
  SetLength(FMessages, 64);
end;

destructor TInputQueue.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TInputQueue.Grow;
var
  NewCap: Integer;
begin
  NewCap := Length(FMessages) * 2;
  SetLength(FMessages, NewCap);
end;

procedure TInputQueue.Enqueue(const Msg: TInputMessage);
begin
  FLock.Enter;
  try
    if FCount = Length(FMessages) then
      Grow;
    FMessages[FTail] := Msg;
    FTail := (FTail + 1) mod Length(FMessages);
    Inc(FCount);
  finally
    FLock.Leave;
  end;
end;

function TInputQueue.Dequeue(out Msg: TInputMessage): Boolean;
begin
  FLock.Enter;
  try
    Result := FCount > 0;
    if Result then
    begin
      Msg := FMessages[FHead];
      FHead := (FHead + 1) mod Length(FMessages);
      Dec(FCount);
    end;
  finally
    FLock.Leave;
  end;
end;

function TInputQueue.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FCount;
  finally
    FLock.Leave;
  end;
end;

procedure TInputQueue.Clear;
begin
  FLock.Enter;
  try
    FCount := 0;
    FHead := 0;
    FTail := 0;
  finally
    FLock.Leave;
  end;
end;

//--------------------------------------------------------------------------//

function GetLocalIPv4: string;
var
  WSAData: TWSAData;
  HostName: array[0..255] of char;
  HostEnt: PHostEnt;
  Addr: PInAddr;
begin
  Result := '0.0.0.0';  // Standardwert, falls keine IP-Adresse gefunden wird

  // Windows Sockets initialisieren
  if WSAStartup($0202, WSAData) <> 0 then
  begin
    Exit;
  end;

  try
    // Hostnamen abrufen
    if gethostname(HostName, SizeOf(HostName)) = 0 then
    begin
      // Host-Eintrag abrufen
      HostEnt := gethostbyname(HostName);
      if Assigned(HostEnt) then
      begin
        Addr := PInAddr(HostEnt^.h_addr_list^);
        if Assigned(Addr) then
          Result := inet_ntoa(Addr^);
      end;
    end;
  finally
    // Windows Sockets aufräumen
    WSACleanup;
  end;
end;

{ pause() wird ausschliesslich von Threads benutzt -> nur Sleep!            }
{ (Application.ProcessMessages aus einem Worker-Thread wirft die            }
{  EThread-Exception "CheckSynchronize called from non-main thread")        }
procedure pause(const ms:integer);
begin
  Sleep(ms);
end;

{--------------------------------------------------------------------}
{ TOrchestratorThread                                                }
{--------------------------------------------------------------------}

constructor TOrchestratorThread.Create(CreateSuspended: Boolean; Server: TServerThread; MaxPlayers: Integer);
begin
  inherited Create(True);          // IMMER suspended anlegen!

  FServer := Server;
  FMaxPlayers := MaxPlayers;
  FNextPlayerIndex := 1;           // Host ist Index 0 -> Remote-Clients ab 1!
  FStartedSent := False;
  FLastTick := 0;
  FPlayerList := TList.Create;
  FPlayerListLock := TCriticalSection.Create;
  FInputQueue := TInputQueue.Create;
  FVoteLock := TCriticalSection.Create;
  FillChar(FRestartVotes, SizeOf(FRestartVotes), 0);
  FVoteDirty := False;
  FNetSendLock := TCriticalSection.Create;        // v7
  FillChar(FInputAccepted, SizeOf(FInputAccepted), 0);  // v7 (Phase 6)
  FResumePossible := 0;                       // v8
  FResumeActive := 0;                         // v8.1
  FWinnerIdx := -1;                           // v8

  Randomize;                     // fuer SpawnApple (serverseitige Apfel-Position)

  FreeOnTerminate := False;        // wird kontrolliert in TServerThread.Destroy freigegeben

  if not CreateSuspended then
    Start;                         // erst JETZT starten (alle Felder sind fertig!)
end;

destructor TOrchestratorThread.Destroy;
var
  i: Integer;
  PInfo: PPlayerInfo;
begin
  FPlayerListLock.Enter;
  try
    for i := 0 to FPlayerList.Count - 1 do
    begin
      PInfo := PPlayerInfo(FPlayerList[i]);
      Dispose(PInfo);
    end;
    FPlayerList.Clear;
  finally
    FPlayerListLock.Leave;
  end;

  FPlayerList.Free;
  FPlayerListLock.Free;
  FInputQueue.Free;
  FVoteLock.Free;
  FNetSendLock.Free;      // v7
  inherited Destroy;
end;

procedure TOrchestratorThread.SendMessageToSocket(Socket: LongInt; const Msg: string);
var
  Len: SizeInt;
  Buf: TBytes;
begin
  // v7 (Latenz): Laenge + Payload in EINEM Puffer -> ein einziges Send/Paket
  // (vorher 2 fpSend pro Nachricht = doppelte Paket- und Syscall-Zahl).
  Len := Length(Msg);
  SetLength(Buf, SizeOf(Len) + Len);
  Move(Len, Buf[0], SizeOf(Len));
  if Len > 0 then
    Move(Msg[1], Buf[SizeOf(Len)], Len);

  // v7: Send komplett serialisieren. Broadcast sendet jetzt ausserhalb des
  // FPlayerListLock (Socket-Snapshot), und RegisterClient sendet die
  // WelcomeMsg aus dem Server-Thread - ohne FNetSendLock koennten sich zwei
  // Sends auf demselben Socket byteweise vermischen (= Protokoll-Bruch).
  FNetSendLock.Enter;
  try
    SendExactly(Socket, @Buf[0], Length(Buf));
  finally
    FNetSendLock.Leave;
  end;
end;

procedure TOrchestratorThread.Broadcast(const Msg: string);
var
  i: Integer;
  PInfo: PPlayerInfo;
  Socks: array of LongInt;
begin
  // v7 (Latenz): Sockets nur unter Lock KOPIEREN, Lock sofort freigeben,
  // DANN senden. fpSend kann blockieren - bisher blockierte das den
  // FPlayerListLock (und damit RegisterClient/UnregisterClient/VoteStatus).
  SetLength(Socks, 0);
  FPlayerListLock.Enter;
  try
    for i := 0 to FPlayerList.Count - 1 do
    begin
      PInfo := PPlayerInfo(FPlayerList[i]);
      if PInfo^.Active then
      begin
        SetLength(Socks, Length(Socks) + 1);
        Socks[High(Socks)] := PInfo^.Socket;
      end;
    end;
  finally
    FPlayerListLock.Leave;
  end;

  for i := 0 to High(Socks) do
    SendMessageToSocket(Socks[i], Msg);
end;

{ === Protokoll v3: Broadcast-Helfer ====================================== }
{ Diese werden ab Phase 3/4/5 aus dem GameTick aufgerufen. Der Host hat    }
{ keinen Socket - fuer ihn steht alles im lokalen GameState (Original).    }

procedure TOrchestratorThread.BroadcastApple(X, Y: Integer);
begin
  Broadcast(MSG_APPLE + IntToStr(X) + ':' + IntToStr(Y));
end;

procedure TOrchestratorThread.BroadcastMove(idx, X, Y: Integer);
begin
  Broadcast(MSG_MOVE + IntToStr(idx) + ':' + IntToStr(X) + ':' + IntToStr(Y));
end;

procedure TOrchestratorThread.BroadcastGrow(idx: Integer);
begin
  Broadcast(MSG_GROW + IntToStr(idx));
end;

procedure TOrchestratorThread.BroadcastDie(idx: Integer);
begin
  Broadcast(MSG_DIE + IntToStr(idx));
end;

procedure TOrchestratorThread.BroadcastGameOver(WinnerIdx: Integer);
begin
  Broadcast(MSG_GAMEOVER + IntToStr(WinnerIdx));
end;

{ === Phase 5: Restart-Vote (User-Vorgabe) ================================== }
{ Der Server zaehlt die Stimmen. Neustart erst wenn ALLE verbundenen Spieler }
{ gevotet haben (Host eingeschlossen). Disconnect senkt die noetige Zahl,    }
{ weil nur AKTIVE Remote-Clients mitgezaehlt werden.                         }

procedure TOrchestratorThread.BroadcastVotes(Voted, Needed: Integer);
begin
  Broadcast(MSG_VOTES + IntToStr(Voted) + ':' + IntToStr(Needed));
  // Host hat keinen Socket -> Vote-Stand ueber die Flush-Timer-Flags holen
  InterLockedExchange(PendingVotes, Voted * 16 + Needed + 1);
end;

procedure TOrchestratorThread.VoteStatus(out Voted, Needed: Integer);
var
  i: Integer;
  PInfo: PPlayerInfo;
begin
  Voted := 0;
  Needed := 1;                          // Host zaehlt immer mit
  FVoteLock.Enter;
  try
    if FRestartVotes[0] then
      Inc(Voted);
    FPlayerListLock.Enter;
    try
      for i := 0 to FPlayerList.Count - 1 do
      begin
        PInfo := PPlayerInfo(FPlayerList[i]);
        if PInfo^.Active then
        begin
          Inc(Needed);
          if (PInfo^.PlayerIndex >= 0) and (PInfo^.PlayerIndex <= 3) and
             FRestartVotes[PInfo^.PlayerIndex] then
            Inc(Voted);
        end;
      end;
    finally
      FPlayerListLock.Leave;
    end;
  finally
    FVoteLock.Leave;
  end;
end;

procedure TOrchestratorThread.AddVote(PlayerIndex: Integer);
begin
  if (PlayerIndex < 0) or (PlayerIndex > 3) then Exit;
  FVoteLock.Enter;
  try
    if not FRestartVotes[PlayerIndex] then
    begin
      FRestartVotes[PlayerIndex] := True;
      FVoteDirty := True;    // Execute zaehlt neu + broadcastet VOTES
      ThreadLog('[Orchestrator] Spieler ' + IntToStr(PlayerIndex + 1) +
                ' stimmt fuer Neustart.');
    end;
  finally
    FVoteLock.Leave;
  end;
end;

procedure TOrchestratorThread.DoReset;
begin
  // Stimmen zuruecksetzen (neue Runde -> neuer Vote)
  FVoteLock.Enter;
  try
    FillChar(FRestartVotes, SizeOf(FRestartVotes), 0);
    FVoteDirty := False;
  finally
    FVoteLock.Leave;
  end;

  // v7 (Phase 6): Rest-Inputs/Wechsel-Flags der alten Runde verwerfen -
  // sonst ist der erste Wechsel der neuen Runde evtl. blockiert.
  FInputQueue.Clear;
  FillChar(FInputAccepted, SizeOf(FInputAccepted), 0);
  FLastTick := GetTickCount64;
  InterLockedExchange(FResumePossible, 0);   // v8: neue Runde -> keine Fortsetzung
  InterLockedExchange(FResumeActive, 0);     // v8.1

  // Neue Runde im Server-Original: Spawns, Laenge 1, Richtung ' ', Active
  GameStateInit(FMaxPlayers);
  Broadcast(MSG_RESET);        // Clients: Replik + UI neu aufbauen
  SpawnApple;                  // neuer Apfel (GS_SetApple + BroadcastApple)
  InterLockedExchange(PendingGameReset, 1);   // Host-UI (kein Socket!)
  ThreadLog('[Orchestrator] Alle bereit - neue Runde startet!');
end;

{ === v8: Weiterspielen nach gewonnener Runde (User-Vorgabe) ================= }
{ Nur der Gewinner darf fortsetzen, nur einmal (InterLockedCompareExchange).  }
{ Der Server oeffnet den Tick wieder (GS_ResumeGame) und sagt allen per        }
{ RESUME Bescheid -> die Clients blenden ihre End-UI aus und schauen zu.       }
{ Stirbt der Gewinner, endet die Runde mit GAMEOVER:<-1> (AliveCount = 0 im    }
{ Tick) -> alle Toten bekommen die Death-UI zurueck -> normaler Vote.          }
procedure TOrchestratorThread.RequestContinue(PlayerIndex: Integer);
begin
  if (PlayerIndex < 0) or (PlayerIndex > 3) then Exit;
  if PlayerIndex <> FWinnerIdx then Exit;                      // nur Gewinner
  if InterLockedCompareExchange(FResumePossible, 0, 1) <> 1 then Exit; // nur 1x

  // v8.1 (Fix): Fortsetzung laeuft -> Neustart-Vote ist gesperrt, bis das
  // FINALE GAMEOVER kommt (sonst koennte ein Disconnect die laufende
  // Bonus-Runde per DoReset abbrechen).
  InterLockedExchange(FResumeActive, 1);

  GS_ResumeGame;                 // Tick laeuft wieder (einzige lebende Snake)
  FLastTick := GetTickCount64;
  Broadcast(MSG_RESUME);         // Clients: End-UI ausblenden, zuschauen
  InterLockedExchange(PendingResume, 1);   // Host-UI (kein Socket!)
  ThreadLog('[Orchestrator] Spieler ' + IntToStr(PlayerIndex + 1) +
            ' spielt weiter - alle anderen schauen zu.');
end;

procedure TOrchestratorThread.RegisterClient(Socket: LongInt; const ClientIP: string; out PlayerIndex: Integer);
var
  PInfo: PPlayerInfo;
  WelcomeMsg: string;
  LobbyFull: Boolean;
begin
  PlayerIndex := -1;
  LobbyFull := False;

  FPlayerListLock.Enter;
  try
    // Host belegt Index 0 lokal -> freie Remote-Slots = FMaxPlayers - 1
    if FPlayerList.Count >= FMaxPlayers - 1 then
    begin
      Exit;  // Server voll – Aufrufer muss Socket schließen
    end;

    PlayerIndex := FNextPlayerIndex;
    Inc(FNextPlayerIndex);

    New(PInfo);
    PInfo^.Socket := Socket;
    PInfo^.PlayerIndex := PlayerIndex;
    PInfo^.IP := ClientIP;
    PInfo^.Active := True;
    FPlayerList.Add(PInfo);

    // Lobby voll? (Host + alle Remote-Clients da)
    if (not FStartedSent) and (FPlayerList.Count = FMaxPlayers - 1) then
    begin
      FStartedSent := True;
      LobbyFull := True;
    end;
  finally
    FPlayerListLock.Leave;
  end;

  // Startnummer + PlayerMode an den neuen Client senden
  WelcomeMsg := 'IDX:' + IntToStr(PlayerIndex) + ':' + IntToStr(FMaxPlayers);
  SendMessageToSocket(Socket, WelcomeMsg);

  ThreadLog('[Orchestrator] Spieler ' + IntToStr(PlayerIndex) +
            ' (' + ClientIP + ') zugewiesen.');

  // Allen aktuellen Lobby-Stand mitteilen: "x/y Spieler"
  Broadcast('COUNT:' + IntToStr(GetTotalPlayerCount) + ':' + IntToStr(FMaxPlayers));
  // v8: Wartebildschirm des Hosts (der hat keinen Socket -> Pending-Flag)
  InterLockedExchange(PendingCount, GetTotalPlayerCount * 16 + FMaxPlayers + 1);

  // Lobby voll -> State initialisieren + START an alle + Host lokal starten
  if LobbyFull then
  begin
    // Server-seitigen GameState aufbauen (Spawns, Laenge 1, Richtung ' ')
    GameStateInit(FMaxPlayers);

    // v7 (Phase 6): Rest-Inputs/Wechsel-Flags verwerfen (defensiv) und die
    // Tick-Uhr neu stellen - sonst waere der erste Wechsel blockiert bzw.
    // der erste Tick der Runde kaeme sofort.
    FInputQueue.Clear;
    FillChar(FInputAccepted, SizeOf(FInputAccepted), 0);
    FLastTick := GetTickCount64;
    InterLockedExchange(FResumePossible, 0);   // v8: neue Runde -> keine Fortsetzung
    InterLockedExchange(FResumeActive, 0);     // v8.1

    // v6: Restart-Votes zuruecksetzen + initialen Stand (0/n) broadcasten
    FVoteLock.Enter;
    try
      FillChar(FRestartVotes, SizeOf(FRestartVotes), 0);
      FVoteDirty := True;
    finally
      FVoteLock.Leave;
    end;
    ThreadLog('[Orchestrator] GameState initialisiert (Mode ' +
              IntToStr(FMaxPlayers) + ', Tick ' + IntToStr(GAME_TICK_MS) + ' ms)');

    Broadcast('START:' + IntToStr(FMaxPlayers));

    // PHASE-2-FIX: Apfel serverseitig wuerfeln (NACH GameStateInit + START!)
    SpawnApple;

    InterLockedExchange(PendingGameStart, FMaxPlayers);  // Host hat keinen Socket!
    ThreadLog('[Orchestrator] Lobby voll – Spiel startet!');
  end;
end;

procedure TOrchestratorThread.UnregisterClient(Socket: LongInt);
var
  i, idx: Integer;
  PInfo: PPlayerInfo;
begin
  idx := -1;
  FPlayerListLock.Enter;
  try
    for i := 0 to FPlayerList.Count - 1 do
    begin
      PInfo := PPlayerInfo(FPlayerList[i]);
      if PInfo^.Socket = Socket then
      begin
        PInfo^.Active := False;
        idx := PInfo^.PlayerIndex;
        ThreadLog('[Orchestrator] Spieler ' + IntToStr(PInfo^.PlayerIndex) +
                  ' disconnected.');
        Break;
      end;
    end;
  finally
    FPlayerListLock.Leave;
  end;

  // v7 (Phase 6, User): Disconnect -> Snake BLEIBT STEHEN (kein DIE-Broadcast).
  // Richtung auf ' ' setzen: GameTick ueberspringt die Snake ab sofort
  // (Dir-' '-Continue) - sie bleibt als lebendes, stehendes Hindernis liegen.
  if idx >= 0 then
    GS_SetDirection(idx, ' ');
  // v8.2 (Fix): Disconnect waehrend der Fortsetzung: Sperre sofort loesen ->
  // der naechste Tick beendet die Runde (AliveCount <= 1 feuert dann wieder),
  // sonst schauen die Zuschauer ewig einer stehenden Snake zu.
  if FResumeActive <> 0 then
    InterLockedExchange(FResumeActive, 0);

  // v6: Disconnect aendert die noetige Restart-Stimmenzahl -> neu zaehlen
  FVoteLock.Enter;
  try
    FVoteDirty := True;
  finally
    FVoteLock.Leave;
  end;

  Broadcast('COUNT:' + IntToStr(GetTotalPlayerCount) + ':' + IntToStr(FMaxPlayers));
  // v8: Wartebildschirm des Hosts aktualisieren (kein Socket -> Pending-Flag)
  InterLockedExchange(PendingCount, GetTotalPlayerCount * 16 + FMaxPlayers + 1);
end;

procedure TOrchestratorThread.AddInput(PlayerIndex: Integer; const Direction: string);
var
  Msg: TInputMessage;
begin
  Msg.PlayerIndex := PlayerIndex;
  Msg.Direction := Direction;
  FInputQueue.Enqueue(Msg);
end;

function TOrchestratorThread.GetPlayerCount: Integer;
begin
  FPlayerListLock.Enter;
  try
    Result := FPlayerList.Count;
  finally
    FPlayerListLock.Leave;
  end;
end;

function TOrchestratorThread.GetTotalPlayerCount: Integer;
begin
  Result := GetPlayerCount + 1;  // +1 = Host (lokal, ohne Socket)
end;

function TOrchestratorThread.GetPlayerIndexBySocket(Socket: LongInt): Integer;
var
  i: Integer;
  PInfo: PPlayerInfo;
begin
  Result := -1;
  FPlayerListLock.Enter;
  try
    for i := 0 to FPlayerList.Count - 1 do
    begin
      PInfo := PPlayerInfo(FPlayerList[i]);
      if PInfo^.Socket = Socket then
      begin
        Result := PInfo^.PlayerIndex;
        Break;
      end;
    end;
  finally
    FPlayerListLock.Leave;
  end;
end;

{ === Apfel serverseitig wuerfeln (PHASE-2-FIX) =========================== }
{ Selbes Raster wie generate_apple (GRID_X0/GRID_Y0 = Schlangen-Raster,     }
{ NICHT mehr P_stats.Height - der lag evtl. neben dem Raster), geprueft     }
{ gegen den SERVER-State (Koepfe + Koerper).                                }
{ Ergebnis: GS_SetApple (Original beim Host) + BroadcastApple (Repliken).   }
{ Der Renderer positioniert I_apple aus dem State - kein Synchronize noetig. }
{ Wird beim Spielstart (RegisterClient) und in Phase 4 nach jedem Fressen   }
{ aufgerufen.                                                               }
procedure TOrchestratorThread.SpawnApple;
var
  X, Y, i, j: Integer;
  Hit: Boolean;
begin
  repeat
    Hit := False;
    X := Random(GridAppleCols) * cell_size + GRID_X0;
    Y := Random(GridAppleRows) * cell_size + GRID_Y0;

    GameStateLock.Enter;
    try
      for i := 0 to FMaxPlayers - 1 do
      begin
        if (GameState.Snakes[i].HeadX = X) and (GameState.Snakes[i].HeadY = Y) then
          Hit := True;
        for j := 0 to High(GameState.Snakes[i].Body) do
          if (GameState.Snakes[i].Body[j].X = X) and (GameState.Snakes[i].Body[j].Y = Y) then
            Hit := True;
      end;
    finally
      GameStateLock.Leave;
    end;
  until not Hit;

  GS_SetApple(X, Y);
  BroadcastApple(X, Y);
  ThreadLog('[Orchestrator] Apfel bei (' + IntToStr(X) + ', ' + IntToStr(Y) + ')');
end;

{ === Game-Tick (PHASE 3+4+5: Bewegung + Fressen + Kollision - aktiv) ===== }
{ Wird alle GAME_TICK_MS (144 ms) aus Execute aufgerufen, solange           }
{ GameState.Active = True.                                                  }
{   PHASE 3 (Bewegung):  Richtung anwenden, Kopf bewegen, Body im State     }
{                        nachziehen (GS_ApplyMove) + BroadcastMove          }
{   PHASE 4 (Fressen):   Kopf == Apfel -> GROW VOR MOVE (s.u.) + SpawnApple }
{   PHASE 5 (Kollision): NACH allen Bewegungen GS_CheckDeaths (Bitmaske),   }
{                        pro toter Snake GS_Kill + BroadcastDie; GAMEOVER   }
{                        wenn <= 1 Snake lebt (Gewinner = letzte lebende,   }
{                        -1 wenn alle tot) -> Host per PendingGameOver      }
{ Der Tick laeuft im Orchestrator-Thread: State-Zugriffe NUR ueber GS_*!    }
{ WICHTIG: Broadcasts NIEMALS unter GameStateLock senden (fpSend kann       }
{ blockieren) - erst State schreiben, Lock freigeben, dann broadcasten.     }
{                                                                           }
{ REIHENFOLGE BEIM FRESSEN (GROW vor MOVE): GS_Grow erhoeht die Laenge,     }
{ BEVOR GS_ApplyMove den Schwanz trimmt -> der Schwanz bleibt im Fress-Tick }
{ stehen (klassisches Snake-Verhalten). Clients bekommen GROW ebenfalls VOR }
{ MOVE und wenden sie in derselben Reihenfolge an (TCP = geordnet) ->       }
{ Replik ist mit dem Server-Original identisch.                             }
procedure TOrchestratorThread.GameTick;
var
  i: Integer;
  Alive: Boolean;
  Dir: string;
  X, Y, NX, NY: Integer;
  WillEat: Boolean;
  DeathMask, AliveCount, Winner: Integer;
begin
  for i := 0 to FMaxPlayers - 1 do
  begin
    GS_GetSnakeBase(i, Alive, Dir, X, Y);

    if not Alive then Continue;
    if (Dir <> 'up') and (Dir <> 'down') and
       (Dir <> 'left') and (Dir <> 'right') then
      Continue;   // ' ' = noch kein Input -> Snake steht (kein MOVE noetig)

    NX := X;
    NY := Y;
    if Dir = 'left'  then Dec(NX, cell_size);
    if Dir = 'right' then Inc(NX, cell_size);
    if Dir = 'up'    then Dec(NY, cell_size);
    if Dir = 'down'  then Inc(NY, cell_size);

    // === PHASE 4: Fressen erkennen (Zielzelle == Apfel) ===
    WillEat := GS_IsAppleAt(NX, NY);

    if WillEat then
    begin
      GS_Grow(i);          // Laenge +1 VOR dem Trim in GS_ApplyMove!
      BroadcastGrow(i);    // GROW geht auch an die Clients VOR MOVE raus
      ThreadLog('[Orchestrator] Spieler ' + IntToStr(i + 1) + ' frisst.');
    end;

    GS_ApplyMove(i, NX, NY);    // Server-Original (Body wird mit nachgezogen)
    BroadcastMove(i, NX, NY);   // Repliken (Host liest lokal, hat keinen Socket)

    if WillEat then
      SpawnApple;         // sofort neuer Apfel (GS_SetApple + BroadcastApple)
  end;

  // === PHASE 5: Kollisionen NACH allen Bewegungen (simultane Semantik) =====
  DeathMask := GS_CheckDeaths;
  if DeathMask <> 0 then
    for i := 0 to FMaxPlayers - 1 do
      if (DeathMask and (1 shl i)) <> 0 then
      begin
        GS_Kill(i);          // Server-Original
        BroadcastDie(i);     // Repliken (Host sieht den Tod im lokalen State)
        ThreadLog('[Orchestrator] Spieler ' + IntToStr(i + 1) + ' ist gestorben.');
      end;

  // === PHASE 5: Game Over, wenn hoechstens eine Snake lebt =================
  AliveCount := GS_AliveCount;
  // v8.2 (Fix): Waehrend der Fortsetzung (Weiterspielen, FResumeActive = 1)
  // endet die Runde erst, wenn der Gewinner STIRBT (AliveCount = 0) - sonst
  // loest der naechste Tick nach RESUME sofort wieder GAMEOVER aus (der
  // Gewinner ist die einzige lebende Snake) und der Winner-Screen blockiert.
  if (AliveCount <= 1) and ((FResumeActive = 0) or (AliveCount = 0)) then
  begin
    Winner := GS_FirstAliveSnake;   // -1 = alle tot
    GameStateStop;                  // keine weiteren Ticks (Reset startet neu)
    // v8: Bei EINDEUTIGEM Gewinner darf dieser weiterspielen (Bonus-Runde) -
    // die Fortsetzung merken; RequestContinue nimmt sie an (nur 1x).
    if Winner >= 0 then
    begin
      FWinnerIdx := Winner;
      InterLockedExchange(FResumePossible, 1);
    end
    else
      InterLockedExchange(FResumePossible, 0);
    // v8.1 (Fix): (finale) Runde zu Ende -> Vote-Sperre der Fortsetzung aufheben
    InterLockedExchange(FResumeActive, 0);
    BroadcastGameOver(Winner);
    InterLockedExchange(PendingGameOver, Winner + 2);   // Host hat keinen Socket!
    if Winner >= 0 then
      ThreadLog('[Orchestrator] Game Over - Gewinner: Spieler ' + IntToStr(Winner + 1))
    else
      ThreadLog('[Orchestrator] Game Over - alle Snakes tot.');
  end;
end;

procedure TOrchestratorThread.Execute;
var
  InputMsg: TInputMessage;
  BroadcastMsg: string;
  VoteDirty: Boolean;
  Voted, Needed: Integer;
  CurDir: string;
begin
  FLastTick := GetTickCount64;

  while not Terminated do
  begin
    // Alle eingetroffenen Inputs abarbeiten
    while FInputQueue.Dequeue(InputMsg) do
    begin
      // === VALIDIERUNG ===
      if (InputMsg.Direction <> 'up') and (InputMsg.Direction <> 'down') and
         (InputMsg.Direction <> 'left') and (InputMsg.Direction <> 'right') then
        Continue;
      if (InputMsg.PlayerIndex < 0) or (InputMsg.PlayerIndex > 3) then
        Continue;

      // === v7 (Phase 6): Redundanz-Filter ==================================
      // Gleiche Richtung wie im State -> nichts zu tun. Killt den Autorepeat-
      // Spam (Windows feuert ~30 KeyDown/s bei gehaltener Taste) BEVOR er
      // als DIR-Broadcast an alle Clients gehen wuerde. Zaehlt NICHT als
      // Wechsel.
      CurDir := GS_GetDirection(InputMsg.PlayerIndex);
      if CurDir = InputMsg.Direction then Continue;

      // === v7 (Phase 6): ein Richtungswechsel pro Tick =====================
      // Analog zu next_gameTick im lokalen Spiel: nur der ERSTE Wechsel
      // eines Spielers zwischen zwei Ticks zaehlt. Reset nach jedem GameTick.
      if FInputAccepted[InputMsg.PlayerIndex] then Continue;

      // === v7 (Phase 6): 180°-Schutz serverseitig ==========================
      // Gegen die aktuell gefahrene State-Richtung pruefen: die exakte
      // Umkehr wird verworfen (war im MP bisher komplett ungeschuetzt).
      if IsOppositeDir(CurDir, InputMsg.Direction) then Continue;

      FInputAccepted[InputMsg.PlayerIndex] := True;

      // === BROADCAST an alle Socket-Clients ===
      // Format: "DIR:<PlayerIndex>:<Direction>"
      BroadcastMsg := 'DIR:' + IntToStr(InputMsg.PlayerIndex) + ':' + string(InputMsg.Direction);
      Broadcast(BroadcastMsg);

      // === Richtung in den server-authoritative State (GameTick liest sie) ===
      GS_SetDirection(InputMsg.PlayerIndex, InputMsg.Direction);
    end;

    // === RESTART-VOTES (Phase 5): neu zaehlen + ggf. neue Runde ==========
    // AddVote/UnregisterClient setzen nur FVoteDirty - Zaehlen, Broadcast   //
    // und Reset laufen HIER im Orchestrator-Thread (serienmaessig zum Tick).//
    FVoteLock.Enter;
    try
      VoteDirty := FVoteDirty;
      FVoteDirty := False;
    finally
      FVoteLock.Leave;
    end;
    if VoteDirty then
    begin
      VoteStatus(Voted, Needed);
      BroadcastVotes(Voted, Needed);
      // v8.1 (Fix): waehrend einer Fortsetzung (Weiterspielen) ist der
      // Neustart gesperrt - die Stimmen bleiben stehen und zaehlen nach dem
      // finalen GAMEOVER weiter.
      if (Needed > 0) and (Voted >= Needed) and (FResumeActive = 0) then
        DoReset;
    end;

    // === GAME-TICK (alle 144 ms, nur wenn Spiel aktiv) ===
    if GS_IsActive and (GetTickCount64 - FLastTick >= GAME_TICK_MS) then
    begin
      FLastTick := GetTickCount64;
      GameTick;   // Phase 3/4/5 aktiv
      // v7 (Phase 6): Wechsel-Fenster neu oeffnen -> bis zum naechsten Tick
      // darf jeder Spieler wieder EINEN Richtungswechsel setzen.
      FillChar(FInputAccepted, SizeOf(FInputAccepted), 0);
    end;

    // v7 (Latenz): 10 -> 2 ms. Mit timeBeginPeriod(1) (FormCreate) ist Sleep
    // endlich ms-genau: Inputs werden in ~2 ms statt bis zu ~15 ms verarbeitet.
    Sleep(2);  // (Game-Tick ist separat: 144 ms)
  end;
end;

{--------------------------------------------------------------------}
{ TServerThread                                                      }
{--------------------------------------------------------------------}

constructor TServerThread.Create(CreateSuspended : boolean; playerMode:integer);
begin
  inherited Create(True);          // IMMER suspended anlegen!

  FServerSocket := INVALID_SOCKET; // wichtig, damit Shutdown() sicher pruefen kann

  self.FServerIp := GetLocalIPv4;
  self.FServerSocket := fpSocket(AF_INET, SOCK_STREAM, 0);
  ThreadLog('Server-Socket wurde erstellt');

  // Addresse festlegen
  FillChar(self.FServerAddress, SizeOf(self.FServerAddress), 0);
  self.FServerAddress.sin_family := AF_INET;
  self.FServerAddress.sin_port := htons(PORT);
  self.FServerAddress.sin_addr.s_addr := inet_addr(PChar(self.FServerIp));
  ThreadLog('Serveraddresse wurde festgelegt');

  // Addresse auf Socket binden
  if fpBind(FServerSocket, @FServerAddress, SizeOf(FServerAddress)) <> 0 then
    ThreadLog('FEHLER beim Bind: ' + SysErrorMessage(SocketError))
  else
    ThreadLog('Serveraddresse wurde an den Server gebunden');

  FClientList := TList.Create;
  FClientListLock := TCriticalSection.Create;

  // Orchestrator starten (MaxPlayers aus der Button-Auswahl)
  FOrchestrator := TOrchestratorThread.Create(False, Self, playerMode);

  FreeOnTerminate := False;        // wird kontrolliert in Pclose freigegeben

  if not CreateSuspended then
    Start;                         // erst JETZT starten (Socket/Bind sind fertig!)
end;

destructor TServerThread.Destroy;
begin
  if Assigned(FOrchestrator) then
  begin
    FOrchestrator.Terminate;
    FOrchestrator.WaitFor;         // sauber warten, statt zu hoffen
    FOrchestrator.Free;            // FreeOnTerminate ist False -> hier freigeben
    FOrchestrator := nil;
  end;

  if Assigned(FClientListLock) then
    FClientListLock.Free;
  if Assigned(FClientList) then
    FClientList.Free;

  inherited Destroy;
end;

constructor THandleClientThread.Create(CreateSuspended : boolean; cclSock: LongInt; cclAddr: TInetSockAddr; PlayerIndex: Integer);
begin
  inherited Create(True);          // IMMER suspended anlegen!

  self.FclSock := cclSock;
  self.FclAddr := cclAddr;
  self.FPlayerIndex := PlayerIndex;

  FreeOnTerminate := True;         // ok: niemand referenziert diesen Thread danach

  if not CreateSuspended then
    Start;                         // erst JETZT starten (FclSock etc. sind gesetzt!)
end;

{--------------------------------------------------------------------}
{ TClientThread                                                      }
{--------------------------------------------------------------------}

constructor TClientThread.Create(CreateSuspended : boolean; ip: string; port: integer);
var
  NoDelay: LongInt;
begin
  inherited Create(True);          // IMMER suspended anlegen!

  FClientSocket := INVALID_SOCKET;
  FConnected := False;
  FSendLock := TCriticalSection.Create;

  //-------------Connection Addr configure---------//
  FillChar(self.FConnectAddr, SizeOf(self.FConnectAddr), 0);
  self.FConnectAddr.sin_family := AF_INET;
  try
     self.FConnectAddr.sin_addr.s_addr := inet_addr(PChar(ip));
  except
    on E: Exception do
    begin
       ShowMessage('IP-Addresse is nicht erlaubt');
       ThreadLog('IP-Addresse is nicht erlaubt');
    end;
  end;

  if self.FConnectAddr.sin_addr.s_addr <> 0 then
  begin
    ThreadLog('Verbindet zu Server: ' + NetAddrToStr(self.FConnectAddr.sin_addr) + '...');
       try
          self.FConnectAddr.sin_port := htons(port);
          ThreadLog('Port: ' + IntToStr(ntohs(self.FConnectAddr.sin_port)));
       except
       on E: Exception do
          begin
               ShowMessage('Port is nicht erlaubt');
               ThreadLog('Port is nicht erlaubt');
          end;
       end;
       self.FClientSocket := fpSocket(AF_INET, SOCK_STREAM, 0);
       ThreadLog('Client-Socket wurde erstellt');
       // v7 (Latenz): Nagle aus -> eigene DIR-Inputs gehen sofort raus
       NoDelay := 1;
       fpSetSockOpt(self.FClientSocket, OPT_IPPROTO_TCP, OPT_TCP_NODELAY,
                    @NoDelay, SizeOf(NoDelay));
  end
  else
  begin
       ShowMessage('IP-Addresse is nicht erlaubt');
       ThreadLog('IP-Addresse is nicht erlaubt');
  end;

  FreeOnTerminate := False;        // NEU: wird kontrolliert in Pclose freigegeben

  if not CreateSuspended then
    Start;                         // erst JETZT starten (Socket/Addr sind fertig!)
end;

destructor TClientThread.Destroy;
begin
  FSendLock.Free;
  inherited Destroy;
end;

procedure TClientThread.SendMessage(const Msg: string);
var
  Len: SizeInt;
  Buf: TBytes;
begin
  if FClientSocket = INVALID_SOCKET then Exit;

  // v7 (Latenz): Laenge + Payload in EINEM Puffer -> ein Send/Paket.
  Len := Length(Msg);
  SetLength(Buf, SizeOf(Len) + Len);
  Move(Len, Buf[0], SizeOf(Len));
  if Len > 0 then
    Move(Msg[1], Buf[SizeOf(Len)], Len);

  FSendLock.Enter;
  try
    SendExactly(FClientSocket, @Buf[0], Length(Buf));
  finally
    FSendLock.Leave;
  end;
end;

procedure TClientThread.SendDirection(const Dir: string);
begin
  if not FConnected then Exit;
  SendMessage('DIR:' + Dir);
end;

procedure TClientThread.Disconnect;
begin
  Terminate;
  if FClientSocket <> INVALID_SOCKET then
  begin
    CloseSocket(FClientSocket);    // weckt das blockierende fpRecv auf
    FClientSocket := INVALID_SOCKET;
  end;
end;

procedure TClientThread.HandleMessage(const Msg: string);
var
  rest, rest2: string;
  p, p2, idx: Integer;
  dir: string;
  ax, ay, winner: Integer;
begin
  if Pos(MSG_DIR, Msg) = 1 then
  begin
    // DIR:<index>:<direction>
    rest := Copy(Msg, 5, MaxInt);
    p := Pos(':', rest);
    if p > 0 then
    begin
      idx := StrToIntDef(Copy(rest, 1, p - 1), -1);
      dir := Copy(rest, p + 1, MaxInt);
      if idx >= 0 then
        GS_SetDirection(idx, dir);   // Replik-State (Renderer liest nur State)
    end;
  end
  else if Pos(MSG_IDX, Msg) = 1 then
  begin
    FPendingMsg := Msg;
    Synchronize(@SyncHandleIdx);      // GUI/Hauptthread
  end
  else if Pos(MSG_START, Msg) = 1 then
  begin
    FPendingMsg := Msg;
    Synchronize(@SyncHandleStart);    // GUI/Hauptthread
  end
  else if Pos(MSG_COUNT, Msg) = 1 then
  begin
    ThreadLog('Lobby: ' + Copy(Msg, 7, MaxInt) + ' Spieler verbunden.');
    // v8: Wartebildschirm aktualisieren (x/y verbunden)
    FPendingMsg := Msg;
    Synchronize(@SyncHandleCount);
  end

  { === Protokoll v3: State-Replik fuettern (kein GUI noetig -> kein Sync) = }
  { === Renderer (MP-Timer) liest Positionen aus dem State ================ }

  else if Pos(MSG_APPLE, Msg) = 1 then
  begin
    // APPLE:<x>:<y>
    rest := Copy(Msg, 7, MaxInt);
    p := Pos(':', rest);
    if p > 0 then
    begin
      ax := StrToIntDef(Copy(rest, 1, p - 1), -1);
      ay := StrToIntDef(Copy(rest, p + 1, MaxInt), -1);
      if (ax >= 0) and (ay >= 0) then
      begin
        GS_SetApple(ax, ay);
        ThreadLog('[Net] Apfel bei (' + IntToStr(ax) + ', ' + IntToStr(ay) + ')');
      end;
    end;
  end
  else if Pos(MSG_MOVE, Msg) = 1 then
  begin
    // MOVE:<idx>:<x>:<y>   (kommt ab Phase 3 pro Tick pro Snake - NICHT loggen!)
    rest := Copy(Msg, 6, MaxInt);
    p := Pos(':', rest);
    if p > 0 then
    begin
      idx := StrToIntDef(Copy(rest, 1, p - 1), -1);
      rest2 := Copy(rest, p + 1, MaxInt);
      p2 := Pos(':', rest2);
      if (idx >= 0) and (p2 > 0) then
      begin
        ax := StrToIntDef(Copy(rest2, 1, p2 - 1), -1);
        ay := StrToIntDef(Copy(rest2, p2 + 1, MaxInt), -1);
        if (ax >= 0) and (ay >= 0) then
          GS_ApplyMove(idx, ax, ay);   // Replik: Kopf + Body deterministisch nachziehen
      end;
    end;
  end
  else if Pos(MSG_GROW, Msg) = 1 then
  begin
    // GROW:<idx>
    idx := StrToIntDef(Copy(Msg, 6, MaxInt), -1);
    if idx >= 0 then
    begin
      // PHASE 4: GROW kommt VOR MOVE an -> Laenge+1 vor dem naechsten Trim.
      // Body-Panel + Laengen-Label erledigt der Renderer aus dem State.
      GS_Grow(idx);
      ThreadLog('[Net] Spieler ' + IntToStr(idx + 1) + ' frisst.');
    end;
  end
  else if Pos(MSG_DIE, Msg) = 1 then
  begin
    // DIE:<idx>
    idx := StrToIntDef(Copy(Msg, 5, MaxInt), -1);
    if idx >= 0 then
    begin
      GS_Kill(idx);
      ThreadLog('[Net] Spieler ' + IntToStr(idx + 1) + ' ist gestorben.');
      // Phase 5: Panels weg / Label rot / Death-UI erledigt der Renderer
      // aus dem State (alive->dead Transition) - Host und Client identisch.
    end;
  end
  else if Pos(MSG_GAMEOVER, Msg) = 1 then
  begin
    // GAMEOVER:<winnerIdx>   (-1 = alle tot)
    winner := StrToIntDef(Copy(Msg, 10, MaxInt), -1);
    GameStateStop;
    if winner >= 0 then
      ThreadLog('[Net] Spiel vorbei! Gewinner: Spieler ' + IntToStr(winner + 1) + '.')
    else
      ThreadLog('[Net] Spiel vorbei! Alle Snakes tot.');
    FPendingMsg := IntToStr(winner);
    Synchronize(@SyncHandleGameOver);   // Gewinner-UI (Hauptthread)
  end
  else if Pos(MSG_VOTES, Msg) = 1 then
  begin
    // VOTES:<voted>:<needed>  (Restart-Vote-Stand, Phase 5)
    FPendingMsg := Msg;
    Synchronize(@SyncHandleVotes);      // Vote-Label (Hauptthread)
  end
  else if Msg = MSG_RESET then
  begin
    // RESET: alle haben fuer Neustart gestimmt -> neue Runde aufbauen
    FPendingMsg := Msg;
    Synchronize(@SyncHandleReset);      // GUI/Hauptthread
  end
  else if Msg = MSG_RESUME then
  begin
    // v8: Gewinner spielt weiter -> End-UI ausblenden, zuschauen
    FPendingMsg := Msg;
    Synchronize(@SyncHandleResume);     // GUI/Hauptthread
  end;
end;

procedure TClientThread.SyncHandleIdx;
var
  rest: string;
  p, idx, mode: Integer;
begin
  // FPendingMsg = 'IDX:<index>:<mode>'  (laeuft im Hauptthread!)
  rest := Copy(FPendingMsg, 5, MaxInt);
  p := Pos(':', rest);
  if p = 0 then Exit;

  idx := StrToIntDef(Copy(rest, 1, p - 1), -1);
  mode := StrToIntDef(Copy(rest, p + 1, MaxInt), -1);
  if (idx < 0) or (mode <= 0) then Exit;

  MyPlayerIndex := idx;
  ThreadLog('Du bist Spieler ' + IntToStr(idx + 1) + ' von ' + IntToStr(mode) +
            '. Warte auf Spielstart...');
end;

procedure TClientThread.SyncHandleStart;
var
  mode: Integer;
begin
  // FPendingMsg = 'START:<mode>'  (laeuft im Hauptthread!)
  if game_started then Exit;          // doppeltes START ignorieren

  mode := StrToIntDef(Copy(FPendingMsg, 7, MaxInt), -1);
  if mode <= 0 then Exit;

  game_started := true;
  mp_mode := mode;     // v6: fuer den RESET-Neuaufbau merken

  // Replik-State initialisieren (identisch zum Server: Spawns, Laenge 1)
  GameStateInit(mode);

  // Join-UI ausblenden
  F_Window.Edt_ipinput.Visible := false;
  F_Window.Edt_portinput.Visible := false;
  F_Window.L_ipadresse.Visible := false;
  F_Window.L_portinput.Visible := false;

  // Snake-Anzahl festlegen + Spiel starten
  setLength(snakes, mode);
  StartGame;
  ThreadLog('Spiel gestartet! Du bist Spieler ' + IntToStr(MyPlayerIndex + 1) + '.');
end;

procedure TClientThread.SyncHandleGameOver;
begin
  // FPendingMsg = '<winnerIdx>'  (laeuft im Hauptthread!)
  ShowGameOverUI(StrToIntDef(FPendingMsg, -1));
  // v8: eigene Snake tot -> Death-UI sicherstellen (idempotent). Deckt ab:
  // Zuschauer nach RESUME (UI war ausgeblendet) oder Gewinner disconnected
  // (dann sieht niemand das Banner -> alle brauchen die Vote-UI).
  if (MyPlayerIndex >= 0) and (MyPlayerIndex <= 3) and
     (not render_alive[MyPlayerIndex]) then
    ShowDeathUI;
end;

procedure TClientThread.SyncHandleVotes;
var
  rest: string;
  p, v, n: Integer;
begin
  // FPendingMsg = 'VOTES:<voted>:<needed>'  (laeuft im Hauptthread!)
  rest := Copy(FPendingMsg, 7, MaxInt);
  p := Pos(':', rest);
  if p = 0 then Exit;
  v := StrToIntDef(Copy(rest, 1, p - 1), 0);
  n := StrToIntDef(Copy(rest, p + 1, MaxInt), 0);
  F_Window.L_votes.Caption := 'Neustart: ' + IntToStr(v) + '/' + IntToStr(n);
end;

procedure TClientThread.SyncHandleReset;
begin
  // RESET: neue Runde  (laeuft im Hauptthread!)
  // Replik identisch zum Server neu initialisieren + UI/Panels neu aufbauen.
  GameStateInit(mp_mode);
  ResetMPGameUI(mp_mode);
  ThreadLog('Alle bereit - neue Runde gestartet!');
end;

procedure TClientThread.SyncHandleCount;
var
  rest: string;
  p, x, y: Integer;
begin
  // FPendingMsg = 'COUNT:<x>:<y>'  (laeuft im Hauptthread!)
  if game_started then Exit;      // nach START kein Wartebildschirm mehr
  rest := Copy(FPendingMsg, 7, MaxInt);
  p := Pos(':', rest);
  if p = 0 then Exit;
  x := StrToIntDef(Copy(rest, 1, p - 1), 0);
  y := StrToIntDef(Copy(rest, p + 1, MaxInt), 0);
  ShowWaiting('Warte auf Spieler: ' + IntToStr(x) + '/' + IntToStr(y) + ' verbunden');
end;

procedure TClientThread.SyncHandleResume;
begin
  // RESUME: Gewinner spielt weiter (laeuft im Hauptthread!)
  // Zuschauer (nicht der Gewinner) behalten den Disconnect-Button.
  GS_ResumeGame;   // v8.1: Replik-Konsistenz (Active wieder True)
  HideEndgameUI(MyPlayerIndex <> last_winner);
  ThreadLog('Der Gewinner spielt weiter - Zuschauen!');
end;

{ Apfel neu wuerfeln - NUR noch lokaler Modus (MP: SpawnApple im Orchestrator) }
{ BUGFIX (v5.1):                                                              }
{  - Raster kommt jetzt aus GRID_X0/GRID_Y0 statt P_stats.Height: lag die     }
{    Panel-Hoehe nicht exakt auf dem Schlangen-Raster, landeten Aepfel auf    }
{    Zellen, die kein Kopf je erreichen konnte (Sammeln lief NIE).            }
{  - Kollisions-Schleife repariert: begin/end stand ausserhalb der for-       }
{    Schleife, dadurch wurde nur die letzte Snake geprueft (und die           }
{    Rekursion war unsauber). Jetzt repeat..until gegen ALLE Koepfe/Koerper.  }
procedure generate_apple;
var
  i, j: Integer;
  Hit: Boolean;
begin
  Randomize;
  repeat
    Hit := False;
    F_Window.I_apple.Left := Random(GridAppleCols) * cell_size + GRID_X0;
    F_Window.I_apple.Top := Random(GridAppleRows) * cell_size + GRID_Y0;

    for i := 0 to High(snakes) do
    begin
      if isDead[i] then Continue;
      if (F_Window.I_apple.Left = snakes[i].Left) and
         (F_Window.I_apple.Top = snakes[i].Top) then
        Hit := True;
      for j := 0 to lngth[i] - 1 do
        if (F_Window.I_apple.Left = bodys[i][j].Left) and
           (F_Window.I_apple.Top = bodys[i][j].Top) then
          Hit := True;
    end;
  until not Hit;
end;

procedure eat(snake_index: integer);
var si: integer;
begin
     si:=snake_index;
     generate_apple;
     setLength(bodys[si],lngth[si]+1);

     //-------create Body--------//
     bodys[si][lngth[si]]:=TPanel.Create(nil);
     bodys[si][lngth[si]].parent:= F_Window;
     bodys[si][lngth[si]].top:=snakes[si].top;
     bodys[si][lngth[si]].Left:=snakes[si].Left;
     bodys[si][lngth[si]].Width:= cell_size;
     bodys[si][lngth[si]].Height:= cell_size;
     //bodys[si][lngth[si]].Caption:=IntToStr(lngth[si]);
     bodys[si][lngth[si]].BevelOuter:=bvNone;
     bodys[si][lngth[si]].Color:=colors[si];

     Inc(lngth[si]);

     case snake_index of
            0:F_Window.L_length1.Caption:='P1 Länge: '+(IntToStr(lngth[si]+1));
            1:F_Window.L_length2.Caption:='P2 Länge: '+(IntToStr(lngth[si]+1));
            2:F_Window.L_length3.Caption:='P3 Länge: '+(IntToStr(lngth[si]+1));
            3:F_Window.L_length4.Caption:='P4 Länge: '+(IntToStr(lngth[si]+1));
     end;
end;

procedure StartGame;
var i:integer;
begin
     //----snake position----//
     snakesX[0]:=40;
     snakesY[0]:=80;
     snakesX[1]:=720;
     snakesY[1]:=80;
     snakesX[2]:=720;
     snakesY[2]:=720;
     snakesX[3]:=40;
     snakesY[3]:=720;

     //-----create snakes----//
     for i:=0 to high(snakes) do
     begin
          isDead[i]:=false;
          deletet_snakes:=-1;
          snakes[i]:=TPanel.Create(nil);
          snakes[i].parent:=F_window;
          snakes[i].Top:=snakesY[i];
          snakes[i].Left:=snakesX[i];
          snakes[i].width:=cell_size;
          snakes[i].height:=cell_size;
          snakes[i].BevelOuter:=bvNone;
          snakes[i].color:=colors[i];;
          // v7 (Phase 6, User): eigene Snake hervorheben - Rahmen ums Panel
          if multiplayer_active and (i = MyPlayerIndex) then
            snakes[i].BorderStyle := bsSingle;

     //-----body length reset--//
          setLength(bodys[i],0);

     //-----direction none-----//
          direction[i]:=' ';

     //------Länge Panel-----//
          lngth[i]:=0;
          last_len_label[i]:=-1;   // MP-Renderer-Label-Cache zuruecksetzen
          F_Window.L_length1.Caption:='P1 Länge: '+(IntToStr(lngth[i]+1));
          F_Window.L_length1.Font.Color:=clBlack;
          F_Window.L_length1.Visible:=true;

          if i= 1 then
          begin
               F_Window.L_length2.Caption:='P2 Länge: '+(IntToStr(lngth[i]+1));;
               F_Window.L_length2.Font.Color:=clBlack;
               F_Window.L_length2.Visible:=true;
          end;

          if i= 2 then
          begin
               F_Window.L_length3.Caption:='P3 Länge: '+(IntToStr(lngth[i]+1));;
               F_Window.L_length3.Font.Color:=clBlack;
               F_Window.L_length3.Visible:=true;
          end;

          if i= 3 then
          begin
               F_Window.L_length4.Caption:='P4 Länge: '+(IntToStr(lngth[i]+1));;
               F_Window.L_length4.Font.Color:=clBlack;
               F_Window.L_length4.Visible:=true;
          end;
     end;

     // v7 (Phase 6, User): eigenes Laengen-Label fett (Rest: normal)
     F_Window.L_length1.Font.Style := [];
     F_Window.L_length2.Font.Style := [];
     F_Window.L_length3.Font.Style := [];
     F_Window.L_length4.Font.Style := [];
     if multiplayer_active then
       case MyPlayerIndex of
         0: F_Window.L_length1.Font.Style := [fsBold];
         1: F_Window.L_length2.Font.Style := [fsBold];
         2: F_Window.L_length3.Font.Style := [fsBold];
         3: F_Window.L_length4.Font.Style := [fsBold];
       end;

     // v7 (Latenz): Im MP rendert der Timer nur noch den State -> haeufiger
     // rendern (33 ms), damit empfangene MOVEs sofort sichtbar werden statt
     // bis zu 144 ms zu warten. SP bleibt bei 144 ms (= Spielgeschwindigkeit).
     if multiplayer_active then
       F_Window.T_gameLoop.Interval := MP_RENDER_MS
     else
       F_Window.T_gameLoop.Interval := GAME_TICK_MS;

     //-----create apple-----//
     if not multiplayer_active then
        generate_apple;   // NUR lokal! MP: Server wuerfelt (SpawnApple -> APPLE -> State)
     F_Window.I_apple.Visible:=true;
     F_Window.L_waiting.Visible := false;   // v8: Wartebildschirm aus
     F_Window.T_gameLoop.Enabled:=true;
end;

procedure gameOver(current_snake:integer);
var j: integer;
begin
     FreeAndNil(snakes[current_snake]);
     direction[current_snake]:='none';
     for j:=0 to lngth[current_snake]-1 do
     begin
         FreeAndNil(bodys[current_snake][j]);
     end;
     isDead[current_snake]:= true;
     Inc(deletet_snakes);
     case current_snake of
          0: F_Window.L_length1.Font.Color:=clRed;
          1: F_Window.L_length2.Font.Color:=clRed;
          2: F_Window.L_length3.Font.Color:=clRed;
          3: F_Window.L_length4.Font.Color:=clRed;
     end;
     if deletet_snakes=high(snakes) then
     begin
         F_Window.T_gameLoop.Enabled:=false;
         F_Window.P_gameover.Visible:= true;
         F_Window.Btn_restart.Visible:=true;
         F_Window.Btn_close.Visible:=True;
     end;
end;

{ === v6 (Phase 5): Death-/GameOver-UI + Runden-Neuaufbau =================== }
{ User-Vorgaben:                                                             }
{  - Tote bekommen sofort P_gameover + Zuschauen- + Disconnect-Button +      }
{    Neustart-Button + Vote-Label                                            }
{  - Der Gewinner bekommt ein GRUENES Winner-Label (selbes Format wie        }
{    P_gameover) + Neustart-Button                                           }
{  - Neustart erst, wenn ALLE (Host eingeschlossen) gevotet haben            }

{ v6.2: Zentriert die aktuell SICHTBAREN Controls einer Zeile auf der      }
{ X-Achse (Fenstermitte). Beim Gewinner fehlt z.B. der Zuschauen-Button -   }
{ statische Positionen aus FormCreate wuerden dann schief aussehen.         }
procedure CenterVisibleRow(Controls: array of TControl);
var
  i, total, x: Integer;
begin
  total := 0;
  for i := 0 to High(Controls) do
    if Controls[i].Visible then
      Inc(total, Controls[i].Width + 12);   // 12 px Abstand
  if total > 0 then
    Dec(total, 12);
  if total <= 0 then Exit;
  x := (F_Window.ClientWidth - total) div 2;
  for i := 0 to High(Controls) do
    if Controls[i].Visible then
    begin
      Controls[i].Left := x;
      Inc(x, Controls[i].Width + 12);
    end;
end;

{ === v8: Wartebildschirm (Lobby) =========================================== }
{ Zentriertes Label. Caption setzen + bei jeder Anzeige NEU zentrieren        }
{ (AutoSize-Breite aendert sich mit dem Text). Nur Hauptthread!               }
procedure ShowWaiting(const Txt: string);
begin
  F_Window.L_waiting.Caption := Txt;
  F_Window.L_waiting.Left := (F_Window.ClientWidth - F_Window.L_waiting.Width) div 2;
  F_Window.L_waiting.Top := (F_Window.ClientHeight - F_Window.L_waiting.Height) div 2;
  F_Window.L_waiting.Visible := true;
  F_Window.L_waiting.BringToFront;   // v8.2: ueber allen Spielfeld-Controls
end;

{ === v8: End-UI ausblenden, wenn der Gewinner weiterspielt (RESUME) ========= }
{ Spectator = true -> Zuschauer behalten den Disconnect-Button (zentriert).   }
procedure HideEndgameUI(Spectator: Boolean);
begin
  F_Window.P_gameover.Visible := false;
  F_Window.L_winner.Visible := false;
  F_Window.Btn_spectate.Visible := false;
  F_Window.Btn_revote.Visible := false;
  F_Window.L_votes.Visible := false;
  F_Window.Btn_continue.Visible := false;
  // Zuschauer koennen waehrend der Fortsetzung jederzeit raus
  F_Window.Btn_disconnect.Visible := Spectator;
  if Spectator then
    CenterVisibleRow([F_Window.Btn_disconnect]);
end;

procedure ShowDeathUI;
begin
  // Wird vom Renderer ausgeloest (alive->dead Transition der EIGENEN Snake),
  // laeuft deshalb immer im Hauptthread - Host UND Client identisch.
  F_Window.P_gameover.Visible := true;
  F_Window.Btn_spectate.Visible := true;
  F_Window.Btn_disconnect.Visible := true;
  if not my_voted then
    F_Window.Btn_revote.Visible := true;
  F_Window.L_votes.Visible := true;
  // v6.2: sichtbare Controls jeder Zeile mittig setzen
  CenterVisibleRow([F_Window.Btn_spectate, F_Window.Btn_disconnect]);
  CenterVisibleRow([F_Window.Btn_revote, F_Window.L_votes]);
end;

procedure ShowGameOverUI(WinnerIdx: Integer);
begin
  last_winner := WinnerIdx;   // v8: fuer RESUME (wer darf weiterspielen?)
  // Gewinner-Anzeige NUR auf der Gewinner-Instanz; Tote haben ihre Death-UI
  // bereits beim Sterben bekommen. WinnerIdx = -1 (alle tot) -> keine
  // Gewinner-Anzeige (dann hat ohnehin jeder die Death-UI).
  if (WinnerIdx >= 0) and (WinnerIdx = MyPlayerIndex) then
  begin
    F_Window.L_winner.Caption := 'Spieler ' + IntToStr(WinnerIdx + 1) + ' gewinnt!';
    F_Window.L_winner.Visible := true;
    if not my_voted then
      F_Window.Btn_revote.Visible := true;
    F_Window.L_votes.Visible := true;
    F_Window.Btn_disconnect.Visible := true;
    F_Window.Btn_continue.Visible := true;   // v8: Weiterspielen (User)
    // v6.2/v8: Zeilen aus den sichtbaren Controls mittig zentrieren
    CenterVisibleRow([F_Window.Btn_disconnect, F_Window.Btn_continue]);
    CenterVisibleRow([F_Window.Btn_revote, F_Window.L_votes]);
  end;
end;

procedure ResetMPGameUI(Mode: Integer);
var
  i, j: Integer;
begin
  // 1) Alle alten Panels restlos entfernen (Koepfe + Koerper)
  for i := 0 to High(snakes) do
    if Assigned(snakes[i]) then
      FreeAndNil(snakes[i]);
  for i := 0 to 3 do
  begin
    for j := 0 to Length(bodys[i]) - 1 do
      if Assigned(bodys[i][j]) then
        FreeAndNil(bodys[i][j]);
    SetLength(bodys[i], 0);
  end;

  // 2) Death-/GameOver-UI ausblenden + eigenen Vote zuruecksetzen
  F_Window.P_gameover.Visible := false;
  F_Window.L_winner.Visible := false;
  F_Window.Btn_spectate.Visible := false;
  F_Window.Btn_disconnect.Visible := false;
  F_Window.Btn_revote.Visible := false;
  F_Window.L_votes.Visible := false;
  F_Window.Btn_continue.Visible := false;   // v8
  last_winner := -1;                        // v8
  my_voted := false;

  // 3) Neue Runde aufbauen: StartGame erstellt die Head-Panels neu, setzt
  //    die Labels schwarz/'Laenge: 1' und aktiviert den Timer.
  //    (generate_apple laeuft im MP nicht - der Apfel kommt per APPLE.)
  SetLength(snakes, Mode);
  StartGame;
end;

procedure TF_Window.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var i:integer;
begin
  {=================================================================}
  { MULTIPLAYER: Jeder steuert nur seine eigene Snake mit WASD.     }
  { Der Input wird NICHT lokal gesetzt, sondern zum Server geschickt}
  { (Host: direkt in die Orchestrator-Queue). Die Antwort kommt als }
  { DIR-Broadcast zurück und setzt direction[] einheitlich.         }
  {=================================================================}
  if multiplayer_active then
  begin
       if not game_started then Exit;   // vor START keine Eingaben

       if is_host then
       begin
            // Host = Index 0, direkt in die Queue (kein Socket nötig)
            if Assigned(Server) and Assigned(Server.FOrchestrator) then
            begin
                 case Key of
                      VK_W: Server.FOrchestrator.AddInput(0, 'up');
                      VK_S: Server.FOrchestrator.AddInput(0, 'down');
                      VK_A: Server.FOrchestrator.AddInput(0, 'left');
                      VK_D: Server.FOrchestrator.AddInput(0, 'right');
                 end;
            end;
       end
       else
       begin
            // Client: Input an den Server senden
            if Assigned(Client) then
            begin
                 case Key of
                      VK_W: Client.SendDirection('up');
                      VK_S: Client.SendDirection('down');
                      VK_A: Client.SendDirection('left');
                      VK_D: Client.SendDirection('right');
                 end;
            end;
       end;
       Exit;
  end;

  {=================================================================}
  { LOKAL / SINGLEPLAYER: bisherige 4-Spieler-Tastatur (unverändert)}
  {=================================================================}
       for i:=0 to high(snakes) do
       begin
       if lngth[i]>0 then
       begin

            //---player1---//
            if (Key=VK_W) and (direction[0]<>'down') and (next_gameTick=true) then
            begin
                 direction[0]:='up';
                 next_gameTick:=false;
            end;

            if (Key=VK_S) and (direction[0]<>'up') and (next_gameTick=true) then
            begin
                 direction[0]:='down';
                 next_gameTick:=false;
            end;

            if (Key=VK_A) and (direction[0]<>'right') and (next_gameTick=true) then
            begin
                 direction[0]:='left';
                 next_gameTick:=false;
            end;

            if (Key=VK_D) and (direction[0]<>'left') and (next_gameTick=true) then
            begin
                 direction[0]:='right';
                 next_gameTick:=false;
            end;

            //---player2---//
            if i=1 then
            begin
            if (Key=VK_UP) and (direction[1]<>'down') and (next_gameTick=true) then
            begin
                 direction[1]:='up';
                 next_gameTick:=false;
            end;

            if (Key=VK_DOWN) and (direction[1]<>'up') and (next_gameTick=true) then
            begin
                 direction[1]:='down';
                 next_gameTick:=false;
            end;

            if (Key=VK_LEFT) and (direction[1]<>'right') and (next_gameTick=true) then
            begin
                 direction[1]:='left';
                 next_gameTick:=false;
            end;

            if (Key=VK_RIGHT) and (direction[1]<>'left') and (next_gameTick=true) then
            begin
                 direction[1]:='right';
                 next_gameTick:=false;
            end;
            end;

            //---player3---//
            if i=2 then
            begin
            if (Key=VK_NUMPAD5) and (direction[2]<>'down') and (next_gameTick=true) then
            begin
                 direction[2]:='up';
                 next_gameTick:=false;
            end;

            if (Key=VK_NUMPAD2) and (direction[2]<>'up') and (next_gameTick=true) then
            begin
                 direction[2]:='down';
                 next_gameTick:=false;
            end;

            if (Key=VK_NUMPAD1) and (direction[2]<>'right') and (next_gameTick=true) then
            begin
                 direction[2]:='left';
                 next_gameTick:=false;
            end;

            if (Key=VK_NUMPAD3) and (direction[2]<>'left') and (next_gameTick=true) then
            begin
                 direction[2]:='right';
                 next_gameTick:=false;
            end;
            end;

            //---player4---//
            if i=3 then
            begin
            if (Key=VK_I) and (direction[3]<>'down') and (next_gameTick=true) then
            begin
                 direction[3]:='up';
                 next_gameTick:=false;
            end;

            if (Key=VK_K) and (direction[3]<>'up') and (next_gameTick=true) then
            begin
                 direction[3]:='down';
                 next_gameTick:=false;
            end;

            if (Key=VK_J) and (direction[3]<>'right') and (next_gameTick=true) then
            begin
                 direction[3]:='left';
                 next_gameTick:=false;
            end;

            if (Key=VK_L) and (direction[3]<>'left') and (next_gameTick=true) then
            begin
                 direction[3]:='right';
                 next_gameTick:=false;
            end;
            end;
       end
       else
       begin
            //------player1----//
            if Key=VK_W then
            begin
                 direction[0]:='up';
            end;

            if Key=VK_S then
            begin
                 direction[0]:='down';
            end;

            if Key=VK_A then
            begin
                 direction[0]:='left';
            end;

            if Key=VK_D then
            begin
                 direction[0]:='right';
            end;

            //------player2----//
            if i=1 then
            begin
            if Key=VK_UP then
            begin
                 direction[1]:='up';
            end;

            if Key=VK_DOWN then
            begin
                 direction[1]:='down';
            end;

            if Key=VK_LEFT then
            begin
                 direction[1]:='left';
            end;

            if Key=VK_RIGHT then
            begin
                 direction[1]:='right';
            end;
            end;

            //------player3----//
            if i=2 then
            begin
            if Key=VK_NUMPAD5 then
            begin
                 direction[2]:='up';
            end;

            if Key=VK_NUMPAD2 then
            begin
                 direction[2]:='down';
            end;

            if Key=VK_NUMPAD1 then
            begin
                 direction[2]:='left';
            end;

            if Key=VK_NUMPAD3 then
            begin
                 direction[2]:='right';
            end;
            end;

            //------player4----//
            if i=3 then
            begin
            if Key=VK_I then
            begin
                 direction[3]:='up';
            end;

            if Key=VK_K then
            begin
                 direction[3]:='down';
            end;

            if Key=VK_J then
            begin
                 direction[3]:='left';
            end;

            if Key=VK_L then
            begin
                 direction[3]:='right';
            end;
            end;
       end;
  end;
end;

{--------------------------------------------------------------------}
{ RenderMultiplayerState (PHASE 3): REINER Renderer fuer den MP             }
{                                                                           }
{ Zeichnet NUR den GameState - keine Bewegung, kein eat, keine Kollision,   }
{ kein gameOver (Bewegen/Fressen entscheidet der Server; Tod = Phase 5).    }
{ Host liest das Original, Clients die Replik - beide ueber DIESEN Code.    }
{ Ablauf: 1) Snapshot unter GameStateLock (GUI-Zugriffe NIE unter Lock!)    }
{         2) Panels + Apfel aus dem Snapshot positionieren.                 }
{ Body-Panels werden bei Bedarf angelegt und die Laengen-Labels aus dem     }
{ State gesetzt: Wachstum aus Phase 4 (GROW) kommt damit implizit mit.      }
{--------------------------------------------------------------------}
procedure RenderMultiplayerState;
var
  i, j: Integer;
  SnapAlive: array[0..3] of Boolean;
  SnapHeadX, SnapHeadY, SnapLen: array[0..3] of Integer;
  SnapBody: array[0..3] of array of TPoint;
  SnapAppleX, SnapAppleY: Integer;
begin
  if not Assigned(GameStateLock) then Exit;

  { 1) Snapshot unter Lock }
  GameStateLock.Enter;
  try
    SnapAppleX := GameState.AppleX;
    SnapAppleY := GameState.AppleY;
    for i := 0 to High(snakes) do
    begin
      SnapAlive[i] := GameState.Snakes[i].Alive;
      SnapHeadX[i] := GameState.Snakes[i].HeadX;
      SnapHeadY[i] := GameState.Snakes[i].HeadY;
      SnapLen[i] := GameState.Snakes[i].Length;
      SetLength(SnapBody[i], Length(GameState.Snakes[i].Body));
      for j := 0 to High(GameState.Snakes[i].Body) do
        SnapBody[i][j] := GameState.Snakes[i].Body[j];
    end;
  finally
    GameStateLock.Leave;
  end;

  { 2) GUI-Update OHNE Lock }
  if (SnapAppleX >= 0) and (SnapAppleY >= 0) then
  begin
    F_Window.I_apple.Left := SnapAppleX;
    F_Window.I_apple.Top := SnapAppleY;
  end;

  for i := 0 to High(snakes) do
  begin
    { PHASE 4: Laengen-Label aus dem State (nur bei Aenderung schreiben) }
    if SnapLen[i] <> last_len_label[i] then
    begin
      last_len_label[i] := SnapLen[i];
      case i of
        0: F_Window.L_length1.Caption := 'P1 Länge: ' + IntToStr(SnapLen[i]);
        1: F_Window.L_length2.Caption := 'P2 Länge: ' + IntToStr(SnapLen[i]);
        2: F_Window.L_length3.Caption := 'P3 Länge: ' + IntToStr(SnapLen[i]);
        3: F_Window.L_length4.Caption := 'P4 Länge: ' + IntToStr(SnapLen[i]);
      end;
    end;

    { PHASE 5: Tod aus dem State zeichnen (alive -> dead Transition).      }
    { Panels entfernen + Label rot - Host und Client laufen durch denselben  }
    { Renderer, also erledigt sich das hier fuer beide identisch.            }
    if not SnapAlive[i] then
    begin
      if render_alive[i] then
      begin
        render_alive[i] := False;
        if Assigned(snakes[i]) then
          FreeAndNil(snakes[i]);
        for j := 0 to Length(bodys[i]) - 1 do
          if Assigned(bodys[i][j]) then
            FreeAndNil(bodys[i][j]);
        SetLength(bodys[i], 0);
        case i of
          0: F_Window.L_length1.Font.Color := clRed;
          1: F_Window.L_length2.Font.Color := clRed;
          2: F_Window.L_length3.Font.Color := clRed;
          3: F_Window.L_length4.Font.Color := clRed;
        end;
        // eigene Snake gestorben? -> Death-UI (User-Vorgabe v6)
        if i = MyPlayerIndex then
          ShowDeathUI;
      end;
      Continue;
    end;

    render_alive[i] := True;

    snakes[i].Left := SnapHeadX[i];
    snakes[i].Top := SnapHeadY[i];

    { fehlende Body-Panels anlegen (State ist laenger als die Anzeige) }
    while Length(bodys[i]) < Length(SnapBody[i]) do
    begin
      SetLength(bodys[i], Length(bodys[i]) + 1);
      bodys[i][High(bodys[i])] := TPanel.Create(nil);
      bodys[i][High(bodys[i])].Parent := F_Window;
      bodys[i][High(bodys[i])].Width := cell_size;
      bodys[i][High(bodys[i])].Height := cell_size;
      bodys[i][High(bodys[i])].BevelOuter := bvNone;
      bodys[i][High(bodys[i])].Color := colors[i];
    end;

    { Panels EXAKT auf State-Position setzen (kein eigenes Nachziehen) }
    for j := 0 to High(SnapBody[i]) do
    begin
      bodys[i][j].Left := SnapBody[i][j].X;
      bodys[i][j].Top := SnapBody[i][j].Y;
    end;
  end;
end;

procedure TF_Window.T_gameLoopTimer(Sender: TObject);
{ HINWEIS (v4, Phase 3): Im Multiplayer ist dieser Timer ein REINER Renderer }
{ (zeichnet nur den GameState). Darunter laeuft unveraendert die LOKALE     }
{ Simulation (Singleplayer).                                               }
var prev_x, prev_y, next_x, next_y: array[0..3] of integer;
    i,j : integer;
    cur_dir: string;
begin
     { === MULTIPLAYER: nur rendern, nichts simulieren (Phase 3) === }
     if multiplayer_active then
     begin
          RenderMultiplayerState;
          Exit;
     end;

     { === LOKAL / SINGLEPLAYER: bisherige Simulation (unveraendert) === }
     for i:=0 to high(snakes) do
     begin

             //------skip dead Snake-----//
             if isDead[i]=true then
                   continue;

             //------direction (nur noch Hauptthread -> direkt lesen)------//
             cur_dir := direction[i];

             case cur_dir of
                  'left': Dec(snakesX[i], cell_size);
                  'up': Dec(snakesY[i], cell_size);
                  'right': Inc(snakesX[i], cell_size);
                  'down': Inc(snakesY[i], cell_size);
             end;

             //------eat (Zielzelle == Apfel, gleiche Semantik wie MP-Server)-------//
             if (i_apple.Left = snakesX[i]) and (i_apple.Top = snakesY[i]) then
             begin
                  eat(i);
             end;

             //-------move snake--------//
             next_x[i]:=snakes[i].Left;         //<----Move Head
             next_y[i]:=snakes[i].top;
             snakes[i].Left:=snakesX[i];
             snakes[i].Top:=snakesY[i];

             if lngth[i]>0 then                 //<-----Move Body
             begin
                  for j:=0 to lngth[i]-1 do
                  begin
                       prev_x[i]:=bodys[i][j].Left;
                       prev_y[i]:=bodys[i][j].top;
                       bodys[i][j].Left:=next_x[i];
                       bodys[i][j].top:=next_y[i];
                       next_x[i]:=prev_x[i];
                       next_y[i]:=prev_y[i];
                  end;
             end;

             //-------Game Over--------//
             if (snakes[i].Top < P_stats.Height) or (snakes[i].Left < 0) or (snakes[i].Top > F_window.Height-P_stats.Height) or (snakes[i].Left > F_window.Width-1) then
             begin
                  gameOver(i);
                  continue;
             end;

             for j:=0 to high(snakes) do
             begin
                  if isDead[j]=true then   //
                   continue;               //<-----skip dead Snake
                  if isDead[i]=true then   //
                   break;                  //

                  if i<>j then
                  begin
                       if (snakes[i].Top=snakes[j].Top) and (snakes[i].Left=snakes[j].Left) then
                       begin
                          gameOver(i);
                          gameOver(j);
                          continue;
                       end;
                  end;

                  for body in bodys[j] do
                  begin
                       if (snakes[i].Top = body.top) and (snakes[i].left = body.left) then
                       begin
                          gameOver(i);
                          break;
                       end;
                  end;
             end;
     end;

     next_gameTick:=true;
end;

{--------------------------------------------------------------------}
{ TServerThread.Execute                                              }
{--------------------------------------------------------------------}

procedure TServerThread.Execute;
var
    ClientAddress: TInetSockAddr;
    ClientSocket: LongInt;
    ClientAddrLen: LongInt;
    HandleClientThread: THandleClientThread;
    PlayerIndex: Integer;
    NoDelay: LongInt;
begin
    // Server-Thread selbst registrieren
    IncThreadCount;
    try
       ThreadLog('Server hört auf IP: ' + NetAddrToStr(FServerAddress.sin_addr));
       ThreadLog('Server-Port: ' + IntToStr(ntohs(FServerAddress.sin_port)));

       // Einmalig vor der Schleife
       if fpListen(self.FServerSocket, 10) <> 0 then
       begin
            ThreadLog('Fehler beim Starten des Servers: ' + SysErrorMessage(SocketError));
            Exit;
       end;

       while server_on do
       begin
            ClientAddrLen := SizeOf(ClientAddress);
            ThreadLog('Server wartet auf Clients...');
            ClientSocket := fpAccept(self.FServerSocket, @ClientAddress, @ClientAddrLen);
            if ClientSocket = -1 then
            begin
                 if not server_on then
                   Break;   // Shutdown: Socket wurde absichtlich geschlossen
                 ThreadLog('Fehler beim Akzeptieren der Verbindung');
            end
            else
            begin
                 ThreadLog('Verbindung von ' + NetAddrToStr(ClientAddress.sin_addr) + ' akzeptiert.');

                 // v7 (Latenz): Nagle aus -> kleine MOVE-Pakete gehen SOFORT
                 // raus statt bis zu ~200 ms gepuffert zu werden.
                 NoDelay := 1;
                 fpSetSockOpt(ClientSocket, OPT_IPPROTO_TCP, OPT_TCP_NODELAY,
                              @NoDelay, SizeOf(NoDelay));

                 // === Orchestrator weist Startnummer zu (ab Index 1!) ===
                  PlayerIndex := -1;
                  if Assigned(FOrchestrator) then
                    FOrchestrator.RegisterClient(ClientSocket, NetAddrToStr(ClientAddress.sin_addr), PlayerIndex);

                  if PlayerIndex = -1 then
                  begin
                    // Server voll – Verbindung ablehnen
                    CloseSocket(ClientSocket);
                    ThreadLog('Server voll – Verbindung abgelehnt.');
                    Continue;
                  end;

                  HandleClientThread := THandleClientThread.Create(False, ClientSocket, ClientAddress, PlayerIndex);
                  pause(50);

                 ThreadLog('Verbundene Clients: ' + IntToStr(self.GetClientCount));
            end;
       end;
    finally
       DecThreadCount;
    end;
end;

function TServerThread.GetClientCount: Integer;
begin
  FClientListLock.Acquire;
  try
    Result := FClientList.Count;
  finally
    FClientListLock.Release;
  end;
end;

procedure TServerThread.AddClient(Sock: LongInt);
begin
  FClientListLock.Enter;
  try
    FClientList.Add(Pointer(Sock));
  finally
    FClientListLock.Leave;
  end;
end;

procedure TServerThread.RemoveClient(Sock: LongInt);
begin
  FClientListLock.Enter;
  try
    FClientList.Remove(Pointer(Sock));
  finally
    FClientListLock.Leave;
  end;
end;

procedure TServerThread.Shutdown;
var
  i: Integer;
  sock: LongInt;
begin
  // Listening-Socket schließen -> fpAccept bricht ab
  if FServerSocket <> INVALID_SOCKET then
  begin
    CloseSocket(FServerSocket);
    FServerSocket := INVALID_SOCKET;
  end;

  // Alle Client-Sockets kappen -> fpRecv bricht in jedem Thread ab
  FClientListLock.Enter;
  try
    for i := 0 to FClientList.Count - 1 do
    begin
      sock := LongInt(FClientList[i]);
      if sock <> INVALID_SOCKET then
        CloseSocket(sock);
    end;
    FClientList.Clear;
  finally
    FClientListLock.Leave;
  end;
end;

{--------------------------------------------------------------------}
{ THandleClientThread.Execute  (Server-Seite, pro Remote-Client)     }
{--------------------------------------------------------------------}

procedure THandleClientThread.Execute;
var
    connected: boolean;
    msg_length: SizeInt;
    DirStr: string;
begin
  try
    IncThreadCount;

    // Client in der Server-Liste registrieren
    if Assigned(Server) then
      Server.AddClient(self.FclSock);

    ThreadLog('Client: ' + NetAddrToStr(self.FclAddr.sin_addr) + ' ist verbunden');
    connected := true;

    while connected do
    begin
      // 1. Länge der kommenden Nachricht empfangen (exakt SizeOf Bytes!)
      if not RecvExactly(self.FclSock, @msg_length, SizeOf(msg_length)) then
      begin
           ThreadLog('Verbindung zu ' + NetAddrToStr(self.FclAddr.sin_addr) + ' geschlossen.');
           Break;  // Verbindung geschlossen oder Fehler
      end;

      // Sicherheit: Maximale Nachrichtengröße prüfen (z.B. 64 KB)
      if (msg_length <= 0) or (msg_length > 65535) then
      begin
           ThreadLog('Ungültige Nachrichtenlänge: ' + IntToStr(msg_length));
           Break;
      end;

      // 2. Speicher reservieren + Nachricht EXAKT empfangen
      SetLength(self.FBuffer, msg_length);
      if not RecvExactly(self.FclSock, @self.FBuffer[0], msg_length) then
      begin
           ThreadLog('Fehler beim Empfangen der Nachricht: ' + SysErrorMessage(SocketError));
           Break;
      end;

      SetString(self.FReceivedMessage, PAnsiChar(@self.FBuffer[0]), msg_length);

      // v7 (Latenz): KEIN Log pro Nachricht mehr - DIRs kamen bisher bei
      // jedem Tastendruck jedes Clients in die Log-Queue und bremsten ueber
      // das Console-Memo den Hauptthread (= sichtbare Ruckler nach kurzer
      // Spielzeit). RESTART/DISCONNECT werden vom Orchestrator geloggt.

      // === Inputs an Orchestrator weiterleiten ===
      if Pos('DIR:', self.FReceivedMessage) = 1 then
      begin
        DirStr := Copy(self.FReceivedMessage, 5, MaxInt);
        if Assigned(Server) and Assigned(Server.FOrchestrator) then
          Server.FOrchestrator.AddInput(FPlayerIndex, DirStr);
      end
      else if self.FReceivedMessage = MSG_RESTART then
      begin
        // v6 (Phase 5): Restart-Vote des Clients
        if Assigned(Server) and Assigned(Server.FOrchestrator) then
          Server.FOrchestrator.AddVote(FPlayerIndex);
      end
      else if self.FReceivedMessage = MSG_CONTINUE then
      begin
        // v8: Gewinner moechte weiterspielen (Server prueft, ob er es darf)
        if Assigned(Server) and Assigned(Server.FOrchestrator) then
          Server.FOrchestrator.RequestContinue(FPlayerIndex);
      end
      else if self.FReceivedMessage = DISCONNECT_MESSAGE then
      begin
        connected := False;
      end;
    end;

    // === Beim Orchestrator abmelden ===
    if Assigned(Server) then
    begin
      if Assigned(Server.FOrchestrator) then
        Server.FOrchestrator.UnregisterClient(self.FclSock);
      Server.RemoveClient(self.FclSock);
    end;

    CloseSocket(self.FclSock);

  finally
         DecThreadCount;
  end;
end;

{--------------------------------------------------------------------}
{ TClientThread – Senden (alt) + Empfangsschleife                    }
{--------------------------------------------------------------------}

procedure TClientThread.sendMsg;
var
    length_of_Data : SizeInt;
    BytesSent: ssize_t;
begin
  length_of_Data := length(Fmsg);

  //-------Die Größe der Nachricht senden---------//
  BytesSent := fpSend(self.FClientSocket, @length_of_Data, SizeOf(length_of_Data), 0);
  if BytesSent = -1 then
    ThreadLog('Fehler beim Senden der Länge: ' + SysErrorMessage(SocketError));

  //------Die eigentliche Nachricht senden----------//
  BytesSent := fpSend(self.FClientSocket, PChar(Fmsg), Length(Fmsg), 0);
  if BytesSent = -1 then
    ThreadLog('Fehler beim Senden der Daten: ' + SysErrorMessage(SocketError))
  else
    ThreadLog('Gesendet: "' + Fmsg + '"');
end;

procedure TClientThread.Execute;
var
    msg_length: SizeInt;
    Buf: TBytes;
    s: string;
begin
    try
       // Client-Thread registrieren
       IncThreadCount;

       //----------Connection---------//
       if fpConnect(self.FClientSocket, @self.FConnectAddr, SizeOf(self.FConnectAddr)) = -1 then
       begin
            ThreadLog('Fehler beim Verbinden mit dem Server: ' + SysErrorMessage(SocketError));
            CloseSocket(self.FClientSocket);
            FClientSocket := INVALID_SOCKET;
            // v8: sonst haengt der Wartebildschirm ('Verbinde...') ewig
            InterLockedExchange(PendingConnLost, 1);
       end
       else
       begin
            FConnected := True;
            ThreadLog('Mit Server ' + NetAddrToStr(self.FConnectAddr.sin_addr) + ' verbunden');

            {=========================================================}
            { EMPFANGSSCHLEIFE                                        }
            { Protokoll: SizeInt Länge + Payload                      }
            { Nachrichten: IDX / COUNT / START / DIR / v3:            }
            { APPLE / MOVE / GROW / DIE / GAMEOVER / VOTES / RESET    }
            {=========================================================}
            while not Terminated do
            begin
              // 1. Länge empfangen (exakt!)
              if not RecvExactly(FClientSocket, @msg_length, SizeOf(msg_length)) then
                Break;   // Server hat getrennt oder Fehler

              if (msg_length <= 0) or (msg_length > 65535) then
              begin
                ThreadLog('Ungültige Nachrichtenlänge vom Server: ' + IntToStr(msg_length));
                Break;
              end;

              // 2. Payload empfangen (exakt!)
              SetLength(Buf, msg_length);
              if not RecvExactly(FClientSocket, @Buf[0], msg_length) then
                Break;

              SetString(s, PAnsiChar(@Buf[0]), msg_length);

              // 3. Nachricht verarbeiten
              HandleMessage(s);
            end;

            FConnected := False;
            if FClientSocket <> INVALID_SOCKET then
            begin
              CloseSocket(FClientSocket);
              FClientSocket := INVALID_SOCKET;
            end;
            ThreadLog('Verbindung zum Server getrennt.');
            InterLockedExchange(PendingConnLost, 1);   // v6: UI -> Startauswahl
       end;
    finally
       DecThreadCount;
    end;
end;

{--------------------------------------------------------------------}
{ playerMode / Form-Events                                           }
{--------------------------------------------------------------------}

procedure playerMode(snakes_lngth : integer);
begin
     if server_on then Exit;              // kein zweiter Server

     server_on := true;                   // VOR dem Create setzen (Race!)
     is_host := true;                     // diese Instanz ist der Host
     multiplayer_active := true;
     game_started := false;               // Spiel startet erst bei voller Lobby!
     MyPlayerIndex := 0;                  // Host ist IMMER Index 0
     my_voted := false;                   // v6: Restart-Vote zuruecksetzen

     //////////////////////////////////////
     Server := TServerThread.Create(false, snakes_lngth);
     //////////////////////////////////////
     F_Window.Btn_2player.Visible:=false;
     F_Window.Btn_3player.Visible:=false;
     F_Window.Btn_4player.Visible:=false;

     ThreadLog('Du bist Spieler 1 (Host). Warte auf ' +
               IntToStr(snakes_lngth - 1) + ' weitere Spieler...');
     // KEIN StartGame hier! Das triggert der Orchestrator über
     // PendingGameStart, sobald die Lobby voll ist.
     ShowWaiting('Warte auf Spieler: 1/' + IntToStr(snakes_lngth) + ' verbunden');  // v8
end;

procedure TF_Window.Btn_singleplayerClick(Sender: TObject);
begin
     multiplayer_active:=false;
     is_host:=false;
     game_started:=true;
     Btn_singleplayer.Visible:=false;
     Btn_multiplayer.Visible:=false;
     setLength(snakes,1);
     StartGame;
end;

procedure TF_Window.Edt_ipinputKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var
    ip: string;
    port: integer;
begin
     if key=VK_RETURN then
     begin
          port:= UNINITIALIZED_INT;
          try
             ip:= Edt_ipinput.Text;
             port:= StrToInt(Edt_portinput.Text);
          except
            on E: Exception do
               ShowMessage('Du musst einen gültigen Port eingeben');
          end;

          if (length(ip) <> 0) and (port<>UNINITIALIZED_INT) then
          begin
               is_host:=false;               // diese Instanz ist ein Client
               multiplayer_active:=true;
               game_started:=false;          // startet erst bei START-Broadcast
               MyPlayerIndex:=-1;            // wird per IDX gesetzt
               my_voted:=false;              // v6: Restart-Vote zuruecksetzen

               Form2.Show;
               Form2.Visible:=true;

               Client:=TClientThread.Create(false,ip,port);
               ShowWaiting('Verbinde mit ' + ip + ' ...');   // v8
          end
          else
          begin
              ShowMessage('Du musst eine gültige IP eingeben');
          end;
     end;

end;

procedure TF_Window.Btn_multiplayerClick(Sender: TObject);
begin
     Btn_singleplayer.Visible:=false;
     Btn_multiplayer.Visible:=false;
     Btn_join.Visible:=true;
     Btn_host.Visible:=true;
end;

procedure TF_Window.Btn_restartClick(Sender: TObject);
begin
     Btn_singleplayer.Visible:=true;
     Btn_multiplayer.Visible:=true;
     total_game_over:=false;
     P_gameover.Visible:=false;
     Btn_restart.Visible:=false;
     Btn_close.Visible:=false;
     i_apple.Visible:=false;
     L_length1.Visible:=false;
     L_length2.Visible:=false;
     L_length3.Visible:=false;
     L_length4.Visible:=false;
end;

{ === v6 (Phase 5): MP-Buttons + Rueckkehr in die Startauswahl ============== }

procedure TF_Window.Btn_spectateClick(Sender: TObject);
begin
  // Zuschauen: Death-Panel ausblenden, die Runde weiter beobachten.
  // Neustart-Button + Vote-Label + Disconnect bleiben sichtbar - sonst
  // koennte man nicht mehr voten/rausgehen und der Restart wuerde blockiert.
  P_gameover.Visible := false;
  Btn_spectate.Visible := false;
end;

procedure TF_Window.Btn_disconnectClick(Sender: TObject);
begin
  // Disconnect: Spiel verlassen und zurueck in die Startauswahl.
  // Client: erst dem Server Bescheid sagen (Vote-Zaehlung!), dann abbauen.
  // Host:   Pclose faehrt den Server herunter -> die Clients landen ueber
  //         PendingConnLost ebenfalls in der Startauswahl.
  if not multiplayer_active then Exit;
  if (not is_host) and Assigned(Client) then
    Client.SendMessage(DISCONNECT_MESSAGE);
  Pclose;            // Threads/Sockets sauber abbauen + Flags zuruecksetzen
  ResetToMenuUI;     // Panels raeumen + Startauswahl zeigen
end;

procedure TF_Window.Btn_revoteClick(Sender: TObject);
begin
  // Restart-Vote abgeben (nur einmal pro Runde)
  if my_voted or (not multiplayer_active) then Exit;
  my_voted := true;
  Btn_revote.Visible := false;       // Vote ist abgegeben
  if is_host then
  begin
    if Assigned(Server) and Assigned(Server.FOrchestrator) then
      Server.FOrchestrator.AddVote(0);           // Host direkt (kein Socket)
  end
  else if Assigned(Client) then
    Client.SendMessage(MSG_RESTART);             // Client -> Server
end;

procedure TF_Window.Btn_continueClick(Sender: TObject);
begin
  // v8: Weiterspielen anfordern (nur der Gewinner sieht den Button).
  // Fortsetzung + Ausblenden der UI kommt per RESUME vom Server (Host:
  // PendingResume) -> einheitlich fuer Host und Clients.
  if not multiplayer_active then Exit;
  Btn_continue.Visible := false;
  if is_host then
  begin
    if Assigned(Server) and Assigned(Server.FOrchestrator) then
      Server.FOrchestrator.RequestContinue(0);   // Host direkt (kein Socket)
  end
  else if Assigned(Client) then
    Client.SendMessage(MSG_CONTINUE);            // Client -> Server
end;

procedure TF_Window.ResetToMenuUI;
var
  i, j: Integer;
begin
  // Nach Disconnect/Verbindungsverlust: ALLE Spiel-Panels abraeumen und die
  // Anfangsauswahl (Singleplayer/Multiplayer) wieder zeigen.
  T_gameLoop.Enabled := false;
  GameStateStop;

  multiplayer_active := false;
  is_host := false;
  game_started := false;
  MyPlayerIndex := -1;
  my_voted := false;

  // Panels entfernen
  for i := 0 to High(snakes) do
    if Assigned(snakes[i]) then
      FreeAndNil(snakes[i]);
  for i := 0 to 3 do
  begin
    for j := 0 to Length(bodys[i]) - 1 do
      if Assigned(bodys[i][j]) then
        FreeAndNil(bodys[i][j]);
    SetLength(bodys[i], 0);
  end;
  SetLength(snakes, 0);

  // Spiel-UI ausblenden
  I_apple.Visible := false;
  P_gameover.Visible := false;
  L_winner.Visible := false;
  Btn_spectate.Visible := false;
  Btn_disconnect.Visible := false;
  Btn_revote.Visible := false;
  L_votes.Visible := false;
  Btn_restart.Visible := false;
  Btn_close.Visible := false;
  L_waiting.Visible := false;      // v8
  InterLockedExchange(PendingCount, 0);   // v8.1 (Fix): kein Stale-Stand
  Btn_continue.Visible := false;   // v8
  last_winner := -1;               // v8
  L_length1.Visible := false;
  L_length2.Visible := false;
  L_length3.Visible := false;
  L_length4.Visible := false;

  // MP-Eingabe-UI ausblenden (falls offen)
  Edt_ipinput.Visible := false;
  Edt_portinput.Visible := false;
  L_ipadresse.Visible := false;
  L_portinput.Visible := false;
  Btn_join.Visible := false;
  Btn_host.Visible := false;
  Btn_2player.Visible := false;
  Btn_3player.Visible := false;
  Btn_4player.Visible := false;

  // Anfangsauswahl zeigen
  Btn_singleplayer.Visible := true;
  Btn_multiplayer.Visible := true;
end;

procedure TF_Window.Pclose;
begin
  // Verhindert, dass diese Prozedur rekursiv oder parallel läuft
  if FClosing then Exit;
  FClosing := True;

  // 1. Flag setzen: Server nimmt keine neuen Verbindungen an
  server_on := False;
  GameStateStop;              // Game-Tick (Orchestrator) anhalten

  // 2. Server-Shutdown (schließt Listen-Socket und alle Client-Sockets)
  if Assigned(Server) then
    Server.Shutdown;

  // 3. laufenden Client (Joiner) beenden -> sonst haengt die Warteschleife!
  if Assigned(Client) then
    Client.Disconnect;   // Terminate + Socket zu -> fpRecv wacht auf

  // 4. Warten, bis alle Threads sich beendet haben
  Form2.M_Console.Lines.Add('Warte auf Threads in Close...');
  while ThreadCount > 0 do
  begin
    Sleep(50);
    Application.ProcessMessages;  // GUI bleibt reaktiv (Hauptthread -> ok!)
  end;

  // 5. Server + Client JETZT erst freigeben (FreeOnTerminate = False!)
  if Assigned(Server) then
  begin
    Server.Free;         // Destroy beendet auch den Orchestrator
    Server := nil;
  end;
  if Assigned(Client) then
  begin
    Client.Free;
    Client := nil;
  end;

  multiplayer_active := false;
  is_host := false;
  game_started := false;

  // Form2 explizit schließen, bevor F_Window zerstört wird
  if Assigned(Form2) then
    Form2.Close;

  // 6. Close NICHT aufrufen! Das macht der Aufrufer (FormCloseQuery)

  // v6: FClosing zuruecksetzen - Pclose wird jetzt auch vom Disconnect-Button
  // benutzt (zurueck ins Menue, App laeuft weiter). Beim echten Programm-Ende
  // aendert das nichts (FormCloseQuery laeuft danach ohnehin nur durch).
  FClosing := False;
end;

procedure TF_Window.Btn_closeClick(Sender: TObject);
begin
     Close;  // Löst FormCloseQuery aus, nicht direkt Pclose!
end;

procedure TF_Window.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
     if FClosing then
     begin
          // Wir sind bereits im Schließen-Prozess, erlauben das Schließen
          CanClose := True;
          Exit;
     end;

     // Erst verweigern, damit wir aufräumen können
     CanClose := False;

     // Aufräumen und auf Threads warten
     Pclose;

     // Jetzt ist alles sauber, Schließen erlauben
     CanClose := True;
end;

procedure TF_Window.Btn_hostClick(Sender: TObject);
begin
     Btn_join.Visible:=false;
     Btn_host.Visible:=false;
     Btn_2player.Visible:=true;
     Btn_3player.Visible:=true;
     Btn_4player.Visible:=true;
     Form2.Show;
     Form2.Visible:=true;
end;

procedure TF_Window.Btn_joinClick(Sender: TObject);
begin
     Btn_join.Visible:=false;
     Btn_host.Visible:=false;
     Edt_ipinput.Visible:=true;
     Edt_portinput.Visible:=true;
     L_ipadresse.Visible:=true;
     L_portinput.Visible:=true;
end;

procedure TF_Window.Btn_2playerClick(Sender: TObject);
begin
     playerMode(2);
end;

procedure TF_Window.Btn_3playerClick(Sender: TObject);
begin
     playerMode(3);
end;

procedure TF_Window.Btn_4playerClick(Sender: TObject);
begin
     playerMode(4);
end;

procedure TF_Window.FormCreate(Sender: TObject);
var
  maxLeft, maxTop, btnX: Integer;
begin
     ThreadCount:=0;
     ThreadCountLock := TCriticalSection.Create;
     // v7 (Latenz): Windows-Timer-Aufloesung auf 1 ms heben - Sleep() und
     // GetTickCount64 werden erst damit ms-genau (sonst ~15,6 ms Raster:
     // Server-Tick und Input-Verarbeitung jitterten sichtbar).
     timeBeginPeriod(1);

     // Thread-Log-Queue + Locks
     LogQueue := TStringList.Create;
     LogLock := TCriticalSection.Create;
     GameStateLock := TCriticalSection.Create;
     PendingGameStart := 0;
     PendingGameOver := 0;
     PendingGameReset := 0;
     PendingVotes := 0;
     PendingConnLost := 0;
     PendingCount := 0;      // v8
     PendingResume := 0;     // v8
     GameState.Active := false;

     // Apfel-Raster an die TATSAECHLICHEN Spielfeld-Grenzen anpassen (v5.2):
     // Nur Zellen, die (a) VOLL sichtbar sind und (b) von einer Snake ohne
     // Wand-Tod erreichbar sind. Einmalig hier im Hauptthread berechnet,
     // damit der Server-Thread (SpawnApple) keine GUI-Werte lesen muss.
     maxLeft := ClientWidth - cell_size;                  // (a) voll sichtbar
     if Width - 1 < maxLeft then maxLeft := Width - 1;    // (b) Wand-Check rechts
     GridAppleCols := (maxLeft - GRID_X0) div cell_size + 1;
     if GridAppleCols < 1 then GridAppleCols := 1;

     maxTop := ClientHeight - cell_size;                  // (a) voll sichtbar
     if Height - P_stats.Height < maxTop then
       maxTop := Height - P_stats.Height;                 // (b) Wand-Check unten
     GridAppleRows := (maxTop - GRID_Y0) div cell_size + 1;
     if GridAppleRows < 1 then GridAppleRows := 1;

     // === v6 (Phase 5): Wand-Grenzen fuer den serverseitigen Check =========
     // Exakt die Werte des lokalen Wand-Checks (T_gameLoopTimer).           //
     FieldWallL := 0;
     FieldWallT := P_stats.Height;
     FieldWallR := Width - 1;
     FieldWallB := Height - P_stats.Height;

     // === v6 (Phase 5): Laufzeit-Controls erzeugen (kein .lfm noetig!) ====
     // v6.1-Layout (User): Buttons als Gruppe in der MITTE der X-Achse,     //
     // UNTER dem GameOver-Panel bzw. dem Winner-Banner.                     //
     btnX := (ClientWidth - (120 + 12 + 120)) div 2;   // 2 Controls + Abstand

     Btn_spectate := TButton.Create(Self);
     with Btn_spectate do
     begin
       Parent := Self;
       Caption := 'Zuschauen';
       Left := btnX;
       Top := P_gameover.Top + P_gameover.Height + 8;
       Width := 120;
       Height := 30;
       Visible := false;
       OnClick := @Btn_spectateClick;
     end;

     Btn_disconnect := TButton.Create(Self);
     with Btn_disconnect do
     begin
       Parent := Self;
       Caption := 'Disconnect';
       Left := btnX + 132;
       Top := P_gameover.Top + P_gameover.Height + 8;
       Width := 120;
       Height := 30;
       Visible := false;
       OnClick := @Btn_disconnectClick;
     end;

     Btn_revote := TButton.Create(Self);
     with Btn_revote do
     begin
       Parent := Self;
       Caption := 'Neustart';
       Left := btnX;
       Top := P_gameover.Top + P_gameover.Height + 46;
       Width := 120;
       Height := 30;
       Visible := false;
       OnClick := @Btn_revoteClick;
     end;

     // v8: Weiterspielen-Button (nur Gewinner, selbe Zeile wie Disconnect -
     // endgueltige Position setzt CenterVisibleRow beim Anzeigen).
     Btn_continue := TButton.Create(Self);
     with Btn_continue do
     begin
       Parent := Self;
       Caption := 'Weiterspielen';
       Left := btnX + 132;
       Top := P_gameover.Top + P_gameover.Height + 8;
       Width := 120;
       Height := 30;
       Visible := false;
       OnClick := @Btn_continueClick;
     end;

     L_votes := TLabel.Create(Self);
     with L_votes do
     begin
       Parent := Self;
       Caption := 'Neustart: 0/0';
       Left := btnX + 132;
       Top := P_gameover.Top + P_gameover.Height + 52;
       // KEIN Width/AutoSize:=false - AutoSize (Standard) passt die Breite
       // an den Text an (v6.2: 'Neustart: 0/2' wurde abgeschnitten).
       // Die endgueltige Mitte setzt CenterVisibleRow beim Anzeigen.
       Visible := false;
     end;

     // v6.1 (User): Winner-Label als Banner ueber die GESAMTE X-Achse,
     // Name in der Mitte SCHWARZ, Hintergrund GRUEN.
     L_winner := TLabel.Create(Self);
     with L_winner do
     begin
       Parent := Self;
       Caption := '';
       AutoSize := false;               // v6.2: VOR Width/Height! Sonst
       Left := 0;                       // verwirft das Label die Breite wieder
       Top := P_gameover.Top;           // (AutoSize=Standard -> Mini-Box links)
       Width := F_Window.Width;            // gesamte X-Achse
       Height := P_gameover.Height;     // Hoehe wie das Game-Over-Panel
       Anchors := [akLeft, akTop, akRight];   // bleibt bei Resize vollbreit
       Alignment := taCenter;           // Name horizontal mittig
       Layout := tlCenter;              // ...und vertikal mittig
       Transparent := false;            // Hintergrund mitzeichnen
       Color := clGreen;                // Hintergrund GRUEN
       Font.Assign(P_gameover.Font);
       Font.Color := clBlack;           // Name SCHWARZ
       Visible := false;
     end;

     // v8: Wartebildschirm-Label (Lobby). Position/Zentrierung setzt
     // ShowWaiting bei jeder Anzeige neu (AutoSize-Breite variiert).
     L_waiting := TLabel.Create(Self);
     with L_waiting do
     begin
       Parent := Self;
       Caption := '';
       Font.Size := 14;
       Transparent := false;   // v8.2: eigener Hintergrund -> unuebersehbar
       Color := clWhite;
       Font.Style := [fsBold];
       Font.Color := clBlack;
       Visible := false;
     end;

     my_voted := false;
     mp_mode := 0;
     last_winner := -1;      // v8

     // Multiplayer-Status
     multiplayer_active := false;
     is_host := false;
     game_started := false;
     MyPlayerIndex := -1;

     FLogFlushTimer := TTimer.Create(Self);
     FLogFlushTimer.Interval := 100;   // alle 100 ms Queue leeren + ggf. Spiel starten
     FLogFlushTimer.OnTimer := @LogFlushTimerTick;

     Btn_singleplayer.Visible:=true;
     Btn_multiplayer.Visible:=true;
     server_on:=false;
end;

procedure TF_Window.LogFlushTimerTick(Sender: TObject);
var
  m, w, pv, cl, c, r: Integer;
begin
     FlushThreadLog;

     // Host-Spielstart: Orchestrator hat Lobby-voll gemeldet
     m := PendingGameStart;
     if (m > 0) and (not game_started) then
     begin
          PendingGameStart := 0;
          PendingCount := 0;      // v8.1 (Fix): Lobby-Stand verwerfen (Spiel laeuft)
          game_started := true;
          mp_mode := m;        // v6: fuer den RESET-Neuaufbau merken
          // HINWEIS: GameStateInit(mode) hat der Orchestrator bereits
          // server-seitig gemacht (Host = Original, keine Replik!)
          setLength(snakes, m);
          StartGame;
          ThreadLog('Spiel gestartet! Du bist Spieler 1 (Host).');
     end;

     // === v6 (Phase 5): Host-Events (Host hat keinen Socket!) =============
     // Game Over -> Gewinner-UI
     w := PendingGameOver;
     if w > 0 then
     begin
          PendingGameOver := 0;
          ShowGameOverUI(w - 2);   // Codierung: WinnerIdx + 2 (-1 = alle tot)
          // v8: eigene Snake tot -> Death-UI sicherstellen (idempotent),
          // z.B. Zuschauer nach RESUME (UI war ausgeblendet).
          if (MyPlayerIndex >= 0) and (MyPlayerIndex <= 3) and
             (not render_alive[MyPlayerIndex]) then
            ShowDeathUI;
     end;

     // Vote-Stand -> Vote-Label (Codierung: voted*16 + needed + 1)
     pv := PendingVotes;
     if pv > 0 then
     begin
          PendingVotes := 0;
          L_votes.Caption := 'Neustart: ' + IntToStr((pv - 1) div 16) +
                             '/' + IntToStr((pv - 1) mod 16);
     end;

     // Alle haben gevotet -> neue Runde auf dem Host aufbauen
     if PendingGameReset > 0 then
     begin
          PendingGameReset := 0;
          ResetMPGameUI(mp_mode);
          ThreadLog('Alle bereit - neue Runde gestartet!');
     end;

     // v8: Lobby-Stand fuer den Host-Wartebildschirm (Codierung x*16+y+1)
     // v8.1 (Fix): Flag IMMER konsumieren - der Guard darf das Loeschen nicht
     // verhindern, sonst feuert ein alter Stand nach der Rueckkehr ins Menue.
     c := PendingCount;
     if c > 0 then
     begin
          PendingCount := 0;
          if not game_started then
            ShowWaiting('Warte auf Spieler: ' + IntToStr((c - 1) div 16) +
                        '/' + IntToStr((c - 1) mod 16) + ' verbunden');
     end;

     // v8: Gewinner (Host) spielt weiter -> End-UI ausblenden
     r := PendingResume;
     if r > 0 then
     begin
          PendingResume := 0;
          HideEndgameUI(MyPlayerIndex <> last_winner);
          ThreadLog('Der Gewinner spielt weiter - Zuschauen!');
     end;

     // Client: Server-Verbindung verloren (z.B. Host hat disconnected)
     cl := PendingConnLost;
     if cl > 0 then
     begin
          PendingConnLost := 0;
          if multiplayer_active and (not is_host) then
          begin
               ThreadLog('Verbindung zum Server verloren - zurueck zur Auswahl.');
               ResetToMenuUI;
          end;
     end;
end;

procedure TF_Window.FormDestroy(Sender: TObject);
begin
     timeEndPeriod(1);   // v7: Gegenstueck zu timeBeginPeriod (FormCreate)
     // Locks freigeben
     if Assigned(ThreadCountLock) then
        ThreadCountLock.Free;
     if Assigned(GameStateLock) then
        GameStateLock.Free;
     if Assigned(LogLock) then
        LogLock.Free;
     if Assigned(LogQueue) then
        LogQueue.Free;
end;

procedure TF_Window.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
     self.pclose;
end;
end.