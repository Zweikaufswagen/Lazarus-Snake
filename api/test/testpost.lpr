program testpost;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  classes, sysutils, fpjson, jsonparser, fphttpclient;

const url = 'http://localhost:5000/posts';
var
  postJson: TJSONObject;
  responseData: String;

begin
     postJson := TJSONObject.Create;
     postJson.Add('title', 'FPC is fun');
     postJson.Add('body', 'It is so much fun');
     postJson.Add('friends', TJSONArray.Create(['Bob', 'Anne']));
     postJson.Add('userId', 1);
     With TFPHttpClient.Create(Nil) do
     try
        AddHeader('Content-Type', 'application/json');
        RequestBody := TStringStream.Create(postJson.AsJSON);
        responseData := Post(url);
     finally
            Free;
     end;
     WriteLn('Test works...');
     WriteLn(responseData);
end.

