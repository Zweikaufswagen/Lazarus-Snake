unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls, LCLType, LCLIntf, Sockets, winsock, SyncObjs, Unit3;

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
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure T_gameLoopTimer(Sender: TObject);
  private

  public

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
         FBuffer: array[0..BUFFER_SIZE] of char;
         FReceivedMessage: string;
    protected
             procedure Execute; override;
    public
             constructor Create(CreateSuspended : boolean);
  end;

  THandleClientThread = class(TServerThread)
  private
    FclSock: LongInt;
    FclAddr: TInetSockAddr;
  protected
           procedure Execute; override;
  public
           constructor Create(CreateSuspended : boolean; cclSock: LongInt; cclAddr: TInetSockAddr);
  end;
  TClientThread = class(TThread)
    private
      var
           FClientSocket: LongInt;
           //FClientAddress: TInetSockAddr;
           FConnectAddr: TInetSockAddr;
           Fmsg: string;

      procedure sendMsg;

    protected
      procedure Execute; override;

    public
      constructor Create(CreateSuspended : boolean; ip: string; port: integer);

  end;

var
   //Game Vars
  F_Window: TF_Window;
  cell_size: integer = 40;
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

const
     HEADER = 64; //<------- Anzahl der Bytes von der ersten nachricht die der Server von einem Client empfängt
     DISCONNECT_MESSAGE = '!DISCONNECT';
     UNINITIALIZED_INT = -999; //<------- Spezieller Wert für "nicht initialisiert" (integer)

implementation

{$R *.lfm}

{ TF_Window }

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
    //writeln('WSAStartup fehlgeschlagen');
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

procedure pause(const ms:integer);
var tstart,tende    :cardinal;
begin
  tstart:=GetTickCount;
  tstart:=tstart+ms;
  repeat
    tende:=GetTickCount;
    Application.ProcessMessages;
  until tende>tstart;
end;

constructor TServerThread.Create(CreateSuspended : boolean);
begin
  FreeOnTerminate := True;
  inherited Create(CreateSuspended);

  if server_on = false then
  begin
      self.FServerIp:=GetLocalIPv4;
      self.FServerSocket:=fpSocket(AF_INET, SOCK_STREAM, 0); //<----- create socket
      Form2.M_Console.Lines.Add('Server-Socket wurde erstellt');

      // Addresse festlegen
      FillChar(self.FServerAddress, SizeOf(self.FServerAddress), 0);
      self.FServerAddress.sin_family:=AF_INET;
      self.FServerAddress.sin_port := htons(self.PORT);
      self.FServerAddress.sin_addr.s_addr := inet_addr(PChar(self.FServerIp));;
      Form2.M_Console.Lines.Add('Serveraddresse wurde festgelgt');

      // Addresse auf Socket binden
      fpBind(FServerSocket, @FServerAddress, SizeOf(FServerAddress));
      Form2.M_Console.Lines.Add('Serveraddresse wurde an den Server gebunden');
  end;
end;

constructor THandleClientThread.Create(CreateSuspended : boolean; cclSock: LongInt; cclAddr: TInetSockAddr);
begin
  FreeOnTerminate := True;
  inherited Create(CreateSuspended);
  self.FclSock:=cclSock;
  self.FclAddr:=cclAddr;
end;

constructor TClientThread.Create(CreateSuspended : boolean; ip: string; port: integer);
begin
     FreeOnTerminate := True;
     inherited Create(CreateSuspended);

     //-------------Cennection Addr configure---------//

     self.FConnectAddr.sin_family:=AF_INET;
     try
        self.FConnectAddr.sin_addr.s_addr := inet_addr(PChar(ip));;
     except
       on E: Exception do
       begin
          ShowMessage('IP-Addresse is nicht erlaubt');
          Form2.M_Console.Lines.Add('IP-Addresse is nicht erlaubt');
       end;
     end;

     if self.FConnectAddr.sin_addr.s_addr <> 0 then
     begin
       Form2.M_Console.Lines.Add('Verbindet zu Server: '+ NetAddrToStr(self.FConnectAddr.sin_addr)+'...');
          try
             self.FConnectAddr.sin_port := htons(port);
             Form2.M_Console.Lines.Add('Port: '+ IntToStr(ntohs(self.FConnectAddr.sin_port)));
          except
          on E: Exception do
             begin
                  ShowMessage('Port is nicht erlaubt');
                  Form2.M_Console.Lines.Add('Port is nicht erlaubt');
             end;
          end;
          self.FClientSocket:=fpSocket(AF_INET, SOCK_STREAM, 0); //<----- create socket
          Form2.M_Console.Lines.Add('Client-Socket wurde erstellt');
     end
     else
     begin
          ShowMessage('IP-Addresse is nicht erlaubt');
          Form2.M_Console.Lines.Add('IP-Addresse is nicht erlaubt');
     end;
end;

procedure generate_apple;
var i:integer;
begin
     randomize;
     F_Window.i_apple.Top:=random(19)*cell_size+F_Window.P_stats.Height;
     F_Window.i_apple.Left:=random(19)*cell_size;
     for i:=0 to high(snakes) do
     if isDead[i]=true then        //
        continue;                 //<------skip dead Snake
     begin
          if (F_window.i_apple.top=snakes[i].top) and (F_window.i_apple.left=snakes[i].left) then
             generate_apple;
          for body in bodys[i] do
          begin
               if (F_window.i_apple.top=body.top) and (F_window.i_apple.left=body.left) then
                  generate_apple;
          end;
     end;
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

     //-----body length reset--//
          setLength(bodys[i],0);

     //-----direction none-----//
          direction[i]:=' ';

     //------Länge Panel-----//
          lngth[i]:=0;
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

     //-----create apple-----//
     generate_apple;
     F_Window.I_apple.Visible:=true;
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

procedure TF_Window.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var i:integer;
begin
  //if (direction[0] <> 'none') and (direction[1] <> 'none') and (direction[2] <> 'none') and (direction[3] <> 'none')then
  //begin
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

            if (Key=VK_A) and (direction[0]<>'rigth') and (next_gameTick=true) then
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

            if (Key=VK_LEFT) and (direction[1]<>'rigth') and (next_gameTick=true) then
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

            if (Key=VK_NUMPAD1) and (direction[2]<>'rigth') and (next_gameTick=true) then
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

            if (Key=VK_J) and (direction[3]<>'rigth') and (next_gameTick=true) then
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
       //end;
  end;
end;

procedure TF_Window.T_gameLoopTimer(Sender: TObject);
var prev_x, prev_y, next_x, next_y: array[0..3] of integer;
    i,j : integer;
begin
     for i:=0 to high(snakes) do
     begin

             //------skip dead Snake-----//
             if isDead[i]=true then
                   continue;

             //------direction------//
             case direction[i] of
                  'left': Dec(snakesX[i], cell_size);
                  'up': Dec(snakesY[i], cell_size);
                  'right': Inc(snakesX[i], cell_size);
                  'down': Inc(snakesY[i], cell_size);
             end;

             //------eat-------//
             if (i_apple.Top=snakes[i].Top) and (i_apple.Left=snakes[i].left) then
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

procedure TServerThread.Execute;
var
    ClientAddress: TInetSockAddr;
    ClientSocket: LongInt;
    ClientAddrLen: LongInt;
    HandleClientThread: THandleClientThread;
begin
   ThreadCount:=0;
   ThreadCountLock := TCriticalSection.Create;

   Form2.M_Console.Lines.Add('Server hört auf IP: '+ NetAddrToStr(FServerAddress.sin_addr));
   Form2.M_Console.Lines.Add('Server-Port: '+ IntToStr(ntohs(FServerAddress.sin_port)));

   while fpListen(self.FServerSocket, 10) = 0 do
   begin
        ClientAddrLen := SizeOf(ClientAddress);
        Form2.M_Console.Lines.Add('Server wartet auf Clients...');
        ClientSocket := fpAccept(self.FServerSocket, @ClientAddress, @ClientAddrLen);
        if ClientSocket = -1 then
        begin
             Form2.M_Console.Lines.Add('Fehler beim Akzeptieren der Verbindung');
        end
        else
        begin
             Form2.M_Console.Lines.Add(' ');
             Form2.M_Console.Lines.Add('Verbindung von '+ NetAddrToStr(ClientAddress.sin_addr)+ ' akzeptiert.');

             HandleClientThread:= THandleClientThread.Create(false,ClientSocket,ClientAddress);

             Form2.M_Console.Lines.Add('Aktive Verbindungen: '+IntToStr(ThreadCount+1));
        end;
   end;
   Form2.M_Console.Lines.Add('Fehler beim lauschen des Servers: '+ SysErrorMessage(SocketError));

end;

procedure THandleClientThread.Execute;
var
    connected: boolean;
    BytesRead: ssize_t; //<------- LongInt
    msg_length: integer;
begin
  try
    //Enter critical zone
    ThreadCountLock.Enter;
    try
      //Inc(ThreadCount)
      Inc(ThreadCount);
      finally
        //leave critical zone
        ThreadCountLock.Leave;
      end;
    //Anweisung/Arbeit
    Form2.M_Console.Lines.Add('Client: '+NetAddrToStr(self.FclAddr.sin_addr)+' ist verbunden');
    connected:=true;
    while connected do
    begin
      Form2.M_Console.Lines.Add('Server wartet auf Message...');
      BytesRead:= fpRecv(self.FclSock, @self.FBuffer, HEADER, 0);//<------ Länge der kommenden Nachricht empfangen
      if not (BytesRead = 0) or not (BytesRead = -1) then
      begin
           //Move(self.FBuffer, msg_length, HEADER); //<---------  Länge der kommenden Nachricht in msg_length (integer) speichern
           msg_length:= UNINITIALIZED_INT;
           Move(self.FBuffer, msg_length, sizeOf(self.FBuffer));                                                               //Violation Access

           BytesRead:= fpRecv(self.FclSock, @self.FBuffer, msg_length, 0); //<-------- wirkliche Nachricht empfanegen          // Violation Access  ??
           if BytesRead = -1 then
           begin
                Form2.M_Console.Lines.Add('Fehler beim Empfangen der Nachricht: '+ SysErrorMessage(SocketError));
           end;
           SetString(self.FReceivedMessage, PAnsiChar(@self.FBuffer), BytesRead); //<------- wirkliche Nachricht in String umwandeln und in FReceivedMessage speichern
      end;

      Form2.M_Console.Lines.Add('Empfangene Nachricht: '+ self.FReceivedMessage + ' von ' + NetAddrToStr(self.FclAddr.sin_addr));

      if self.FReceivedMessage = DISCONNECT_MESSAGE then
      begin
           connected:= false;
      end;
    end;
    CloseSocket(self.FclSock);

  finally
    //Enter critical zone
    ThreadCountLock.Enter;
    try
      //Dec(ThreadCount)
      Dec(ThreadCount);
    finally
      //leave critical zone
      ThreadCountLock.Leave;
    end;
  end;
end;
procedure TClientThread.sendMsg;
var
    msgInBytes, sendLength: TBytes;
    length_of_Data : SizeInt; //<----LongInt / Int64
    BytesSent: ssize_t;  //<------- LongInt
begin
  try

  //DataToSend:= TEncoding.UTF8.GetBytes(msg);
  //Form2.M_Console.Lines.Add('2');
  //length_of_Data:= length(DataToSend);
  //Form2.M_Console.Lines.Add('3');
  //Move(length_of_Data, sendLength, SizeOF(length_of_Data));
  ////Form2.M_Console.Lines.Add(TEncoding.UTF8.GetString(sendLength));
  //Form2.M_Console.Lines.Add('4');
  ////sendLength:= TEncoding.UTF8.GetBytes();
  //SetLength(sendLength, HEADER);        //<---fehler
  //Form2.M_Console.Lines.Add('5');

  //msgInBytes:= TBytes(msg);
  //length_of_Data:= TBytes(length(msgInBytes));
  //SetLength(length_of_Data, HEADER);
  //SetString(sendLength, PAnsiChar(@length_of_Data[0]), Length(length_of_Data));
  //sendLength:= IntToStr(length_of_Data);

  //msgInBytes:= TBytes(msg);
  length_of_Data:= length(Fmsg);
  sendLength:= TBytes(IntToStr(length_of_Data));
  SetLength(sendLength, HEADER);

  finally

  //-------Die Größe der Nachricht senden---------//

  //BytesSent := fpSend(clSock, PChar(sendLength), Length(sendLength), 0);
  BytesSent := fpSend(self.FClientSocket, @sendLength, Length(sendLength), 0);
  if BytesSent = -1 then
  begin
    Form2.M_Console.Lines.Add('Fehler beim Senden der Daten: '+ SysErrorMessage(SocketError));
  end
  else
  begin
    //SetString(printedLength, PAnsiChar(@sendLength[0]), Length(sendLength));
    Form2.M_Console.Lines.Add('Erfolgreich: "'+ TEncoding.UTF8.GetString(sendLength) + '" als Bytes gesendet.');
  end;

  //------Die eigentliche Nachricht senden----------//

  BytesSent := fpSend(self.FClientSocket, PChar(Fmsg), Length(Fmsg), 0);
  if BytesSent = -1 then
  begin
    Form2.M_Console.Lines.Add('Fehler beim Senden der Daten: '+ SysErrorMessage(SocketError));
  end
  else
  begin
    Form2.M_Console.Lines.Add('Erfolgreich: "'+ Fmsg + '" als Bytes gesendet.');
  end;

  end;
end;

procedure TClientThread.Execute;
begin
     //----------Connection---------//
     if fpConnect(self.FClientSocket, @self.FConnectAddr, SizeOf(self.FConnectAddr)) = -1 then
     begin
          Form2.M_Console.Lines.Add('Fehler beim Verbinden mit dem Server: '+ SysErrorMessage(SocketError));
          CloseSocket(self.FClientSocket);
     end
     else
     begin
       Form2.M_Console.Lines.Add('Mit Server ' +NetAddrToStr(self.FConnectAddr.sin_addr)+ ' verbunden');
     end;

     //----------Send Messages------------//
     self.Fmsg:='Test';
     try
        Synchronize(@sendMsg);
     except
           on E: Exception do
           ShowMessage('Fehler aufgetreten: ' + E.Message);
     end;
end;

procedure playerMode(snakes_lngth : integer);
begin
     //////////////////////////////////////
     Server:= TServerThread.Create(false); //<-------------- create a server and starts the Thread direktly (cause 'false')
     server_on:=true;
     //////////////////////////////////////
     F_Window.Btn_2player.Visible:=false;
     F_Window.Btn_3player.Visible:=false;
     F_Window.Btn_4player.Visible:=false;
     setLength(snakes,snakes_lngth);
     StartGame;
end;

procedure TF_Window.Btn_singleplayerClick(Sender: TObject);
begin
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
               Form2.Show;
               Form2.Visible:=true;

               Client:=TClientThread.Create(false,ip,port);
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

procedure TF_Window.Btn_closeClick(Sender: TObject);
begin
  close;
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
begin
    Btn_singleplayer.Visible:=true;
    Btn_multiplayer.Visible:=true;
    server_on:=false;
end;
procedure TF_Window.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin

end;
end.

