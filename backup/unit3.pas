unit Unit3;

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls;

type

  { TForm2 }

  TForm2 = class(TForm)
    M_Console: TMemo;
    procedure FormCreate(Sender: TObject);
    function log(const aMessage: string): Boolean;
  private

  public

  end;

var
  Form2: TForm2;

implementation
uses
  Unit1;

{$R *.lfm}

{ TForm2 }

procedure TForm2.FormCreate(Sender: TObject);
begin
  M_Console.Left:=0;
  M_console.Top:=0;
  M_Console.Width:=Form2.Width;
  M_Console.Height:=Form2.Height;
  M_Console.Lines.Delete(0);
end;

function TForm2.log(const aMessage: string): Boolean;
var
  LogFile: TextFile;
  LogFileName: string;
begin
  Result := False;

  // Bestimmt den Pfad der Log-Datei (im Verzeichnis der ausführbaren Datei)
  LogFileName := ExtractFilePath(ParamStr(0)) + 'snake.log';

  try
    AssignFile(LogFile, LogFileName);

    // Prüfen, ob die Datei schon existiert
    if FileExists(LogFileName) then
      Append(LogFile)   // Datei existiert: Öffnen und am Ende anfügen
    else
      Rewrite(LogFile); // Datei existiert nicht: Neu erstellen

    // Schreibt den Text in eine neue Zeile (Writeln macht automatisch einen Zeilenumbruch)
    // Optional: Zeitstempel hinzufügen
    Writeln(LogFile, DateTimeToStr(Now) + ' - ' + aMessage);

    CloseFile(LogFile);
    Result := True; // Erfolgreich geschrieben
  except
    // Wenn ein Fehler auftritt (z.B. Datei ist schreibgeschützt oder gesperrt),
    // wird die Exception abgefangen und die Funktion gibt False zurück.
    on E: Exception do
    begin
      Result := False;
      // Optional: ShowMessage('Fehler beim Schreiben ins Log: ' + E.Message);
    end;
  end;
end;
end.

