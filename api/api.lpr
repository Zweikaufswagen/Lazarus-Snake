program api;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Classes, SysUtils, fphttpapp, httpdefs, httproute, fpjson, jsonparser;

var
  direction: TJSONObject;
  direction_get_value: boolean;

procedure catchallEndpoint(aReq:TRequest; aRes:TResponse);
begin
     aRes.Content:='This Endpoint ist not available';
     aRes.Code:=404;
     aRes.ContentType:='text/plain';
     aRes.ContentLength:=Length(aRes.Content);
     aRes.SendContent;
end;

procedure direction_postEndpoint(aReq:TRequest; aRes:TResponse);
var
  jObj: TJSONObject;
begin
     if aReq.Method = 'POST' then
        begin
             jObj:=GetJSON(aReq.Content) as TJSONObject;
             try
                aRes.Content:=jObj.AsJSON;
                aRes.ContentType:='application/json';
                aRes.SendContent;
                direction:=jObj;
                direction_get_value:=true;
             finally
               jObj.Free;
             end;
        end;
end;

procedure direction_getEndpoint(aReq:TRequest; aRes:TResponse);
var
  jObj: TJSONObject;
begin
     if aReq.Method = 'GET' then
        begin
             if direction_get_value then
                begin
                     jObj:=direction;
                     try
                        aRes.Content:=jObj.AsJSON;
                        aRes.ContentType:='application/json';
                        aRes.SendContent;
                     finally
                            jObj.Free;
                     end;
                end
             else
             begin
                  jObj:=TJSONObject.Create;
                  try
                     jObj.Add('direction', TJSONArray.Create);
                     jObj.Arrays['direction'].Add('none');
                     jObj.Arrays['direction'].Add('none');
                     jObj.Arrays['direction'].Add('none');
                     jObj.Arrays['direction'].Add('none');
                     aRes.Content:=jObj.AsJSON;
                     aRes.ContentType:='application/json';
                     aRes.SendContent;
                  finally
                         jObj.Free;
                  end;
             end;
        end;
end;

begin
     //direction:=TJSONObject.Create;
     direction_get_value:= false;
     Application.Port:=5000;
     HTTPRouter.RegisterRoute('/post-direction', rmPost,@direction_postEndpoint);
     HTTPRouter.RegisterRoute('/get-direction',rmGet,@direction_getEndpoint);
     HTTPRouter.RegisterRoute('/catchall',rmAll,@catchallEndpoint, true);
     Application.Threaded:=true;
     Application.Initialize;
     Writeln('Server is ready at localhost:' + IntToStr(Application.Port));
     Application.Run;
end.

