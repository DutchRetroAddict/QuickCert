; TurboClad Installer Kit · © 2026 DutchRetroAddict
; look\look-code.iss: the TurboClad look, the [Code] part. In your [Code]:
;   InitializeWizard:  make your own pages first, then call KitLookInit
;   CurPageChanged:    set your captions first, then call KitLookPageChanged at the end
; Also here, for your own pages: KitTip (the house tip box) and KitBand (a coloured block).
; Colours as on the canvas "TurboClad installer: looks", page "TurboClad Dark + tri-colour strip".

[Code]
var
  KitStrip, KitHeadBand, KitHeadLine, KitFootBand: TBitmapImage;
  { the Back, Next and Cancel buttons as pictures: one picture per button and per state }
  KitBtnImg: array[0..2] of TBitmapImage;
  KitBtnKey: array[0..2] of String;
  KitBtnTimer: UINT_PTR;
  KitFootTop: Integer;   { the button bar's top line }

{ a filled rectangle as a picture: the Dark style repaints panels in its own grey, pictures it leaves alone }
function KitBand(Parent: TWinControl; L, T, W, H: Integer; Fill, Line: Integer; LineAtTop: Boolean): TBitmapImage;
begin
  Result := TBitmapImage.Create(WizardForm);
  Result.Parent := Parent;
  Result.SetBounds(L, T, W, H);
  Result.Bitmap.Width := W;
  Result.Bitmap.Height := H;
  with Result.Bitmap.Canvas do
  begin
    Brush.Color := Fill;
    Pen.Color := Fill;
    Rectangle(0, 0, W, H);
    if Line >= 0 then
    begin
      Pen.Color := Line;
      if LineAtTop then begin MoveTo(0, 0); LineTo(W, 0); end
      else begin MoveTo(0, H - 1); LineTo(W, H - 1); end;
    end;
  end;
end;

{ the house tip box: dark, a red edge on the left, "Tip" in light red, then the text }
procedure KitTip(Page: TWizardPage; X, Y, W, H: Integer; S: String);
var
  Box: TBitmapImage;
  T: TNewStaticText;
  tw: Integer;
begin
  Box := KitBand(Page.Surface, X, Y, W, H, $160C07, -1, False);     { #070c16 }
  with Box.Bitmap.Canvas do
  begin
    Brush.Color := $3D4AFF; Pen.Color := $3D4AFF;                { #ff4a3d }
    Rectangle(0, 0, ScaleX(4), H);
    Brush.Style := bsClear;
    Font.Name := WizardForm.Font.Name;
    Font.Size := WizardForm.Font.Size;
    Font.Style := [fsBold];
    Font.Color := $5E6BFF;                                       { #ff6b5e }
    TextOut(ScaleX(12), ScaleY(7), 'Tip');
    tw := TextWidth('Tip');
  end;
  T := TNewStaticText.Create(Page);
  T.Parent := Page.Surface;
  T.Left := X + ScaleX(12) + tw + ScaleX(6);
  T.Top := Y + ScaleY(7);
  T.Width := X + W - T.Left - ScaleX(10);
  T.Height := H - ScaleY(12);
  T.AutoSize := False;
  T.WordWrap := True;
  T.Caption := S;
  T.BringToFront;
end;

{ the page description in the canvas grey, painted on the header band (the style ignores label colours) }
procedure KitPaintHead;
var
  L: TNewStaticText;
  W: TStringList;
  s, line, wd: String;
  i, y, lh: Integer;
begin
  if KitHeadBand = nil then exit;
  L := WizardForm.PageDescriptionLabel;
  L.Visible := False;
  with KitHeadBand.Bitmap.Canvas do
  begin
    Brush.Style := bsSolid;
    Brush.Color := $2A170E; Pen.Color := $2A170E;                { #0e172a }
    Rectangle(0, 0, KitHeadBand.Bitmap.Width, KitHeadBand.Bitmap.Height);
    Brush.Style := bsClear;
    Font.Name := L.Font.Name;
    Font.Size := L.Font.Size;
    Font.Style := [];
    Font.Color := $B8A394;                                       { #94a3b8 }
    lh := TextHeight('Ag');
    W := TStringList.Create;
    try
      s := L.Caption + ' ';
      line := '';
      while Length(s) > 0 do
      begin
        i := Pos(' ', s);
        wd := Copy(s, 1, i - 1);
        Delete(s, 1, i);
        if (line <> '') and (TextWidth(line + ' ' + wd) > L.Width) then
        begin
          W.Add(line);
          line := wd;
        end
        else if line = '' then line := wd
        else line := line + ' ' + wd;
      end;
      if line <> '' then W.Add(line);
      y := L.Top;
      for i := 0 to W.Count - 1 do
      begin
        TextOut(L.Left, y, W.Strings[i]);
        y := y + lh;
      end;
    finally
      W.Free;
    end;
  end;
  KitHeadBand.Invalidate;
end;

{ ---- the buttons as pictures (as on the canvas): Inno's own Back, Next and Cancel move out of sight and
  keep doing the work (Enter, Esc, captions, enabled); a picture for each sits in their place and gets
  a new picture when the mouse is over it. Next is red, Back and Cancel navy; each has its own normal,
  hover and greyed picture. }
type
  TKitPoint = record X, Y: Longint; end;
function KitGetCursorPos(var P: TKitPoint): BOOL; external 'GetCursorPos@user32.dll stdcall';
function KitScreenToClient(Wnd: HWND; var P: TKitPoint): BOOL; external 'ScreenToClient@user32.dll stdcall';
function KitSetTimer(Wnd: HWND; ID: UINT_PTR; Elapse: UINT; Func: NativeInt): UINT_PTR; external 'SetTimer@user32.dll stdcall';

function KitRealBtn(i: Integer): TNewButton;
begin
  case i of
    0: Result := WizardForm.BackButton;
    1: Result := WizardForm.NextButton;
  else
    Result := WizardForm.CancelButton;
  end;
end;

{ a corner pixel: Co sixteenths inside the button, Ci of those inside its border; the rest is the bar }
function KitMix3(Bk, Edge, Fill: Integer; Co, Ci: Integer): Integer;
var
  sh, v: Integer;
begin
  Result := 0;
  for sh := 0 to 2 do
  begin
    v := ((Bk shr (sh * 8)) and $FF) * (16 - Co) + ((Edge shr (sh * 8)) and $FF) * (Co - Ci) + ((Fill shr (sh * 8)) and $FF) * Ci;
    Result := Result or (((v + 8) div 16) shl (sh * 8));
  end;
end;

procedure KitDrawBtn(Img: TBitmapImage; Cap: String; Primary, Hot, Off: Boolean);
var
  W, H, R, x, y, sx, sy, co, ci: Integer;
  px, py, d: Extended;
  Fill, Edge, Txt, Bk, c: Integer;
begin
  Bk := $2A170E;                                                 { the button bar, #0e172a }
  if Primary then
  begin
    if Off then begin Fill := $30358A; Edge := Fill; Txt := $AEB4E7; end          { #8a3530 }
    else if Hot then begin Fill := $5F6BFF; Edge := Fill; Txt := $FFFFFF; end     { #ff6b5f }
    else begin Fill := $3D4AFF; Edge := Fill; Txt := $FFFFFF; end;                { #ff4a3d }
  end else
  begin
    if Off then begin Fill := $2A170E; Edge := $4D3022; Txt := $8B7464; end      { #0e172a, #22304d, #64748b }
    else if Hot then begin Fill := $40271A; Edge := $704D3B; Txt := $FFFFFF; end  { #1a2740, #3b4d70 }
    else begin Fill := $2C1A11; Edge := $583A2B; Txt := $F0E8E2; end;             { #111a2c, #2b3a58, #e2e8f0 }
  end;
  W := Img.Width; H := Img.Height; R := ScaleX(4);
  Img.Bitmap.Width := W;
  Img.Bitmap.Height := H;
  with Img.Bitmap.Canvas do
  begin
    Brush.Style := bsSolid;
    Brush.Color := Edge; Pen.Color := Edge;
    Rectangle(0, 0, W, H);
    Brush.Color := Fill; Pen.Color := Fill;
    Rectangle(1, 1, W - 1, H - 1);
    { the rounded corners, smoothed: 4x4 samples per pixel }
    for y := 0 to R - 1 do
      for x := 0 to R - 1 do
      begin
        co := 0; ci := 0;
        for sy := 0 to 3 do
          for sx := 0 to 3 do
          begin
            px := x + (sx + 0.5) / 4; py := y + (sy + 0.5) / 4;
            d := (px - R) * (px - R) + (py - R) * (py - R);
            if d <= R * R then co := co + 1;
            if (px >= 1) and (py >= 1) and (d <= (R - 1) * (R - 1)) then ci := ci + 1;
          end;
        c := KitMix3(Bk, Edge, Fill, co, ci);
        Pixels[x, y] := c;
        Pixels[W - 1 - x, y] := c;
        Pixels[x, H - 1 - y] := c;
        Pixels[W - 1 - x, H - 1 - y] := c;
      end;
    StringChangeEx(Cap, '&', '', True);
    Brush.Style := bsClear;
    Font.Name := WizardForm.NextButton.Font.Name;
    Font.Size := WizardForm.NextButton.Font.Size;
    Font.Style := [];
    Font.Color := Txt;
    TextOut((W - TextWidth(Cap)) div 2, (H - TextHeight(Cap)) div 2, Cap);
  end;
  Img.Invalidate;
end;

{ every 30 ms: follow Inno's buttons and the mouse, and swap a picture only when its state changed }
procedure KitSyncButtons;
var
  i: Integer;
  B: TNewButton;
  P: TKitPoint;
  hot: Boolean;
  key: String;
begin
  if (WizardForm = nil) or (KitBtnImg[0] = nil) then exit;
  KitGetCursorPos(P);
  KitScreenToClient(WizardForm.Handle, P);
  for i := 0 to 2 do
  begin
    B := KitRealBtn(i);
    KitBtnImg[i].Visible := B.Visible;
    if not B.Visible then continue;
    hot := B.Enabled and (P.X >= KitBtnImg[i].Left) and (P.X < KitBtnImg[i].Left + KitBtnImg[i].Width)
      and (P.Y >= KitBtnImg[i].Top) and (P.Y < KitBtnImg[i].Top + KitBtnImg[i].Height);
    key := B.Caption + '|' + IntToStr(Ord(hot)) + IntToStr(Ord(B.Enabled));
    if key <> KitBtnKey[i] then
    begin
      KitBtnKey[i] := key;
      KitDrawBtn(KitBtnImg[i], B.Caption, i = 1, hot, not B.Enabled);
    end;
  end;
end;

procedure KitBtnTick(Wnd: HWND; Msg: UINT; ID: UINT_PTR; Time: DWORD);
begin
  try
    KitSyncButtons;
  except
  end;
end;

procedure KitBtnClick(Sender: TObject);
var
  i: Integer;
  B: TNewButton;
begin
  for i := 0 to 2 do
    if Sender = KitBtnImg[i] then
    begin
      B := KitRealBtn(i);
      if B.Visible and B.Enabled then B.OnClick(B);
    end;
end;

procedure KitMakeButtons;
var
  i, R, CY, W, H, G, X: Integer;
  B: TNewButton;
begin
  try
    { as on the canvas: Back, Cancel, Next from left to right, ending where Inno's last button ends }
    B := WizardForm.CancelButton;
    R := B.Left + B.Width;
    { 88 x 32 on the canvas, 14 apart; the canvas window is the wizard at 10 pt, where Inno's units are
      8/7 wide and 17/15 high. 16 px of bar above the buttons, and 16 below them: 11 of bar plus the
      5 of the window's frame }
    W := ScaleX(77); H := ScaleY(28); G := ScaleX(12);
    CY := KitFootTop + 1 + ScaleY(14) + H div 2;
    for i := 0 to 2 do
    begin
      B := KitRealBtn(i);
      KitBtnImg[i] := TBitmapImage.Create(WizardForm);
      KitBtnImg[i].Parent := WizardForm;
      case i of
        1: X := R - W;                       { Next }
        2: X := R - 2 * W - G;               { Cancel }
      else
        X := R - 3 * W - 2 * G;              { Back }
      end;
      KitBtnImg[i].SetBounds(X, CY - H div 2, W, H);
      KitBtnImg[i].Cursor := crHand;
      KitBtnImg[i].OnClick := @KitBtnClick;
      KitBtnImg[i].BringToFront;
      { Inno's button stays (keys, captions, enabled), out of sight }
      B.Top := WizardForm.ClientHeight + ScaleY(100);
    end;
    KitSyncButtons;
    { the timer belongs to the wizard window, so it ends with it }
    KitBtnTimer := KitSetTimer(WizardForm.Handle, 1, 30, CreateCallback(@KitBtnTick));
  except
    Log('The picture buttons could not be made: ' + GetExceptionMessage);
  end;
end;

{ the header band and the button bar }
procedure KitDressWizard;
var
  F: TWizardForm;
begin
  F := WizardForm;
  try
    KitHeadBand := KitBand(F.MainPanel, 0, 0, F.MainPanel.Width, F.MainPanel.Height - 1, $2A170E, -1, False);   { #0e172a }
    KitHeadBand.SendToBack;
    { the line under the header runs the full width, under the shield too }
    KitHeadLine := KitBand(F.MainPanel, 0, F.MainPanel.Height - 1, F.MainPanel.Width, 1, $4D3022, -1, False);   { #22304d }
    KitHeadLine.BringToFront;
    F.WizardSmallBitmapImage.BackColor := $2A170E;
    { the bar's top line sits so the buttons get as much room above as below; the pages end there }
    KitFootTop := F.ClientHeight - ScaleY(10) - ScaleY(28) - ScaleY(14) - 1;
    F.OuterNotebook.Height := F.OuterNotebook.Height - (F.Bevel.Top - KitFootTop);
    KitFootBand := KitBand(F, 0, KitFootTop, F.ClientWidth, F.ClientHeight - KitFootTop, $2A170E, $4D3022, True); { #0e172a, line #22304d }
    KitFootBand.SendToBack;
    { the description lines up with the title, in the softer grey }
    F.PageDescriptionLabel.Left := F.PageNameLabel.Left;
    F.PageDescriptionLabel.Width := F.WizardSmallBitmapImage.Left - F.PageDescriptionLabel.Left - ScaleX(8);
    KitMakeButtons;
  except
    Log('The look could not be applied in full: ' + GetExceptionMessage);
  end;
end;

{ the tri-colour strip under the page title, in the size that fits the screen's scaling }
{ the header as on the canvas: taller, with the title, the strip and the description spaced out and
  the shield centred }
procedure KitGrowHeader;
var
  d: Integer;
begin
  with WizardForm do
  begin
    d := ScaleY(15);
    MainPanel.Height := MainPanel.Height + d;
    Bevel1.Top := Bevel1.Top + d;
    InnerNotebook.Top := InnerNotebook.Top + d;
    InnerNotebook.Height := InnerNotebook.Height - d;
    PageNameLabel.Top := ScaleY(12);
    PageDescriptionLabel.Top := PageNameLabel.Top + PageNameLabel.Height + ScaleY(6);
    WizardSmallBitmapImage.Top := (MainPanel.Height - WizardSmallBitmapImage.Height) div 2;
  end;
end;

procedure KitAddStrip;
var
  f: String;
begin
  if ScaleX(100) >= 175 then f := 'strip-200.bmp'
  else if ScaleX(100) >= 125 then f := 'strip-150.bmp'
  else f := 'strip-100.bmp';
  try
    ExtractTemporaryFile(f);
    KitStrip := TBitmapImage.Create(WizardForm);
    KitStrip.Parent := WizardForm.MainPanel;
    KitStrip.Bitmap.AlphaFormat := afDefined;
    KitStrip.Bitmap.LoadFromFile(ExpandConstant('{tmp}\') + f);
    KitStrip.AutoSize := True;
    KitStrip.Left := WizardForm.PageNameLabel.Left;
    KitStrip.Top := WizardForm.PageDescriptionLabel.Top;
    { the description moves down to make room }
    WizardForm.PageDescriptionLabel.Top := KitStrip.Top + KitStrip.Height + ScaleY(6);
  except
    Log('The tri-colour strip could not be shown: ' + GetExceptionMessage);
  end;
end;


{ the whole look: the header, the strip, the bands and the picture buttons }
procedure KitLookInit;
begin
  KitGrowHeader;
  KitAddStrip;
  KitDressWizard;
end;

{ every page: the buttons follow Inno's (captions, enabled), the description is painted again }
procedure KitLookPageChanged;
begin
  KitSyncButtons;
  KitPaintHead;
end;
