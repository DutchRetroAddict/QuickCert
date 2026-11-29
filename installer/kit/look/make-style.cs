// TurboClad Installer Kit · © 2026 DutchRetroAddict
// Makes the look's VCL style (look\gen\turboclad-dark.vsf) from Inno Setup's own dark style,
// "Windows11 Modern Dark", which is built into Inno Setup 7's SetupCustomStyle.e64. Every grey moves to
// the navy of TurboClad's Dark theme and every blue (focus, the default button) to the house red; the
// check boxes and radio buttons are drawn new: white when clear, red with a white tick or dot when set.
// So the buttons, check boxes, radio buttons, lists and fields look as on the canvas "TurboClad installer:
// looks", page "TurboClad Dark + tri-colour strip". make-style.ps1 compiles and runs this before ISCC
// (check-look.cmd does that); the style is made from the Inno Setup 7 on this PC.
// Plain C# 5, so Windows PowerShell's Add-Type compiles it.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Text.RegularExpressions;

public static class TurboCladStyle
{
    static byte[] raw;
    class Img { public int W, H, At; }
    static Dictionary<string, Img> images = new Dictionary<string, Img>();
    class Obj { public string Path; public Dictionary<string, object> Props = new Dictionary<string, object>(); }
    static List<Obj> objs = new List<Obj>();

    public static string Run(string src, string dst)
    {
        byte[] pe = File.ReadAllBytes(src);
        byte[] vsf = Resource(pe, "VCLSTYLE", "WINDOWSMODERNDARK");
        const string HEAD = "VCL_STYLE 2.0";
        if (Encoding.ASCII.GetString(vsf, 0, 13) != HEAD) throw new Exception("not a VCL style 2.0");
        raw = Inflate(vsf, 13);

        int i = IndexOf(raw, Encoding.ASCII.GetBytes("MasterStyle\r\n"), 0) + 13;
        int count = I32(i); i += 4;
        for (int k = 0; k < count; k++)
        {
            int L = I32(i); i += 4;
            string name = Encoding.Unicode.GetString(raw, i, L * 2); i += L * 2;
            Img im = new Img(); im.W = I32(i); im.H = I32(i + 4); i += 8; im.At = i;
            images[name] = im;
            for (int p = i; p < i + im.W * im.H * 4; p += 4)                 // premultiplied BGRA
            {
                int a = raw[p + 3]; if (a == 0) continue;
                int[] c = Recolour(Un(raw[p + 2], a), Un(raw[p + 1], a), Un(raw[p], a));
                raw[p] = (byte)Math.Round(c[2] * a / 255.0); raw[p + 1] = (byte)Math.Round(c[1] * a / 255.0); raw[p + 2] = (byte)Math.Round(c[0] * a / 255.0);
            }
            i += im.W * im.H * 4 + 2;
        }
        int objectsAt = i;
        ReadObjects(objectsAt + 4, I32(objectsAt), "");

        int cells = 0;
        Regex rx = new Regex("(CheckBox|RadioButton|ListBox)/(Unchecked|Checked|Mixed)");
        foreach (Obj o in objs)
        {
            Match m = rx.Match(o.Path); if (!m.Success) continue;
            bool radio = m.Groups[1].Value == "RadioButton";
            foreach (string mode in new string[] { "", "Hot", "Disabled" })
            {
                string pre = "Bitmap" + mode;
                object nm; if (!o.Props.TryGetValue(pre + ".Name", out nm) || !(nm is string) || !images.ContainsKey((string)nm)) continue;
                int L = Int(o.Props, pre + ".Left"), T = Int(o.Props, pre + ".Top"), R = Int(o.Props, pre + ".Right"), B = Int(o.Props, pre + ".Bottom");
                if (R <= L || B <= T) continue;
                Paint(images[(string)nm], L, T, R, B, Glyph(radio, m.Groups[2].Value, mode, R - L, B - T)); cells++;
            }
        }

        // the other push buttons (Browse, message boxes): navy with the canvas border, lighter on hover,
        // darker when pressed, never a coloured border. Back, Next and Cancel are pictures (look-code.iss)
        foreach (Obj o in objs)
        {
            if (o.Path != "Button/Face") continue;
            foreach (string mode in new string[] { "", "Hot", "Pressed", "Focused" })
            {
                string pre = "Bitmap" + mode;
                object nm; if (!o.Props.TryGetValue(pre + ".Name", out nm) || !(nm is string) || !images.ContainsKey((string)nm)) continue;
                int L = Int(o.Props, pre + ".Left"), T = Int(o.Props, pre + ".Top"), R = Int(o.Props, pre + ".Right"), B = Int(o.Props, pre + ".Bottom");
                if (R <= L || B <= T) continue;
                double w = R - L, h = B - T;
                Shape outer0 = RRect(0, 0, w, h, 3), inner = RRect(1, 1, w - 1, h - 1, 2);
                Shape outer = (x, y) => outer0(x, y) && !inner(x, y);
                Layer[] ls;
                if (mode == "Hot") ls = new[] { new Layer(outer, new[] { 59, 77, 112 }), new Layer(inner, new[] { 26, 39, 64 }) };
                else if (mode == "Pressed") ls = new[] { new Layer(outer, new[] { 43, 58, 88 }), new Layer(inner, new[] { 11, 18, 32 }) };
                else ls = new[] { new Layer(outer, new[] { 43, 58, 88 }), new Layer(inner, new[] { 17, 26, 44 }) };
                Paint(images[(string)nm], L, T, R, B, ls); cells++;
            }
        }

        // the style's own colour list ($00BBGGRR, same length, so nothing moves)
        string[,] set = {
            {"Window","#0b1220"},{"Panel","#0b1220"},{"PanelDisabled","#0b1220"},{"GenericBackground","#0b1220"},{"CategoryPanelGroup","#0b1220"},
            {"Border","#2b3a58"},{"ButtonNormal","#111a2c"},{"ButtonHot","#1a2740"},{"ButtonPressed","#0b1220"},{"ButtonFocused","#1a2740"},{"ButtonDisabled","#0e172a"},
            {"Edit","#0e172a"},{"EditDisabled","#0e172a"},{"ComboBox","#0e172a"},{"ComboBoxDisabled","#0e172a"},{"ListBox","#0e172a"},{"ListBoxDisabled","#0e172a"},
            {"ListView","#0e172a"},{"TreeView","#0e172a"},{"Grid","#0e172a"},{"HintGradientBase","#0e172a"},{"HintGradientEnd","#0e172a"},
            {"FocusEffect","#ff4a3d"},{"AlternatingRowBackground","#111a2c"},{"clBtnFace","#0b1220"},{"clWindow","#0e172a"},{"clHighlight","#ff4a3d"},
            {"clActiveBorder","#2b3a58"},{"clWindowFrame","#2b3a58"},{"clActiveCaption","#070c16"},{"clInactiveCaption","#070c16"},{"clMenu","#0b1220"},
            {"clInfoBk","#0e172a"},{"clBtnHighlight","#2b3a58"},{"clBtnShadow","#2b3a58"},{"cl3DDkShadow","#0b1220"},{"cl3DLight","#0b1220"} };
        int changed = 0;
        for (int k = 0; k < set.GetLength(0); k++)
        {
            string key = set[k, 0], col = set[k, 1];
            MemoryStream ms = new MemoryStream();
            ms.Write(BitConverter.GetBytes(key.Length), 0, 4); byte[] kb = Encoding.Unicode.GetBytes(key); ms.Write(kb, 0, kb.Length);
            ms.Write(new byte[] { 1, 0, 0, 0, (byte)':', 0, 9, 0, 0, 0 }, 0, 10);
            byte[] pat = ms.ToArray();
            int at = IndexOf(raw, pat, objectsAt); if (at < 0) continue;
            string hex = "$00" + col.Substring(5, 2).ToUpper() + col.Substring(3, 2).ToUpper() + col.Substring(1, 2).ToUpper();
            byte[] hb = Encoding.Unicode.GetBytes(hex); Array.Copy(hb, 0, raw, at + pat.Length, hb.Length); changed++;
        }
        // text: off-white as on the canvas, greyed text in the canvas grey
        Swap(objectsAt, ",255,255,255", ",226,232,240");
        Swap(objectsAt, ",128,128,128", ",100,116,139");

        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(dst)));
        using (FileStream fs = File.Create(dst))
        {
            byte[] h = Encoding.ASCII.GetBytes(HEAD); fs.Write(h, 0, h.Length);
            byte[] z = Deflate(raw); fs.Write(z, 0, z.Length);
        }
        return "  Style: " + Path.GetFileName(dst) + " (navy and red, " + changed + " colours, " + cells + " check and radio cells)";
    }

    public static void Main(string[] a) { Console.WriteLine(Run(a[0], a[1])); }

    // ---- bytes
    static int I32(int p) { return BitConverter.ToInt32(raw, p); }
    static int Un(int v, int a) { return Math.Min(255, (int)Math.Round(v * 255.0 / a)); }
    static int Int(Dictionary<string, object> d, string k) { object v; return d.TryGetValue(k, out v) && v is int ? (int)v : 0; }
    static int IndexOf(byte[] b, byte[] pat, int from)
    {
        for (int i = from; i <= b.Length - pat.Length; i++)
        {
            int j = 0; while (j < pat.Length && b[i + j] == pat[j]) j++;
            if (j == pat.Length) return i;
        }
        return -1;
    }
    static void Swap(int from, string a, string b)
    {
        byte[] pa = Encoding.Unicode.GetBytes(a), pb = Encoding.Unicode.GetBytes(b);
        for (int p = IndexOf(raw, pa, from); p >= 0; p = IndexOf(raw, pa, p + pa.Length)) Array.Copy(pb, 0, raw, p, pb.Length);
    }
    static byte[] Inflate(byte[] b, int at)
    {
        using (MemoryStream src = new MemoryStream(b, at + 2, b.Length - at - 2))          // past the zlib header
        using (DeflateStream ds = new DeflateStream(src, CompressionMode.Decompress))
        using (MemoryStream o = new MemoryStream()) { ds.CopyTo(o); return o.ToArray(); }
    }
    static byte[] Deflate(byte[] b)
    {
        MemoryStream o = new MemoryStream();
        o.WriteByte(0x78); o.WriteByte(0xDA);
        using (DeflateStream ds = new DeflateStream(o, CompressionMode.Compress, true)) ds.Write(b, 0, b.Length);
        uint s1 = 1, s2 = 0;
        foreach (byte x in b) { s1 = (s1 + x) % 65521; s2 = (s2 + s1) % 65521; }
        uint ad = (s2 << 16) | s1;
        o.WriteByte((byte)(ad >> 24)); o.WriteByte((byte)(ad >> 16)); o.WriteByte((byte)(ad >> 8)); o.WriteByte((byte)ad);
        return o.ToArray();
    }

    // ---- the resource out of the PE file
    static byte[] Resource(byte[] b, string type, string entry)
    {
        int pe = BitConverter.ToInt32(b, 0x3c), nsec = BitConverter.ToUInt16(b, pe + 6), optSize = BitConverter.ToUInt16(b, pe + 20);
        int opt = pe + 24, magic = BitConverter.ToUInt16(b, opt), dd = opt + (magic == 0x20b ? 112 : 96);
        int rsrcRva = BitConverter.ToInt32(b, dd + 16);
        int[][] secs = new int[nsec][];
        for (int i = 0; i < nsec; i++) { int s = opt + optSize + i * 40; secs[i] = new int[] { BitConverter.ToInt32(b, s + 12), BitConverter.ToInt32(b, s + 16), BitConverter.ToInt32(b, s + 20) }; }
        Func<int, int> off = rva => { foreach (int[] s in secs) if (rva >= s[0] && rva < s[0] + Math.Max(s[1], 1)) return rva - s[0] + s[2]; throw new Exception("rva"); };
        int bas = off(rsrcRva);
        foreach (object[] t in Dir(b, bas, 0))
            if (type.Equals(t[0]))
                foreach (object[] e in Dir(b, bas, (int)t[2]))
                    if (entry.Equals(e[0]))
                    {
                        object[] x = e; while ((bool)x[1]) x = Dir(b, bas, (int)x[2])[0];
                        int d = bas + (int)x[2], rva = BitConverter.ToInt32(b, d), size = BitConverter.ToInt32(b, d + 4);
                        byte[] r = new byte[size]; Array.Copy(b, off(rva), r, 0, size); return r;
                    }
        throw new Exception("no " + type + "/" + entry + " in SetupCustomStyle.e64");
    }
    static List<object[]> Dir(byte[] b, int bas, int d)
    {
        List<object[]> r = new List<object[]>();
        int n = BitConverter.ToUInt16(b, bas + d + 12) + BitConverter.ToUInt16(b, bas + d + 14);
        for (int i = 0; i < n; i++)
        {
            int e = bas + d + 16 + i * 8; uint id = BitConverter.ToUInt32(b, e), to = BitConverter.ToUInt32(b, e + 4);
            object name;
            if ((id & 0x80000000) != 0) { int o = bas + (int)(id & 0x7fffffff); name = Encoding.Unicode.GetString(b, o + 2, BitConverter.ToUInt16(b, o) * 2); }
            else name = (int)id;
            r.Add(new object[] { name, (to & 0x80000000) != 0, (int)(to & 0x7fffffff) });
        }
        return r;
    }

    // ---- the style's objects (Delphi binary form streams)
    static int pos;
    static void ReadObjects(int at, int n, string path)
    {
        int p = at;
        for (int k = 0; k < n; k++)
        {
            int L = I32(p); p += 4 + L * 2;
            int size = I32(p); p += 4;
            pos = p + 4; ReadForm(path);                                     // past 'TPF0'
            p += size;
        }
    }
    static string SS() { int n = raw[pos]; string s = Encoding.GetEncoding(28591).GetString(raw, pos + 1, n); pos += 1 + n; return s; }
    static object Value()
    {
        int t = raw[pos++]; int n;
        switch (t)
        {
            case 0: case 8: case 13: return false;
            case 9: return true;
            case 2: return (int)(sbyte)raw[pos++];
            case 3: pos += 2; return (int)BitConverter.ToInt16(raw, pos - 2);
            case 4: pos += 4; return BitConverter.ToInt32(raw, pos - 4);
            case 5: pos += 10; return 0;
            case 6: case 7: return SS();
            case 10: n = I32(pos); int at = pos + 4; pos += 4 + n; return new int[] { at };
            case 11: while (raw[pos] != 0) SS(); pos++; return 0;
            case 12: case 20: n = I32(pos); pos += 4 + n; return Encoding.UTF8.GetString(raw, pos - n, n);
            case 14: while (raw[pos] != 0) { pos++; while (raw[pos] != 0) { SS(); Value(); } pos++; } pos++; return 0;
            case 15: pos += 4; return 0;
            case 18: n = I32(pos); pos += 4 + 2 * n; return Encoding.Unicode.GetString(raw, pos - 2 * n, 2 * n);
            case 19: case 21: pos += 8; return 0;
        }
        throw new Exception("unknown value type " + t + " in the style");
    }
    static void ReadForm(string path)
    {
        if ((raw[pos] & 0xf0) == 0xf0) pos++;
        SS(); string name = SS();
        Obj o = new Obj(); o.Path = path == "" ? name : path + "/" + name;
        int[] objects = null;
        while (raw[pos] != 0) { string k = SS(); object v = Value(); o.Props[k] = v; if (k == "Objects") objects = v as int[]; }
        objs.Add(o);
        if (objects != null) { int save = pos; ReadObjects(objects[0] + 4, BitConverter.ToInt16(raw, objects[0]), o.Path); pos = save; }
    }

    // ---- colours: greys to navy (by brightness), blues and greens to the house reds
    static readonly int[][] NAVY = {
        new[]{0,4,7,13}, new[]{31,9,15,27}, new[]{43,11,18,32}, new[]{48,14,22,38}, new[]{55,17,26,44}, new[]{62,22,34,58},
        new[]{67,43,58,88}, new[]{86,47,64,98}, new[]{96,51,74,112}, new[]{133,100,116,139}, new[]{200,203,213,225}, new[]{255,255,255,255} };
    static int[] Navy(int v)
    {
        for (int i = 1; i < NAVY.Length; i++)
            if (v <= NAVY[i][0])
            {
                int[] a = NAVY[i - 1], b = NAVY[i]; double t = (v - a[0]) / (double)Math.Max(b[0] - a[0], 1);
                return new[] { (int)Math.Round(a[1] + (b[1] - a[1]) * t), (int)Math.Round(a[2] + (b[2] - a[2]) * t), (int)Math.Round(a[3] + (b[3] - a[3]) * t) };
            }
        return new[] { 255, 255, 255 };
    }
    static readonly int[] RED = { 255, 74, 61 };
    static int[] Recolour(int r, int g, int b)
    {
        if ((b - r > 40 && b >= g) || (g - r > 50 && g - b > 30)) return new[] { RED[0], RED[1], RED[2] };   // every accent: the canvas red
        if (r - g > 60 && r - b > 60) return new[] { r, g, b };                // the red close button stays
        return Navy((int)Math.Round(0.299 * r + 0.587 * g + 0.114 * b));
    }

    // ---- check boxes and radio buttons, drawn with 4x4 samples per pixel
    delegate bool Shape(double x, double y);
    class Layer { public Shape F; public int[] C; public double A; public Layer(Shape f, int[] c) { F = f; C = c; A = 1; } public Layer(Shape f, int[] c, double a) { F = f; C = c; A = a; } }
    static readonly int[] CRed = { 255, 74, 61 }, CRedHot = { 234, 58, 46 }, CWhite = { 255, 255, 255 }, CEdge = { 118, 118, 118 },
        CEdgeHot = { 79, 79, 79 }, COffFill = { 148, 163, 184 }, COffEdge = { 100, 116, 139 };
    static Shape RRect(double x0, double y0, double x1, double y1, double r)
    {
        return (x, y) => {
            if (x < x0 || x > x1 || y < y0 || y > y1) return false;
            double dx = Math.Max(Math.Max(x0 + r - x, 0), x - (x1 - r)), dy = Math.Max(Math.Max(y0 + r - y, 0), y - (y1 - r));
            return dx * dx + dy * dy <= r * r; };
    }
    static Shape Disc(double cx, double cy, double r) { return (x, y) => (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r; }
    static Shape Seg(double ax, double ay, double bx, double by, double w)
    {
        return (x, y) => {
            double vx = bx - ax, vy = by - ay, t = Math.Max(0, Math.Min(1, ((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy)));
            double dx = x - ax - t * vx, dy = y - ay - t * vy; return dx * dx + dy * dy <= w * w / 4; };
    }
    static Layer[] Glyph(bool radio, string state, string mode, int w, int h)
    {
        double k = Math.Min(w, h) / 15.0, s = 13 * k, x0 = (w - s) / 2, y0 = (h - s) / 2, x1 = x0 + s, y1 = y0 + s;
        bool off = mode == "Disabled", hot = mode == "Hot";
        int[] fill = off ? COffFill : hot ? CRedHot : CRed, edge = off ? COffEdge : hot ? CEdgeHot : CEdge;
        if (radio)
        {
            double cx = w / 2.0, cy = h / 2.0, r = s / 2;
            if (state == "Unchecked") return new[] { new Layer(Disc(cx, cy, r), edge), new Layer(Disc(cx, cy, r - k), off ? COffFill : CWhite) };
            return new[] { new Layer(Disc(cx, cy, r), fill), new Layer(Disc(cx, cy, r - 2 * k), CWhite), new Layer(Disc(cx, cy, r - 3.5 * k), fill) };
        }
        Shape box = RRect(x0, y0, x1, y1, 2 * k);
        if (state == "Unchecked") return new[] { new Layer(box, edge), new Layer(RRect(x0 + k, y0 + k, x1 - k, y1 - k, k), off ? COffFill : CWhite) };
        Shape mark;
        if (state == "Mixed") mark = Seg(x0 + 3.5 * k, y0 + s / 2, x1 - 3.5 * k, y0 + s / 2, 1.8 * k);
        else
        {
            Shape a = Seg(x0 + 2.9 * k, y0 + 6.6 * k, x0 + 5.4 * k, y0 + 9.1 * k, 1.8 * k), b = Seg(x0 + 5.4 * k, y0 + 9.1 * k, x0 + 10.2 * k, y0 + 3.9 * k, 1.8 * k);
            mark = (x, y) => a(x, y) || b(x, y);
        }
        return new[] { new Layer(box, fill), new Layer(mark, CWhite) };
    }
    static void Paint(Img im, int L, int T, int R, int B, Layer[] layers)
    {
        for (int y = T; y < B; y++)
            for (int x = L; x < R; x++)
            {
                double[] o = { 0, 0, 0, 0 };
                foreach (Layer ly in layers)
                {
                    int c = 0;
                    for (int sy = 0; sy < 4; sy++) for (int sx = 0; sx < 4; sx++) if (ly.F(x - L + (sx + .5) / 4, y - T + (sy + .5) / 4)) c++;
                    if (c == 0) continue;
                    double f = c / 16.0 * ly.A;
                    o = new[] { ly.C[0] * f + o[0] * (1 - f), ly.C[1] * f + o[1] * (1 - f), ly.C[2] * f + o[2] * (1 - f), 255 * f + o[3] * (1 - f) };
                }
                int p = im.At + ((im.H - 1 - y) * im.W + x) * 4;                // rows are stored bottom-up
                raw[p] = (byte)Math.Round(o[2]); raw[p + 1] = (byte)Math.Round(o[1]); raw[p + 2] = (byte)Math.Round(o[0]); raw[p + 3] = (byte)Math.Round(o[3]);
            }
    }
}
