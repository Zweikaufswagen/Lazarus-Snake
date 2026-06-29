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
end.

