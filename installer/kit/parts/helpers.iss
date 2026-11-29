[Code]
// TurboClad Installer Kit · © 2026 DutchRetroAddict
// parts\helpers.iss: small helpers for any product's [Code].
//   KitParam('DIR') = the value of /DIR=... on the command line, or ''; KitHasParam('PORTABLE') for /PORTABLE
//   KitCompareVer(A, B) = 1 when A is newer, -1 when older, 0 when the same (0.0.1-a.9 style)
//   KitReadHKLM(Key, Name, V) = a value from the machine's registry, 64-bit view first
//   KitLabel(Page, X, Y, W, H, Text) and KitRadio(Page, Y, Text): a wrapped label or a radio button on a page
{ /NAME=value from the command line, or '' }
function KitParam(Name: String): String;
var
  i: Integer;
  p: String;
begin
  Result := '';
  for i := 1 to ParamCount do
  begin
    p := ParamStr(i);
    if CompareText(Copy(p, 1, Length(Name) + 2), '/' + Name + '=') = 0 then
      Result := Copy(p, Length(Name) + 3, MaxInt);
  end;
end;

function KitHasParam(Name: String): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do
    if CompareText(ParamStr(i), '/' + Name) = 0 then Result := True;
end;

{ one part of a version: the number up to the next dot }
function KitNextNum(var S: String): Integer;
var
  d: Integer;
begin
  d := Pos('.', S);
  if d = 0 then
  begin
    Result := StrToIntDef(S, 0);
    S := '';
  end else begin
    Result := StrToIntDef(Copy(S, 1, d - 1), 0);
    S := Copy(S, d + 1, MaxInt);
  end;
end;

{ the rank of a pre-release: a.N < b.N < rc.N < the release itself }
function KitPreRank(P: String): Integer;
begin
  if P = '' then Result := 4
  else if Copy(P, 1, 2) = 'rc' then Result := 3
  else if Copy(P, 1, 1) = 'b' then Result := 2
  else Result := 1;
end;

{ 1 when A is newer than B, -1 when older, 0 when the same (0.0.1-a.9 style) }
function KitCompareVer(A, B: String): Integer;
var
  ca, cb, pa, pb: String;
  i, x, y: Integer;
begin
  Result := 0;
  ca := A; pa := '';
  if Pos('-', A) > 0 then begin ca := Copy(A, 1, Pos('-', A) - 1); pa := Copy(A, Pos('-', A) + 1, MaxInt); end;
  cb := B; pb := '';
  if Pos('-', B) > 0 then begin cb := Copy(B, 1, Pos('-', B) - 1); pb := Copy(B, Pos('-', B) + 1, MaxInt); end;
  for i := 1 to 3 do
  begin
    x := KitNextNum(ca);
    y := KitNextNum(cb);
    if x > y then begin Result := 1; exit; end;
    if x < y then begin Result := -1; exit; end;
  end;
  x := KitPreRank(pa);
  y := KitPreRank(pb);
  if x > y then begin Result := 1; exit; end;
  if x < y then begin Result := -1; exit; end;
  if Pos('.', pa) > 0 then pa := Copy(pa, Pos('.', pa) + 1, MaxInt) else pa := '0';
  if Pos('.', pb) > 0 then pb := Copy(pb, Pos('.', pb) + 1, MaxInt) else pb := '0';
  x := StrToIntDef(pa, 0);
  y := StrToIntDef(pb, 0);
  if x > y then Result := 1 else if x < y then Result := -1;
end;

{ a value from the machine's registry, in the 64-bit view first }
function KitReadHKLM(Key, Name: String; var V: String): Boolean;
begin
  Result := False;
  if IsWin64 then Result := RegQueryStringValue(HKLM64, Key, Name, V);
  if not Result then Result := RegQueryStringValue(HKLM32, Key, Name, V);
end;

{ a label on a custom page, wrapped to the page's width }
function KitLabel(Page: TWizardPage; X, Y, W, H: Integer; S: String): TNewStaticText;
begin
  Result := TNewStaticText.Create(Page);
  Result.Parent := Page.Surface;
  Result.Left := ScaleX(X);
  Result.Top := ScaleY(Y);
  if W > 0 then Result.Width := ScaleX(W) else Result.Width := Page.SurfaceWidth - ScaleX(X);
  Result.Height := ScaleY(H);
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.Caption := S;
end;

function KitRadio(Page: TWizardPage; Y: Integer; S: String): TNewRadioButton;
begin
  Result := TNewRadioButton.Create(Page);
  Result.Parent := Page.Surface;
  Result.Left := 0;
  Result.Top := ScaleY(Y);
  Result.Width := Page.SurfaceWidth;
  Result.Height := ScaleY(17);
  Result.Caption := S;
end;

