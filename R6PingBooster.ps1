# ==========================================================
#  R6 Ping Booster  -  Optimizador de red para Rainbow Six Siege
#  Todos los cambios se respaldan y se pueden revertir.
# ==========================================================

# ---------- Pedir permisos de administrador ----------
$TestMode = ($env:R6PB_TEST -eq '1')   # usado por las pruebas automáticas (no abre la ventana)
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $TestMode -and -not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$PSCommandPath`"")
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show('Se necesitan permisos de administrador para aplicar las optimizaciones.','R6 Ping Booster') | Out-Null
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# Controles visuales propios: botones redondeados, casillas, deslizadores, tarjetas, navegación
$UiCs = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace R6PBUI {
    public static class Gfx {
        public static Color Accent = Color.FromArgb(245, 166, 35);
        public static GraphicsPath Round(RectangleF r, float rad) {
            GraphicsPath p = new GraphicsPath();
            float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height));
            if (d < 1) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
        public static GraphicsPath RoundTop(RectangleF r, float rad) {
            GraphicsPath p = new GraphicsPath();
            float d = rad * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddLine(r.Right, r.Bottom, r.X, r.Bottom);
            p.CloseFigure();
            return p;
        }
        public static Color ParentBack(Control c) {
            Control p = c.Parent;
            while (p != null) {
                if (p.BackColor.A == 255) return p.BackColor;
                p = p.Parent;
            }
            return Color.FromArgb(24, 26, 32);
        }
        public static Color Mix(Color a, Color b, double t) {
            return Color.FromArgb(
                (int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
        }
        public static bool HasFont(string name) {
            foreach (FontFamily f in FontFamily.Families) { if (f.Name == name) return true; }
            return false;
        }

        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
        static extern int SetWindowTheme(IntPtr hwnd, string app, string idList);
        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int val, int size);

        // Barras de desplazamiento y controles en modo oscuro (Windows 10 1809+)
        public static void DarkTree(Control root) {
            foreach (Control c in root.Controls) {
                try {
                    if (c is TextBoxBase || c is ListView || c is ListBox || c is ScrollableControl || c is TreeView)
                        SetWindowTheme(c.Handle, "DarkMode_Explorer", null);
                } catch { }
                if (c.HasChildren) DarkTree(c);
            }
        }
        // Barra de título oscura (Windows 10 20H1+ / Windows 11)
        public static void DarkTitle(Form f) {
            try {
                int on = 1;
                if (DwmSetWindowAttribute(f.Handle, 20, ref on, 4) != 0) DwmSetWindowAttribute(f.Handle, 19, ref on, 4);
                int col = 0x00201A18; // COLORREF (BGR): título del mismo color que el fondo (Windows 11)
                DwmSetWindowAttribute(f.Handle, 35, ref col, 4);
            } catch { }
        }
    }

    // Botón plano con esquinas redondeadas y suavizadas
    public class Btn : Button {
        public int Radius = 6;
        protected bool hov, down;
        public Btn() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0;
        }
        protected override void OnMouseEnter(EventArgs e) { hov = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hov = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected Color FillColor(Color pb) {
            Color c = BackColor;
            if (!Enabled) return Gfx.Mix(c, pb, 0.55);
            if (down && FlatAppearance.MouseDownBackColor != Color.Empty) return FlatAppearance.MouseDownBackColor;
            if (hov && FlatAppearance.MouseOverBackColor != Color.Empty) return FlatAppearance.MouseOverBackColor;
            if (hov) return Gfx.Mix(c, Color.White, 0.1);
            return c;
        }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Color pb = Gfx.ParentBack(this);
            g.Clear(pb);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Color c = FillColor(pb);
            using (GraphicsPath p = Gfx.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Radius))
            using (SolidBrush b = new SolidBrush(c)) { g.FillPath(b, p); }
            if (Focused && ShowFocusCues) {
                using (GraphicsPath p = Gfx.Round(new RectangleF(1.5f, 1.5f, Width - 3.5f, Height - 3.5f), Radius - 1))
                using (Pen pen = new Pen(Color.FromArgb(120, 255, 255, 255), 1)) { g.DrawPath(pen, p); }
            }
            Color fc = Enabled ? ForeColor : Gfx.Mix(ForeColor, c, 0.55);
            TextFormatFlags fl = TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak | TextFormatFlags.EndEllipsis;
            if (TextAlign == ContentAlignment.MiddleLeft) fl |= TextFormatFlags.Left; else fl |= TextFormatFlags.HorizontalCenter;
            TextRenderer.DrawText(g, Text, Font, new Rectangle(4, 0, Width - 8, Height), fc, fl);
        }
    }

    // Botón de la barra de navegación: ícono + nombre; el activo se une al contenido
    public class NavBtn : Btn {
        public string Glyph = "";
        public Font GlyphFont;
        public bool Active;
        public Color ActiveBack = Color.FromArgb(34, 37, 46);
        public Color TextColor = Color.FromArgb(230, 232, 238);
        public Color MutedColor = Color.FromArgb(150, 156, 170);
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Color pb = Gfx.ParentBack(this);
            g.Clear(pb);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            RectangleF r = new RectangleF(0, 0, Width - 0.5f, Height);
            if (Active) {
                using (GraphicsPath p = Gfx.RoundTop(r, 7)) using (SolidBrush b = new SolidBrush(ActiveBack)) { g.FillPath(b, p); }
                using (GraphicsPath p = Gfx.Round(new RectangleF(10, 0, Width - 20, 3), 1.5f)) using (SolidBrush b = new SolidBrush(Gfx.Accent)) { g.FillPath(b, p); }
            } else if (hov) {
                using (GraphicsPath p = Gfx.RoundTop(new RectangleF(0, 3, Width - 0.5f, Height - 3), 7))
                using (SolidBrush b = new SolidBrush(Gfx.Mix(pb, ActiveBack, 0.6))) { g.FillPath(b, p); }
            }
            Color ic = Active ? Gfx.Accent : (hov ? TextColor : MutedColor);
            Color tc = Active ? TextColor : (hov ? TextColor : MutedColor);
            TextFormatFlags fl = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine;
            Size ts = TextRenderer.MeasureText(g, Text, Font, Size.Empty, fl);
            Size gs = Size.Empty;
            bool icon = GlyphFont != null && Glyph.Length > 0;
            if (icon) gs = TextRenderer.MeasureText(g, Glyph, GlyphFont, Size.Empty, fl);
            int gap = icon ? 7 : 0;
            int total = gs.Width + gap + ts.Width;
            int x = Math.Max(4, (Width - total) / 2);
            int cy = Height / 2 + 1;
            if (icon) TextRenderer.DrawText(g, Glyph, GlyphFont, new Point(x, cy - gs.Height / 2), ic, fl);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(x + gs.Width + gap, cy - ts.Height / 2, Width - x - gs.Width - gap - 2, ts.Height), tc, fl | TextFormatFlags.EndEllipsis);
        }
    }

    // Casilla con caja redondeada; con Appearance=Button se ve como botón que se queda prendido
    public class Chk : CheckBox {
        bool hov;
        public Chk() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            Cursor = Cursors.Hand;
        }
        protected override void OnMouseEnter(EventArgs e) { hov = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hov = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Color pb = BackColor.A == 255 ? BackColor : Gfx.ParentBack(this);
            g.Clear(pb);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            bool usable = Enabled && AutoCheck;
            if (Appearance == Appearance.Button) {
                Color c = BackColor.A == 255 ? BackColor : Color.FromArgb(48, 52, 64);
                if (Checked && FlatAppearance.CheckedBackColor != Color.Empty) c = FlatAppearance.CheckedBackColor;
                else if (hov && usable) c = Gfx.Mix(c, Color.White, 0.1);
                Color pp = Gfx.ParentBack(this);
                g.Clear(pp);
                using (GraphicsPath p = Gfx.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), 6))
                using (SolidBrush b = new SolidBrush(c)) { g.FillPath(b, p); }
                Color bfc = Checked ? Color.Black : ForeColor;
                TextRenderer.DrawText(g, (Checked ? "\u25CF  " : "") + Text, Font, ClientRectangle, bfc,
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
                return;
            }
            int s = 16;
            int y = (Height - s) / 2;
            RectangleF box = new RectangleF(1.5f, y + 0.5f, s - 1, s - 1);
            Color dim = Color.FromArgb(95, 100, 115);
            using (GraphicsPath p = Gfx.Round(box, 4)) {
                if (Checked) {
                    Color f = usable ? Gfx.Accent : Gfx.Mix(Gfx.Accent, pb, 0.6);
                    using (SolidBrush b = new SolidBrush(f)) g.FillPath(b, p);
                    using (Pen pen = new Pen(Color.FromArgb(25, 25, 25), 2f)) {
                        pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
                        g.DrawLines(pen, new PointF[] { new PointF(box.X + 3.5f, box.Y + 7.8f), new PointF(box.X + 6.5f, box.Y + 10.8f), new PointF(box.X + 11.5f, box.Y + 4.5f) });
                    }
                } else {
                    using (SolidBrush b = new SolidBrush(Gfx.Mix(pb, Color.Black, 0.25))) g.FillPath(b, p);
                    Color bc = !usable ? Gfx.Mix(dim, pb, 0.4) : (hov ? Gfx.Accent : Color.FromArgb(110, 116, 134));
                    using (Pen pen = new Pen(bc, 1.2f)) g.DrawPath(pen, p);
                }
            }
            Color tc = Enabled ? ForeColor : dim;
            TextRenderer.DrawText(g, Text, Font, new Rectangle(s + 6, 0, Width - s - 6, Height), tc,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding);
        }
    }

    // Genera un audio de pasos que se mueven de izquierda a derecha (diferencia de volumen y de tiempo entre oídos)
    public static class Snd {
        public static void Steps(string path) {
            int sr = 44100; int n = (int)(sr * 7.2);
            double[] L = new double[n], R = new double[n];
            Random rnd = new Random(7);
            double[] ang = { -90, -90, -45, -45, 0, 0, 45, 45, 90, 90 };
            double t = 0.35;
            for (int i = 0; i < ang.Length; i++) { Step(L, R, sr, (int)(t * sr), ang[i], rnd); t += (i % 2 == 0) ? 0.34 : 0.62; }
            double peak = 1e-9;
            for (int i = 0; i < n; i++) peak = Math.Max(peak, Math.Max(Math.Abs(L[i]), Math.Abs(R[i])));
            double k = 0.7 / peak;
            using (System.IO.BinaryWriter w = new System.IO.BinaryWriter(System.IO.File.Create(path))) {
                int data = n * 4;
                w.Write(new char[] { 'R', 'I', 'F', 'F' }); w.Write(36 + data);
                w.Write(new char[] { 'W', 'A', 'V', 'E', 'f', 'm', 't', ' ' }); w.Write(16); w.Write((short)1); w.Write((short)2);
                w.Write(sr); w.Write(sr * 4); w.Write((short)4); w.Write((short)16);
                w.Write(new char[] { 'd', 'a', 't', 'a' }); w.Write(data);
                for (int i = 0; i < n; i++) { w.Write((short)(L[i] * k * 32767)); w.Write((short)(R[i] * k * 32767)); }
            }
        }
        static void Step(double[] L, double[] R, int sr, int start, double angDeg, Random rnd) {
            double a = angDeg * Math.PI / 180;
            double pan = (Math.Sin(a) + 1) / 2;
            double gl = Math.Cos(pan * Math.PI / 2) * 0.85 + 0.15, gr = Math.Sin(pan * Math.PI / 2) * 0.85 + 0.15;
            int itd = (int)(Math.Abs(Math.Sin(a)) * 0.00065 * sr);
            int dl = a > 0 ? itd : 0, dr = a < 0 ? itd : 0;
            int len = (int)(0.18 * sr);
            double lp = 0, farL = 0, farR = 0;
            for (int i = 0; i < len; i++) {
                double tt = (double)i / sr;
                double noise = rnd.NextDouble() * 2 - 1;
                lp += 0.09 * (noise - lp);
                double heel = Math.Sin(2 * Math.PI * 90 * tt) * Math.Exp(-tt * 60);
                double body = lp * 1.8 * Math.Exp(-tt * 35);
                double scuff = (noise - lp) * Math.Exp(-tt * 80) * 0.45;
                double v = (heel + body + scuff) * 0.6;
                // El oído lejano oye el sonido más apagado (sombra de la cabeza)
                farL += 0.25 * (v - farL); farR += 0.25 * (v - farR);
                double vl = a > 0 ? farL : v, vr = a < 0 ? farR : v;
                int il = start + i + dl, ir = start + i + dr;
                if (il < L.Length) L[il] += vl * gl;
                if (ir < R.Length) R[ir] += vr * gr;
            }
        }
    }

    // Interruptor tipo switch (encendido / apagado)
    public class Toggle : CheckBox {
        public Toggle() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            Cursor = Cursors.Hand;
        }
        protected override void OnCheckedChanged(EventArgs e) { Invalidate(); base.OnCheckedChanged(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Color pb = Gfx.ParentBack(this);
            g.Clear(pb);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float h = 20, w = 38, y = (Height - h) / 2f;
            Color tr = Checked ? Gfx.Accent : Color.FromArgb(72, 77, 92);
            if (!Enabled) tr = Gfx.Mix(tr, pb, 0.5);
            using (GraphicsPath p = Gfx.Round(new RectangleF(1, y, w, h), h / 2)) using (SolidBrush b = new SolidBrush(tr)) g.FillPath(b, p);
            float kx = Checked ? 1 + w - h + 2 : 3;
            using (SolidBrush b = new SolidBrush(Color.FromArgb(245, 246, 250))) g.FillEllipse(b, kx, y + 2, h - 4, h - 4);
            TextRenderer.DrawText(g, Text, Font, new Rectangle((int)w + 10, 0, Width - (int)w - 10, Height), Enabled ? ForeColor : Color.Gray,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding);
        }
    }

    // Deslizador moderno (reemplaza al TrackBar azul de Windows)
    public class Slider : Control {
        int min = 0, max = 10, val = 0;
        bool drag, hov;
        public int TickFrequency { get; set; }
        public TickStyle TickStyle { get; set; }
        public int SmallChange { get; set; }
        public int LargeChange { get; set; }
        public Color FillColor = Gfx.Accent;
        public event EventHandler ValueChanged;
        public event EventHandler Scroll;
        public Slider() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.Selectable | ControlStyles.SupportsTransparentBackColor, true);
            TabStop = true; Cursor = Cursors.Hand; SmallChange = 1; LargeChange = 5;
            Size = new Size(200, 26);
        }
        public int Minimum { get { return min; } set { min = value; if (max < min) max = min; Value = val; Invalidate(); } }
        public int Maximum { get { return max; } set { max = value; if (min > max) min = max; Value = val; Invalidate(); } }
        public int Value {
            get { return val; }
            set {
                int v = Math.Max(min, Math.Min(max, value));
                if (v != val) { val = v; Invalidate(); if (ValueChanged != null) ValueChanged(this, EventArgs.Empty); }
            }
        }
        const int Pad = 9;
        float Pos() { return max == min ? Pad : Pad + (float)(val - min) / (max - min) * (Width - 2 * Pad); }
        void SetFromX(int x) {
            if (Width <= 2 * Pad) return;
            double t = Math.Max(0, Math.Min(1, (x - Pad) / (double)(Width - 2 * Pad)));
            int old = val;
            Value = min + (int)Math.Round(t * (max - min));
            if (val != old && Scroll != null) Scroll(this, EventArgs.Empty);
        }
        protected override void OnMouseDown(MouseEventArgs e) { if (!Enabled) return; Focus(); drag = true; Capture = true; SetFromX(e.X); base.OnMouseDown(e); }
        protected override void OnMouseMove(MouseEventArgs e) { if (drag) SetFromX(e.X); base.OnMouseMove(e); }
        protected override void OnMouseUp(MouseEventArgs e) { drag = false; Capture = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnMouseEnter(EventArgs e) { hov = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hov = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseWheel(MouseEventArgs e) {
            if (!Enabled) return;
            int old = val; Value = val + (e.Delta > 0 ? SmallChange : -SmallChange);
            if (val != old && Scroll != null) Scroll(this, EventArgs.Empty);
        }
        protected override bool IsInputKey(Keys k) { return k == Keys.Left || k == Keys.Right || k == Keys.Up || k == Keys.Down || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e) {
            int old = val;
            if (e.KeyCode == Keys.Left || e.KeyCode == Keys.Down) Value = val - SmallChange;
            else if (e.KeyCode == Keys.Right || e.KeyCode == Keys.Up) Value = val + SmallChange;
            else if (e.KeyCode == Keys.PageDown) Value = val - LargeChange;
            else if (e.KeyCode == Keys.PageUp) Value = val + LargeChange;
            if (val != old && Scroll != null) Scroll(this, EventArgs.Empty);
            base.OnKeyDown(e);
        }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Color pb = BackColor.A == 255 ? BackColor : Gfx.ParentBack(this);
            g.Clear(pb);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float cy = Height / 2f;
            float x = Pos();
            Color track = Gfx.Mix(pb, Color.White, 0.12);
            Color fill = Enabled ? FillColor : Gfx.Mix(Color.FromArgb(120, 125, 140), pb, 0.3);
            using (GraphicsPath p = Gfx.Round(new RectangleF(Pad, cy - 2.5f, Width - 2 * Pad, 5), 2.5f)) using (SolidBrush b = new SolidBrush(track)) g.FillPath(b, p);
            if (x > Pad + 1) using (GraphicsPath p = Gfx.Round(new RectangleF(Pad, cy - 2.5f, x - Pad, 5), 2.5f)) using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
            float r = (drag || hov || Focused) && Enabled ? 8f : 7f;
            if (Enabled && (drag || Focused)) using (SolidBrush b = new SolidBrush(Color.FromArgb(60, fill))) g.FillEllipse(b, x - r - 3, cy - r - 3, 2 * r + 6, 2 * r + 6);
            using (SolidBrush b = new SolidBrush(Enabled ? Color.FromArgb(240, 242, 246) : Color.FromArgb(110, 114, 126))) g.FillEllipse(b, x - r, cy - r, 2 * r, 2 * r);
            using (Pen pen = new Pen(fill, 2f)) g.DrawEllipse(pen, x - r + 1, cy - r + 1, 2 * r - 2, 2 * r - 2);
        }
    }

    // Tarjeta: panel con esquinas redondeadas
    public class Card : Panel {
        public int Radius = 10;
        public Color BorderColor = Color.Empty;
        public Card() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }
        protected override void OnPaintBackground(PaintEventArgs e) {
            Graphics g = e.Graphics;
            g.Clear(Gfx.ParentBack(this));
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath p = Gfx.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), Radius)) {
                using (SolidBrush b = new SolidBrush(BackColor)) g.FillPath(b, p);
                if (BorderColor != Color.Empty) using (Pen pen = new Pen(BorderColor, 1f)) g.DrawPath(pen, p);
            }
        }
    }

    // Etiqueta tipo "píldora" con un punto de color
    public class Badge : Control {
        public Color DotColor = Color.Gray;
        public Color PillColor = Color.FromArgb(40, 44, 54);
        public Badge() {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
        }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            g.Clear(Gfx.ParentBack(this));
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath p = Gfx.Round(new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f), (Height - 1) / 2f))
            using (SolidBrush b = new SolidBrush(PillColor)) g.FillPath(b, p);
            float d = 8f;
            using (SolidBrush b = new SolidBrush(Color.FromArgb(70, DotColor))) g.FillEllipse(b, 9, Height / 2f - d / 2 - 2, d + 4, d + 4);
            using (SolidBrush b = new SolidBrush(DotColor)) g.FillEllipse(b, 11, Height / 2f - d / 2, d, d);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(26, 0, Width - 30, Height), ForeColor,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine);
        }
    }
}
'@
if (-not ('R6PBUI.Btn' -as [type])) { Add-Type -TypeDefinition $UiCs -ReferencedAssemblies System.Windows.Forms, System.Drawing }

# Solo una ventana de la app a la vez
if (-not $TestMode) {
    $script:AppMutex = New-Object System.Threading.Mutex($false, 'Local\R6PingBoosterApp')
    if (-not $script:AppMutex.WaitOne(0)) {
        [System.Windows.Forms.MessageBox]::Show('R6 Ping Booster ya está abierto.', 'R6 Ping Booster') | Out-Null
        exit
    }
}

# ---------- Archivos de la app ----------
$AppDir     = Join-Path $env:LOCALAPPDATA 'R6PingBooster'
New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
$BackupFile = Join-Path $AppDir 'respaldo.json'
$LogFile    = Join-Path $AppDir 'registro.log'

# ---------- Colores y fuentes ----------
$Bg      = [System.Drawing.Color]::FromArgb(24, 26, 32)
$Panel   = [System.Drawing.Color]::FromArgb(34, 37, 46)
$Panel2  = [System.Drawing.Color]::FromArgb(48, 52, 64)
$Accent  = [System.Drawing.Color]::FromArgb(245, 166, 35)
$Text    = [System.Drawing.Color]::FromArgb(230, 232, 238)
$Muted   = [System.Drawing.Color]::FromArgb(150, 156, 170)
$Good    = [System.Drawing.Color]::FromArgb(80, 200, 120)
$Warn    = [System.Drawing.Color]::FromArgb(240, 200, 60)
$Bad     = [System.Drawing.Color]::FromArgb(235, 80, 80)
$CardBg  = [System.Drawing.Color]::FromArgb(40, 44, 54)
$LogBg   = [System.Drawing.Color]::FromArgb(19, 21, 26)
$RowAlt  = [System.Drawing.Color]::FromArgb(29, 31, 38)
$RowSel  = [System.Drawing.Color]::FromArgb(84, 64, 28)
$Font     = New-Object System.Drawing.Font('Segoe UI', 9.5)
$FontBold = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
$FontSm   = New-Object System.Drawing.Font('Segoe UI', 8.5)
$FontBig  = New-Object System.Drawing.Font('Segoe UI', 26, [System.Drawing.FontStyle]::Bold)
$FontHead = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Bold)

# ==========================================================
#  RESPALDO / RESTAURACIÓN
# ==========================================================
$script:Backup = @{}
if (Test-Path $BackupFile) {
    try {
        $raw = Get-Content $BackupFile -Raw | ConvertFrom-Json
        foreach ($p in $raw.PSObject.Properties) { $script:Backup[$p.Name] = $p.Value }
    } catch {}
}
function Save-Backup { $script:Backup | ConvertTo-Json -Depth 6 | Set-Content -Path $BackupFile -Encoding UTF8 }

function Add-BackupEntry([string]$Key, $Entry) {
    # Solo guarda el valor ORIGINAL (la primera vez que se toca)
    if (-not $script:Backup.ContainsKey($Key)) { $script:Backup[$Key] = $Entry; Save-Backup }
}

function Set-RegValue {
    param([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord')
    $key = "reg|$Path|$Name"
    if (-not $script:Backup.ContainsKey($key)) {
        $exists = $false; $old = $null; $oldType = $null
        if (Test-Path $Path) {
            $item = Get-Item -Path $Path
            if ($item.GetValueNames() -contains $Name) {
                $exists  = $true
                $old     = $item.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
                $oldType = $item.GetValueKind($Name).ToString()
            }
        }
        Add-BackupEntry $key ([pscustomobject]@{ Kind='reg'; Path=$Path; Name=$Name; Exists=$exists; Value=$old; Type=$oldType })
    }
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Restore-All {
    if ($script:Backup.Count -eq 0) { Log 'No hay cambios guardados para restaurar.'; return }
    Log '=== Restaurando configuración original ==='
    foreach ($k in @($script:Backup.Keys)) {
        $b = $script:Backup[$k]
        try {
            switch ($b.Kind) {
                'reg' {
                    if ($b.Exists) {
                        $t = 'DWord'; if ($b.Type) { $t = $b.Type }
                        if (-not (Test-Path $b.Path)) { New-Item -Path $b.Path -Force | Out-Null }
                        New-ItemProperty -Path $b.Path -Name $b.Name -Value $b.Value -PropertyType $t -Force | Out-Null
                    } else {
                        Remove-ItemProperty -Path $b.Path -Name $b.Name -ErrorAction SilentlyContinue
                    }
                }
                'dns' {
                    if ([string]::IsNullOrWhiteSpace($b.Servers)) {
                        Set-DnsClientServerAddress -InterfaceAlias $b.Alias -ResetServerAddresses -ErrorAction Stop
                    } else {
                        $list = @($b.Servers -split '[,\s]+' | Where-Object { $_ })
                        Set-DnsClientServerAddress -InterfaceAlias $b.Alias -ServerAddresses $list -ErrorAction Stop
                    }
                    Log "  DNS restaurado en $($b.Alias)"
                }
                'power'  { powercfg /setactive $b.Guid | Out-Null; Log '  Plan de energía restaurado' }
                'nicpm'  { Set-NetAdapterPowerManagement -Name $b.Name -AllowComputerToTurnOffDevice Enabled -NoRestart -ErrorAction Stop }
                'nicadv' { Set-NetAdapterAdvancedProperty -Name $b.Name -RegistryKeyword $b.Keyword -RegistryValue $b.Value -ErrorAction Stop }
            }
            $script:Backup.Remove($k)
        } catch { Log "  No se pudo restaurar ${k}: $($_.Exception.Message)" }
    }
    Save-Backup
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    if (Get-ScheduledTask -TaskName 'R6PingBooster Audio' -ErrorAction SilentlyContinue) { Disable-AudioAuto }
    Log '=== Restauración completa. Reinicia tu PC. ==='
}

# ==========================================================
#  UTILIDADES
# ==========================================================
function Log([string]$msg) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg
    if ($script:LogBox) {
        $lb = $script:LogBox
        $c = $script:Text
        if ($msg -match '(?i)error|fall[óo]|falla|no se pudo|no pude|mal:') { $c = $script:Bad }
        elseif ($msg -match '(?i)no respondi|aviso|ojo:|cuidado|degradad|todavía no') { $c = $script:Warn }
        elseif ($msg -match '(?i)listo|aplicad|guardad|correct|activad|restaurad|✔|\bOK\b') { $c = $script:Good }
        $lb.SelectionStart = $lb.TextLength; $lb.SelectionLength = 0
        $lb.SelectionColor = $script:Muted; $lb.AppendText(('[{0}] ' -f (Get-Date -Format 'HH:mm:ss')))
        $lb.SelectionColor = $c; $lb.AppendText($msg + "`n")
        $lb.SelectionStart = $lb.TextLength; $lb.ScrollToCaret()
    }
    Add-Content -Path $LogFile -Value $line -ErrorAction SilentlyContinue
    if ($TestMode) { Write-Host $line }
    if (Get-Command Update-Status -ErrorAction SilentlyContinue) { Update-Status }
    [System.Windows.Forms.Application]::DoEvents()
}
function Show-Msg([string]$text, [string]$icon = 'Information') {
    [System.Windows.Forms.MessageBox]::Show($text, 'R6 Ping Booster', 'OK', $icon) | Out-Null
}
function Ask([string]$text) {
    return ([System.Windows.Forms.MessageBox]::Show($text, 'R6 Ping Booster', 'YesNo', 'Question') -eq 'Yes')
}
if ($TestMode) {
    function Show-Msg([string]$text, [string]$icon = 'Information') { Write-Host "[MENSAJE] $text" }
    function Ask([string]$text) { Write-Host "[PREGUNTA] $text"; return $true }
}
function Set-Busy([bool]$b) {
    $script:tabs.Enabled = -not $b
    $script:form.UseWaitCursor = $b
    [System.Windows.Forms.Application]::DoEvents()
}
function Get-ActiveAdapters {
    Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }
}
function Test-IsWifi($a) {
    return ("$($a.PhysicalMediaType) $($a.Name) $($a.InterfaceDescription)" -match '802\.11|Wi-?Fi|Wireless|WLAN|Inal')
}

# ==========================================================
#  DIAGNÓSTICO
# ==========================================================
function Measure-Ping([string]$Target, [int]$Count = 20) {
    $p = New-Object System.Net.NetworkInformation.Ping
    $times = New-Object 'System.Collections.Generic.List[double]'
    $lost = 0
    for ($i = 0; $i -lt $Count; $i++) {
        try {
            $r = $p.Send($Target, 1000)
            if ($r.Status -eq 'Success') { $times.Add([double]$r.RoundtripTime) } else { $lost++ }
        } catch { $lost++ }
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 80
    }
    $p.Dispose()
    if ($times.Count -eq 0) {
        return [pscustomobject]@{ Target=$Target; Avg=$null; Min=$null; Max=$null; Jitter=$null; Loss=100 }
    }
    $jit = 0
    if ($times.Count -gt 1) {
        $s = 0; for ($j = 1; $j -lt $times.Count; $j++) { $s += [math]::Abs($times[$j] - $times[$j-1]) }
        $jit = $s / ($times.Count - 1)
    }
    $st = $times | Measure-Object -Average -Minimum -Maximum
    return [pscustomobject]@{
        Target = $Target; Avg = [math]::Round($st.Average, 1); Min = $st.Minimum; Max = $st.Maximum
        Jitter = [math]::Round($jit, 1); Loss = [math]::Round($lost * 100 / $Count, 0)
    }
}

$DnsServers = [ordered]@{
    'Cloudflare' = @('1.1.1.1', '1.0.0.1')
    'Google'     = @('8.8.8.8', '8.8.4.4')
    'Quad9'      = @('9.9.9.9', '149.112.112.112')
    'OpenDNS'    = @('208.67.222.222', '208.67.220.220')
}
$script:BestDns = $null

function Test-DnsSpeed {
    $domains = 'ubisoft.com', 'ubi.com', 'google.com', 'microsoft.com', 'cloudflare.com', 'discord.com'
    $list = [ordered]@{}
    $cur = $null
    $ad = Get-ActiveAdapters | Select-Object -First 1
    if ($ad) {
        $cur = (Get-DnsClientServerAddress -InterfaceAlias $ad.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Select-Object -First 1
    }
    if ($cur) { $list["Actual ($cur)"] = $cur }
    foreach ($n in $DnsServers.Keys) { if ($DnsServers[$n][0] -ne $cur) { $list[$n] = $DnsServers[$n][0] } }

    $results = @()
    foreach ($n in $list.Keys) {
        $ip = $list[$n]; $ms = @()
        foreach ($d in $domains) {
            try {
                $t = Measure-Command { Resolve-DnsName -Name $d -Server $ip -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop | Out-Null }
                $ms += $t.TotalMilliseconds
            } catch { $ms += 2000 }
            [System.Windows.Forms.Application]::DoEvents()
        }
        $avg = [math]::Round(($ms | Measure-Object -Average).Average, 1)
        $results += [pscustomobject]@{ Name = $n; IP = $ip; Ms = $avg }
    }
    return $results | Sort-Object Ms
}

# ==========================================================
#  OPTIMIZACIONES
# ==========================================================
function Opt-Nagle {
    $n = 0
    foreach ($a in Get-ActiveAdapters) {
        $p = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)"
        if (Test-Path $p) {
            Set-RegValue $p 'TcpAckFrequency' 1
            Set-RegValue $p 'TCPNoDelay' 1
            Set-RegValue $p 'TcpDelAckTicks' 0
            Log "  Nagle desactivado en: $($a.Name)"; $n++
        }
    }
    if ($n -eq 0) { Log '  No se encontró un adaptador de red activo.' }
}
function Opt-Throttle {
    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Set-RegValue $p 'NetworkThrottlingIndex' 0xffffffff
    Set-RegValue $p 'SystemResponsiveness' 10
    Log '  Limitación de red desactivada.'
}
function Opt-GamesTask {
    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
    Set-RegValue $p 'GPU Priority' 8
    Set-RegValue $p 'Priority' 6
    Set-RegValue $p 'Scheduling Category' 'High' 'String'
    Set-RegValue $p 'SFIO Priority' 'High' 'String'
    Log '  Prioridad de juegos aumentada.'
}
function Opt-Tcp {
    netsh int tcp set global autotuninglevel=normal | Out-Null
    netsh int tcp set global rss=enabled | Out-Null
    Log '  Auto-ajuste TCP = normal, RSS = activado.'
}
function Opt-Dns {
    $name = 'Cloudflare'
    if ($script:BestDns) { $name = $script:BestDns }
    if ($name -like 'Actual*') { Log '  Tu DNS actual ya es el más rápido; no se cambia.'; return }
    $servers = $DnsServers[$name]
    foreach ($a in Get-ActiveAdapters) {
        $key = "dns|$($a.Name)"
        if (-not $script:Backup.ContainsKey($key)) {
            $p = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)"
            $ns = (Get-ItemProperty -Path $p -Name NameServer -ErrorAction SilentlyContinue).NameServer
            Add-BackupEntry $key ([pscustomobject]@{ Kind='dns'; Alias=$a.Name; Servers=[string]$ns })
        }
        Set-DnsClientServerAddress -InterfaceAlias $a.Name -ServerAddresses $servers -ErrorAction Stop
        Log "  DNS de $($a.Name) -> $name ($($servers -join ', '))"
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}
function Opt-Flush {
    ipconfig /flushdns | Out-Null
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Log '  Caché DNS limpiada.'
}
function Opt-Power {
    $out = (powercfg /getactivescheme) -join ' '
    $guid = [regex]::Match($out, '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}').Value
    if ($guid) { Add-BackupEntry 'power' ([pscustomobject]@{ Kind='power'; Guid=$guid }) }
    $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    powercfg /setactive $high 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        $dup = (powercfg -duplicatescheme $high) -join ' '
        $new = [regex]::Match($dup, '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}').Value
        if ($new) { powercfg /setactive $new | Out-Null }
    }
    Log '  Plan de energía: Alto rendimiento.'
}
function Opt-Delivery {
    Set-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0
    Log '  Subida P2P de Windows Update bloqueada.'
}
function Opt-GameMode {
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1
    Set-RegValue 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
    Set-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
    Log '  Modo Juego activado y grabación en segundo plano desactivada.'
}
function Opt-R6Priority {
    foreach ($exe in 'RainbowSix.exe', 'RainbowSix_Vulkan.exe') {
        Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$exe\PerfOptions" 'CpuPriorityClass' 3
    }
    Log '  R6 se abrirá con prioridad alta de CPU.'
}
function Opt-NicPower {
    foreach ($a in Get-ActiveAdapters) {
        try {
            $pm = Get-NetAdapterPowerManagement -Name $a.Name -ErrorAction Stop
            if ("$($pm.AllowComputerToTurnOffDevice)" -eq 'Enabled') {
                Add-BackupEntry "nicpm|$($a.Name)" ([pscustomobject]@{ Kind='nicpm'; Name=$a.Name })
                Set-NetAdapterPowerManagement -Name $a.Name -AllowComputerToTurnOffDevice Disabled -NoRestart -ErrorAction Stop
                Log "  $($a.Name): ahorro de energía desactivado."
            }
        } catch {}
        foreach ($kw in '*EEE', '*InterruptModeration') {
            $prop = Get-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $kw -ErrorAction SilentlyContinue
            if ($prop -and ("$($prop.RegistryValue)" -ne '0')) {
                Add-BackupEntry "nicadv|$($a.Name)|$kw" ([pscustomobject]@{ Kind='nicadv'; Name=$a.Name; Keyword=$kw; Value="$($prop.RegistryValue)" })
                try {
                    Set-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $kw -RegistryValue 0 -ErrorAction Stop
                    Log "  $($a.Name): $($prop.DisplayName) desactivado (la red se reconecta unos segundos)."
                } catch { Log "  $($a.Name): no se pudo cambiar $kw" }
            }
        }
    }
}

$script:Opts = @(
    @{ Title='Desactivar algoritmo de Nagle'; Rec=$true; Run={ Opt-Nagle }
       Desc='Envía los paquetes del juego al instante en lugar de agruparlos. Reduce el retraso de red.' },
    @{ Title='Quitar la limitación de red de Windows'; Rec=$true; Run={ Opt-Throttle }
       Desc='Windows frena el tráfico de red cuando reproduce audio o video. Esto lo desactiva.' },
    @{ Title='Dar prioridad a los juegos'; Rec=$true; Run={ Opt-GamesTask }
       Desc='Sube la prioridad de CPU y GPU para juegos en el programador multimedia de Windows.' },
    @{ Title='Ajustes TCP óptimos'; Rec=$true; Run={ Opt-Tcp }
       Desc='Restablece el auto-ajuste TCP y RSS a sus valores óptimos (corrige ajustes dañados).' },
    @{ Title='Usar el DNS más rápido'; Rec=$true; Run={ Opt-Dns }
       Desc='Usa el DNS más rápido medido en la sección Diagnóstico (o Cloudflare si no mediste).' },
    @{ Title='Limpiar caché DNS'; Rec=$true; Run={ Opt-Flush }
       Desc='Borra direcciones viejas guardadas que pueden causar conexiones lentas o fallidas.' },
    @{ Title='Plan de energía Alto rendimiento'; Rec=$true; Run={ Opt-Power }
       Desc='Evita que la CPU y la red bajen su velocidad para ahorrar energía.' },
    @{ Title='Bloquear subida P2P de Windows Update'; Rec=$true; Run={ Opt-Delivery }
       Desc='Evita que tu PC use tu internet para enviar actualizaciones a otras computadoras.' },
    @{ Title='Modo Juego y sin grabación de fondo'; Rec=$true; Run={ Opt-GameMode }
       Desc='Activa el Modo Juego de Windows y apaga la grabación automática de la Xbox Game Bar.' },
    @{ Title='Prioridad alta permanente para R6'; Rec=$false; Run={ Opt-R6Priority }
       Desc='Windows abrirá RainbowSix.exe con prioridad alta de CPU cada vez que juegues.' },
    @{ Title='Tarjeta de red sin ahorro de energía'; Rec=$true; Run={ Opt-NicPower }
       Desc='Desactiva el ahorro de energía, Ethernet de bajo consumo y moderación de interrupciones.' }
)

# ==========================================================
#  SERVIDOR DE R6 (GameSettings.ini)
# ==========================================================
# Nombres amigables para regiones de AWS (GameLift) y Azure (PlayFab)
$RegionNames = @{
    'us-east-1'='EE.UU. Este (Virginia)'; 'us-east-2'='EE.UU. Este (Ohio)'; 'us-west-1'='EE.UU. Oeste (California)'
    'us-west-2'='EE.UU. Oeste (Oregón)'; 'ca-central-1'='Canadá'; 'mx-central-1'='México'; 'sa-east-1'='Brasil (São Paulo)'
    'eu-west-1'='Europa (Irlanda)'; 'eu-west-2'='Europa (Londres)'; 'eu-west-3'='Europa (París)'
    'eu-central-1'='Europa (Fráncfort)'; 'eu-north-1'='Europa (Estocolmo)'; 'ap-northeast-1'='Japón (Tokio)'
    'ap-northeast-2'='Corea (Seúl)'; 'ap-east-1'='Hong Kong'; 'ap-southeast-1'='Singapur'
    'ap-southeast-2'='Australia (Sídney)'; 'ap-south-1'='India (Bombay)'; 'me-south-1'='Medio Oriente (Baréin)'
    'me-central-1'='Emiratos Árabes'; 'af-south-1'='Sudáfrica (Ciudad del Cabo)'
    'eastus'='EE.UU. Este'; 'centralus'='EE.UU. Centro'; 'southcentralus'='EE.UU. Centro-Sur (Texas)'
    'westus'='EE.UU. Oeste'; 'brazilsouth'='Brasil'; 'northeurope'='Europa Norte'; 'westeurope'='Europa Oeste'
    'eastasia'='Asia Este'; 'southeastasia'='Asia Sudeste'; 'australiaeast'='Australia'; 'japaneast'='Japón'
    'southafricanorth'='Sudáfrica'; 'uaenorth'='Emiratos Árabes'
}
# Lista de respaldo si el archivo no trae la lista de regiones
$FallbackDataCenters = @('default','GameLift-US-East-1','GameLift-US-East-2','GameLift-US-West-1','GameLift-US-West-2',
    'GameLift-SA-East-1','GameLift-EU-West-1','GameLift-EU-Central-1','GameLift-AP-Northeast-1',
    'GameLift-AP-Southeast-1','GameLift-AP-Southeast-2','GameLift-ME-South-1','GameLift-AF-South-1')

function Get-AwsRegion([string]$value) {
    $m = [regex]::Match($value, '(?i)gamelift[-_/ ]*([a-z]{2}-[a-z]+-\d)')
    if ($m.Success) { return $m.Groups[1].Value.ToLower() }
    return $null
}
function Get-DataCenterLabel([string]$value) {
    if ($value -eq 'default') { return 'Automático (según ping)' }
    $aws = Get-AwsRegion $value
    if ($aws) { if ($RegionNames.ContainsKey($aws)) { return "$($RegionNames[$aws])  ·  GameLift" } else { return "$aws  ·  GameLift" } }
    $az = ($value -replace '(?i)^playfab/', '').ToLower()
    if ($RegionNames.ContainsKey($az)) { return "$($RegionNames[$az])  ·  PlayFab" }
    return $value
}

function Find-R6Profiles {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $roots = @(
        (Join-Path $docs 'My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'Documents\My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'OneDrive\Documents\My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'OneDrive\Documentos\My Games\Rainbow Six - Siege')
    ) | Select-Object -Unique
    $found = @()
    foreach ($r in $roots) {
        if (Test-Path $r) {
            Get-ChildItem -Path $r -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $ini = Join-Path $_.FullName 'GameSettings.ini'
                if (Test-Path $ini) { $found += $ini }
            }
        }
    }
    return $found | Select-Object -Unique
}
function Get-DataCenter([string]$ini) {
    $m = Select-String -Path $ini -Pattern '^\s*DataCenterHint\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($m) { return $m.Matches[0].Groups[1].Value.Trim() }
    return $null
}
# Lee la lista de regiones que el propio juego escribe como comentarios (;DataCenterHint => ...)
function Get-DataCenterOptions([string]$ini) {
    $opts = New-Object 'System.Collections.Generic.List[string]'
    $lines = [IO.File]::ReadAllLines($ini)
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*;\s*DataCenterHint') { $start = $i; break } }
    if ($start -ge 0) {
        for ($i = $start + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -notmatch '^\s*;') { break }
            $v = ($lines[$i] -replace '^\s*;\s*', '') -replace '\(.*\)', ''
            $v = ($v.Trim() -split '\s+')[0]
            if ($v -and -not $opts.Contains($v)) { $opts.Add($v) }
        }
    }
    if ($opts.Count -eq 0) { foreach ($v in $FallbackDataCenters) { $opts.Add($v) } }
    if (-not $opts.Contains('default')) { $opts.Insert(0, 'default') }
    $cur = Get-DataCenter $ini
    if ($cur -and -not $opts.Contains($cur)) { $opts.Add($cur) }
    return $opts
}
function Set-DataCenter([string]$ini, [string]$value) {
    $bytes = [IO.File]::ReadAllBytes($ini)
    $enc = New-Object System.Text.UTF8Encoding($false)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = [System.Text.Encoding]::Unicode }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($true) }
    $text = [IO.File]::ReadAllText($ini)

    $bak = "$ini.respaldo"
    if (-not (Test-Path $bak)) { Copy-Item $ini $bak }

    $nl = "`n"; if ($text -match "`r`n") { $nl = "`r`n" }
    if ($text -match '(?m)^\s*DataCenterHint\s*=') {
        $rx = New-Object System.Text.RegularExpressions.Regex('(?m)^(\s*DataCenterHint\s*=)[^\r\n]*')
        $text = $rx.Replace($text, { param($m) $m.Groups[1].Value + $value }, 1)
    } elseif ($text -match '(?m)^\[ONLINE\]') {
        $rx = New-Object System.Text.RegularExpressions.Regex('(?m)^\[ONLINE\][ \t]*(?=\r?$)')
        $text = $rx.Replace($text, "[ONLINE]$($nl)DataCenterHint=$value", 1)
    } else {
        $text = $text + "$nl[ONLINE]$($nl)DataCenterHint=$value$nl"
    }
    $fi = Get-Item $ini
    $ro = $fi.IsReadOnly
    if ($ro) { $fi.IsReadOnly = $false }
    [IO.File]::WriteAllText($ini, $text, $enc)
    if ($ro) { $fi.IsReadOnly = $true }
    return $value
}

# Latencia a un servidor GameLift: tiempo de conexión TCP al endpoint regional de AWS (≈ ping)
function Measure-RegionPing([string]$region) {
    $hostName = "gamelift.$region.amazonaws.com"
    try { $ip = [System.Net.Dns]::GetHostAddresses($hostName) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1 }
    catch { return $null }
    if (-not $ip) { return $null }
    $best = $null
    for ($i = 0; $i -lt 4; $i++) {
        $c = New-Object System.Net.Sockets.TcpClient
        try {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $t = $c.ConnectAsync($ip, 443)
            $done = $t.Wait(1500)
            $sw.Stop()
            if ($done -and $c.Connected) {
                $ms = $sw.Elapsed.TotalMilliseconds
                if ($null -eq $best -or $ms -lt $best) { $best = $ms }
            }
        } catch {} finally { $c.Close() }
        [System.Windows.Forms.Application]::DoEvents()
    }
    if ($null -eq $best) { return $null }
    return [math]::Round($best, 0)
}

# ==========================================================
#  CONFIGURACIONES DE PROFESIONALES
#  Fuente: prosettings.net (consultado el 27 dic 2026). $null = dato no publicado (no se toca).
# ==========================================================
$QualityMap = @{ 'Off'=0; 'Low'=0; 'Medium'=1; 'High'=2; 'Very High'=3; 'Ultra'=4 }
$FilterMap  = @{ 'Linear'=0; 'Anisotropic 2x'=1; 'Anisotropic 4x'=2; 'Anisotropic 8x'=3; 'Anisotropic 16x'=4 }
$AAMap      = @{ 'Off'=0; 'T-AA'=1 }
$GfxNames = [ordered]@{
    Texture='Calidad de texturas'; TextureFiltering='Filtrado de texturas'; Geometry='Calidad LOD'
    Lighting='Calidad de sombreado'; Shadow='Calidad de sombras'; Reflection='Calidad de reflejos'
    VFX='Calidad de efectos (VFX)'; AO='Oclusión ambiental'; LensEffects='Efectos de lente'
    DOF='Profundidad de campo al apuntar'; AntiAliasing='Antialiasing'
}
# Magnificación del sitio web -> claves del GameSettings.ini
$AdsKeys = [ordered]@{
    '1x'   = @('ADSMouseSensitivity1x')
    '2.5x' = @('ADSMouseSensitivity2xHalf')
    '3.5x' = @('ADSMouseSensitivity3x', 'ADSMouseSensitivity4x')
    '5x'   = @('ADSMouseSensitivity5x')
    '12x'  = @('ADSMouseSensitivity12x')
}

$Pros = @(
    [ordered]@{ Name='Spoit'; Team='Shopify Rebellion'; Updated='7 dic 2026'
        DPI=1600; Hz=2000; Sens=60; Mult=0.001; WinSens=6
        ADS=[ordered]@{ '1x'=35; '2.5x'=65; '3.5x'=75; '5x'=85; '12x'=90 }
        Res='1920x1080'; Aspect='3:2'; FOV=89; Brightness=60; Reflex=1; RenderScaling=25
        Gfx=[ordered]@{ Texture='Low'; TextureFiltering='Linear'; Geometry='Low'; Lighting='Low'; Shadow='Medium'; Reflection='Low'; VFX='Low'; AO='Off'; LensEffects='Off'; DOF='Off'; AntiAliasing='Off' } },
    [ordered]@{ Name='Shaiiko'; Team='Team BDS'; Updated='dic 2026'
        DPI=400; Hz=2000; Sens=12; Mult=0.02; WinSens=6
        ADS=[ordered]@{ '1x'=35; '2.5x'=61 }
        Res='1920x1080'; Aspect='4:3'; FOV=84; Brightness=51; Reflex=2; RenderScaling=25
        Gfx=[ordered]@{ Texture='Low'; TextureFiltering='Linear'; Geometry='Low'; Lighting='Low'; Shadow='High'; Reflection='Low'; VFX='Low'; AO='Off'; LensEffects='Off'; DOF='Off'; AntiAliasing='Off' } },
    [ordered]@{ Name='Beaulo'; Team='Retirado'; Updated='dic 2026'
        DPI=800; Hz=2000; Sens=38; Mult=0.002; WinSens=6
        ADS=[ordered]@{ '1x'=58; '2.5x'=100; '3.5x'=110; '5x'=105; '12x'=161 }
        Res='2560x1440'; Aspect='4:3'; FOV=90; Brightness=60; Reflex=$null; RenderScaling=50
        Gfx=[ordered]@{ Texture='Very High'; TextureFiltering='Linear'; Geometry='Low'; Lighting='Low'; Shadow='Low'; Reflection='Low'; VFX='Low'; DOF='Off'; AntiAliasing='Off' } },
    [ordered]@{ Name='Pengu'; Team='Creador de contenido'; Updated='9 oct 2026'
        DPI=1600; Hz=1000; Sens=2; Mult=0.02; WinSens=6
        ADS=[ordered]@{ '1x'=58; '2.5x'=102; '3.5x'=103 }
        Res='1920x1080'; Aspect='16:10'; FOV=85; Brightness=$null; Reflex=$null; RenderScaling=$null
        Gfx=[ordered]@{ Texture='Medium'; TextureFiltering='Anisotropic 8x'; Geometry='Medium'; Lighting='Medium'; Shadow='Medium'; Reflection='Medium'; DOF='Off'; AntiAliasing='T-AA' } },
    [ordered]@{ Name='Bullet1'; Team='Dplus KIA'; Updated='2 dic 2026'
        DPI=400; Hz=1000; Sens=10; Mult=0.02; WinSens=6
        ADS=[ordered]@{ '1x'=31; '2.5x'=55; '3.5x'=55; '5x'=55; '12x'=55 }
        Res='1920x1080'; Aspect='4:3'; FOV=84; Brightness=50; Reflex=$null; RenderScaling=$null
        Gfx=[ordered]@{} }
)

function Format-Inv([string]$fmt, $v) { return [string]::Format([Globalization.CultureInfo]::InvariantCulture, $fmt, $v) }

# Misma sensibilidad real (cm/360) con otro DPI: ajusta slider y, si hace falta, el multiplicador.
function Convert-Sens([double]$sens, [double]$mult, [int]$proDpi, [int]$myDpi) {
    $eff = $sens * $mult * $proDpi
    $cands = @($mult, 0.002, 0.0025, 0.005, 0.01, 0.02, 0.001) | Select-Object -Unique
    $best = $null
    foreach ($m in $cands) {
        $s = [math]::Round($eff / ($m * $myDpi))
        if ($s -lt 1 -or $s -gt 100) { continue }
        $err = [math]::Abs($s * $m * $myDpi - $eff) / $eff
        if ($err -le 0.015) { return [pscustomobject]@{ Sens=[int]$s; Mult=$m; Err=$err } }
        if ($null -eq $best -or $err -lt $best.Err) { $best = [pscustomobject]@{ Sens=[int]$s; Mult=$m; Err=$err } }
    }
    if ($best) { return $best }
    return [pscustomobject]@{ Sens=[int]$sens; Mult=$mult; Err=1 }
}

# Cambia claves existentes del .ini (no inventa claves nuevas). Section '*' = cualquier sección.
function Set-IniKeys([string]$ini, $changes) {
    $bytes = [IO.File]::ReadAllBytes($ini)
    $enc = New-Object System.Text.UTF8Encoding($false)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = [System.Text.Encoding]::Unicode }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($true) }
    $text = [IO.File]::ReadAllText($ini)
    $nl = "`n"; if ($text -match "`r`n") { $nl = "`r`n" }
    $lines = $text -split "\r?\n"
    $section = ''
    $done = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l -match '^\s*\[([^\]]+)\]') { $section = $Matches[1].Trim(); continue }
        if ($l -match '^\s*;') { continue }
        if ($l -match '^\s*([^=;\s]+)\s*=') {
            $k = $Matches[1]
            foreach ($c in $changes) {
                if ($c.Key -eq $k -and ($c.Section -eq '*' -or $c.Section -eq $section)) {
                    $lines[$i] = "$k=$($c.Value)"
                    $done[$c.Key] = $true
                }
            }
        }
    }
    $fi = Get-Item $ini
    $ro = $fi.IsReadOnly
    if ($ro) { $fi.IsReadOnly = $false }
    [IO.File]::WriteAllText($ini, ($lines -join $nl), $enc)
    if ($ro) { $fi.IsReadOnly = $true }
    $applied = @($changes | Where-Object { $done.ContainsKey($_.Key) })
    $skipped = @($changes | Where-Object { -not $done.ContainsKey($_.Key) })
    return [pscustomobject]@{ Applied = $applied; Skipped = $skipped }
}

function Get-ProChanges($pro, [int]$myDpi, [bool]$adapt, [bool]$doSens, [bool]$doFov, [bool]$doGfx, [bool]$doDisplay, [bool]$doRes = $false) {
    $ch = New-Object System.Collections.ArrayList
    function Add-Ch($sec, $key, $val, $label) { [void]$ch.Add([pscustomobject]@{ Section=$sec; Key=$key; Value=$val; Label=$label }) }
    if ($doSens) {
        $sens = $pro.Sens; $mult = $pro.Mult
        if ($adapt -and $myDpi -gt 0 -and $myDpi -ne $pro.DPI) {
            $cv = Convert-Sens $pro.Sens $pro.Mult $pro.DPI $myDpi
            $sens = $cv.Sens; $mult = $cv.Mult
        }
        Add-Ch '*' 'MouseYawSensitivity' $sens "Sensibilidad horizontal = $sens"
        Add-Ch '*' 'MousePitchSensitivity' $sens "Sensibilidad vertical = $sens"
        Add-Ch '*' 'MouseSensitivityMultiplierUnit' (Format-Inv '{0:F6}' $mult) ("Multiplicador = " + (Format-Inv '{0}' $mult))
        if ($pro.ADS.Count -gt 0) {
            Add-Ch '*' 'ADSMouseUseSpecific' 1 'ADS avanzado (por mira) = activado'
            foreach ($mag in $pro.ADS.Keys) {
                foreach ($k in $AdsKeys[$mag]) { Add-Ch '*' $k $pro.ADS[$mag] "ADS $mag = $($pro.ADS[$mag])" }
            }
        }
    }
    if ($doFov -and $pro.FOV) { Add-Ch '*' 'DefaultFOV' (Format-Inv '{0:F6}' ([double]$pro.FOV)) "Campo de visión = $($pro.FOV)" }
    if ($doDisplay) {
        Add-Ch 'DISPLAY_SETTINGS' 'WindowMode' 0 'Pantalla completa'
        Add-Ch 'DISPLAY_SETTINGS' 'VSync' 0 'VSync desactivado'
        Add-Ch 'DISPLAY_SETTINGS' 'UseLetterbox' 0 'Letterbox desactivado'
        if ($null -ne $pro.Reflex) { Add-Ch '*' 'NVReflex' $pro.Reflex ("NVIDIA Reflex = " + @('Off','On','On + Boost')[$pro.Reflex]) }
        $asp = $script:Learned["aspect|$($pro.Aspect)"]
        if ($asp) { foreach ($c in $asp.Changes) { Add-Ch $c.Section $c.Key $c.Value "Relación de aspecto $($pro.Aspect) (aprendida)" } }
        if ($pro.Brightness) { $lv = Get-LearnedValue 'brightness' $pro.Brightness; if ($lv) { Add-Ch $lv.Section $lv.Key $lv.Value "Brillo = $($pro.Brightness) (aprendido)" } }
        if ($pro.RenderScaling) { $lv = Get-LearnedValue 'render' $pro.RenderScaling; if ($lv) { Add-Ch $lv.Section $lv.Key $lv.Value "Render scaling = $($pro.RenderScaling) (aprendido)" } }
    }
    if ($doRes) {
        $m = Get-BestNative
        if ($m) {
            Add-Ch 'DISPLAY_SETTINGS' 'ResolutionWidth' $m.W "Resolución nativa $($m.W)x$($m.H)"
            Add-Ch 'DISPLAY_SETTINGS' 'ResolutionHeight' $m.H "Alto $($m.H)"
            Add-Ch 'DISPLAY_SETTINGS' 'RefreshRate' (Format-Inv '{0:F6}' ([double]$m.Hz)) "Frecuencia $($m.Hz) Hz"
            Add-Ch 'DISPLAY_SETTINGS' 'WindowMode' 0 'Pantalla completa'
        }
    }
    if ($doGfx -and $pro.Gfx.Count -gt 0) {
        Add-Ch 'QUALITY' 'OverallQualityLevelName' 'Custom' 'Calidad general = Personalizada'
        foreach ($k in $pro.Gfx.Keys) {
            $v = $pro.Gfx[$k]
            $map = $QualityMap
            if ($k -eq 'TextureFiltering') { $map = $FilterMap }
            if ($k -eq 'AntiAliasing') { $map = $AAMap }
            if ($map.ContainsKey($v)) { Add-Ch 'CUSTOM_QUALITY' $k $map[$v] "$($GfxNames[$k]) = $v" }
        }
    }
    return $ch
}

function Get-ProText($pro, [int]$myDpi, [bool]$adapt) {
    $nl = "`r`n"
    $t  = "$($pro.Name.ToUpper())  ·  $($pro.Team)$nl"
    $t += "Datos de prosettings.net (actualizado: $($pro.Updated))$nl$nl"
    $t += "MOUSE$nl"
    $t += "  DPI $($pro.DPI)  ·  $($pro.Hz) Hz  ·  Windows $($pro.WinSens)/11$nl"
    $t += "  Sensibilidad H/V: $($pro.Sens) / $($pro.Sens)  ·  Multiplicador " + (Format-Inv '{0}' $pro.Mult) + $nl
    $edpi = [math]::Round($pro.Sens * $pro.Mult / 0.02 * $pro.DPI)
    $t += "  Sensibilidad efectiva (eDPI equivalente a 0.02): $edpi$nl"
    if ($pro.ADS.Count -gt 0) { $t += "  ADS: " + (($pro.ADS.Keys | ForEach-Object { "$_ = $($pro.ADS[$_])" }) -join '  ·  ') + $nl }
    if ($adapt -and $myDpi -gt 0 -and $myDpi -ne $pro.DPI) {
        $cv = Convert-Sens $pro.Sens $pro.Mult $pro.DPI $myDpi
        $t += "  >> Con TU mouse a $myDpi DPI se pondrá: $($cv.Sens) / $($cv.Sens) con multiplicador " + (Format-Inv '{0}' $cv.Mult) + $nl
        $t += "     (se siente igual que el de $($pro.Name); diferencia " + (Format-Inv '{0:P1}' $cv.Err) + ")$nl"
    }
    $t += "$($nl)PANTALLA$nl"
    $t += "  Resolución $($pro.Res)  ·  Relación $($pro.Aspect)  ·  FOV $($pro.FOV)$nl"
    $br = 'no publicado'; if ($pro.Brightness) { $br = $pro.Brightness }
    $rs = 'no publicado'; if ($pro.RenderScaling) { $rs = $pro.RenderScaling }
    $t += "  Brillo $br  ·  Render scaling $rs$nl"
    $t += "$($nl)GRÁFICOS$nl"
    if ($pro.Gfx.Count -eq 0) { $t += "  No publicados (solo se copian mouse y FOV).$nl" }
    foreach ($k in $pro.Gfx.Keys) { $t += ("  {0,-34} {1}" -f $GfxNames[$k], $pro.Gfx[$k]) + $nl }
    $t += "$($nl)HAZLO A MANO$nl"
    $t += "  · DPI y Hz: en el software de tu mouse (la sección Mouse/Res. lo abre).$nl"
    $pend = @()
    if (-not $script:Learned["aspect|$($pro.Aspect)"]) { $pend += "relación de aspecto $($pro.Aspect)" }
    if ($pro.Brightness -and -not $script:Learned['brightness']) { $pend += 'brillo' }
    if ($pro.RenderScaling -and -not $script:Learned['render']) { $pend += 'render scaling' }
    if ($pend.Count -gt 0) { $t += "  · En el juego: " + ($pend -join ', ') + " (o enséñaselos a la app en la sección Mouse/Res. y se pondrán solos).$nl" }
    if ($pro.Aspect -ne '16:9') { $t += "  · Estirado: en R6 NO hace falta resolución personalizada. Usa tu resolución nativa y el juego estira a $($pro.Aspect).$nl" }
    $t += "  · Teclas: $($pro.Name) no publica sus controles; los de R6 se cambian dentro del juego.$nl"
    return $t
}

function Set-WindowsMouse6 {
    $p = 'HKCU:\Control Panel\Mouse'
    Set-RegValue $p 'MouseSensitivity' '10' 'String'   # 10 = la 6ª muesca de 11
    Set-RegValue $p 'MouseSpeed' '0' 'String'          # sin "Mejorar precisión del puntero"
    Set-RegValue $p 'MouseThreshold1' '0' 'String'
    Set-RegValue $p 'MouseThreshold2' '0' 'String'
    try {
        if (-not ('R6PB.Spi' -as [type])) {
            Add-Type -Namespace R6PB -Name Spi -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, int[] c, uint d);
[DllImport("user32.dll", EntryPoint="SystemParametersInfo")] public static extern bool SystemParametersInfoPtr(uint a, uint b, IntPtr c, uint d);
'@
        }
        [void][R6PB.Spi]::SystemParametersInfo(0x0004, 0, [int[]](0, 0, 0), 3)        # aceleración apagada
        [void][R6PB.Spi]::SystemParametersInfoPtr(0x0071, 0, [IntPtr]10, 3)           # velocidad 6/11
    } catch {}
    Log '  Mouse de Windows: 6/11 y sin aceleración (Mejorar precisión del puntero = apagado).'
}

# ==========================================================
#  MOUSE, RESOLUCIÓN ESTIRADA Y "APRENDER DE MI JUEGO"
# ==========================================================

# ---- Detección del mouse ----
$MouseBrands = @(
    @{ Vid='046D'; Name='Logitech';    Soft='Logitech G HUB';  Paths=@("$env:ProgramFiles\LGHUB\lghub.exe") },
    @{ Vid='1532'; Name='Razer';       Soft='Razer Synapse';   Paths=@("$env:ProgramFiles\Razer\RazerAppEngine\RazerAppEngine.exe", "${env:ProgramFiles(x86)}\Razer\Synapse3\WPFUI\Framework\Razer Synapse 3 Host\Razer Synapse 3.exe") },
    @{ Vid='1038'; Name='SteelSeries'; Soft='SteelSeries GG';  Paths=@("$env:ProgramFiles\SteelSeries\GG\SteelSeriesGG.exe") },
    @{ Vid='1B1C'; Name='Corsair';     Soft='Corsair iCUE';    Paths=@("$env:ProgramFiles\Corsair\Corsair iCUE5 Software\iCUE.exe", "$env:ProgramFiles\Corsair\CORSAIR iCUE 4 Software\iCUE.exe") },
    @{ Vid='0B05'; Name='ASUS ROG';    Soft='Armoury Crate';   Paths=@() },
    @{ Vid='0951'; Name='HyperX';      Soft='HyperX NGENUITY'; Paths=@() },
    @{ Vid='03F0'; Name='HyperX (HP)'; Soft='HyperX NGENUITY'; Paths=@() },
    @{ Vid='1AF3'; Name='ZOWIE';       Soft='';                Paths=@() }
)
$MouseNameBrands = @(
    @{ Match='Lamzu';     Name='Lamzu';      Soft='Lamzu web driver' },
    @{ Match='Pulsar';    Name='Pulsar';     Soft='Pulsar Fusion web driver' },
    @{ Match='Finalmouse';Name='Finalmouse'; Soft='Finalmouse Xpanel' },
    @{ Match='Endgame';   Name='Endgame Gear'; Soft='Endgame Gear software' },
    @{ Match='Glorious';  Name='Glorious';   Soft='Glorious CORE' },
    @{ Match='Vaxee';     Name='VAXEE';      Soft='VAXEE software' },
    @{ Match='Ninjutso';  Name='Ninjutso';   Soft='Ninjutso web driver' }
)

function Get-MyMice {
    $found = @{}
    $devs = @(Get-PnpDevice -Class Mouse -PresentOnly -ErrorAction SilentlyContinue) + @(Get-PnpDevice -Class HIDClass -PresentOnly -ErrorAction SilentlyContinue)
    foreach ($d in $devs) {
        $text = "$($d.FriendlyName) $($d.Manufacturer)"
        $vid = $null
        if ($d.InstanceId -match 'VID[_&](?:0002)?([0-9A-Fa-f]{4})') { $vid = $Matches[1].ToUpper() }
        $brand = $null
        foreach ($b in $MouseNameBrands) { if ($text -match $b.Match) { $brand = @{ Name=$b.Name; Soft=$b.Soft; Paths=@(); Vid=$vid } } }
        if (-not $brand -and $vid -and $d.Class -eq 'Mouse') {
            foreach ($b in $MouseBrands) { if ($b.Vid -eq $vid) { $brand = $b } }
            if (-not $brand) { $brand = @{ Name="Marca no reconocida (VID $vid)"; Soft=''; Paths=@(); Vid=$vid } }
        }
        if ($brand -and -not $found.ContainsKey($brand.Name)) { $found[$brand.Name] = $brand }
    }
    return @($found.Values)
}

function Open-MouseSoftware($brand) {
    foreach ($p in $brand.Paths) { if (Test-Path $p) { Start-Process $p; Log "  Abriendo $($brand.Soft)"; return } }
    $q = "$($brand.Name) mouse software DPI polling rate"
    if ($brand.Soft) { $q = "$($brand.Soft) descargar" }
    Start-Process ('https://www.google.com/search?q=' + [uri]::EscapeDataString($q))
    Log "  $($brand.Soft) no está instalado; abrí la búsqueda para descargarlo."
}

# ---- Resoluciones del monitor ----
if (-not ('R6PB.Disp' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Collections.Generic;
namespace R6PB {
  public class Disp {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE {
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
      public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra; public int dmFields;
      public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
      public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
      public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
      public int dmDisplayFlags; public int dmDisplayFrequency;
      public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
      public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
    }
    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    public static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
    public static List<int[]> Modes() {
      var l = new List<int[]>(); var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      for (int i = 0; EnumDisplaySettings(null, i, ref dm); i++) l.Add(new int[] { dm.dmPelsWidth, dm.dmPelsHeight, dm.dmDisplayFrequency, dm.dmBitsPerPel });
      return l;
    }
    public static int[] Current() {
      var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      EnumDisplaySettings(null, -1, ref dm);
      return new int[] { dm.dmPelsWidth, dm.dmPelsHeight, dm.dmDisplayFrequency };
    }
  }
}
'@ -ErrorAction SilentlyContinue
}
$AspectRatios = [ordered]@{ '4:3' = 4/3; '5:4' = 5/4; '3:2' = 3/2; '16:10' = 16/10 }

function Get-NativeMode {
    try { $c = [R6PB.Disp]::Current(); return [pscustomobject]@{ W=$c[0]; H=$c[1]; Hz=$c[2] } } catch { return $null }
}
# Resoluciones del monitor con esa relación de aspecto (mayor Hz de cada una), de la más alta a la más baja
function Get-AspectModes([string]$aspect) {
    $ratio = $AspectRatios[$aspect]
    if (-not $ratio) { return @() }
    $nat = Get-NativeMode
    $res = @{}
    try {
        foreach ($m in [R6PB.Disp]::Modes()) {
            if ($m[3] -lt 32 -or $m[1] -le 0) { continue }
            if ([math]::Abs(($m[0] / $m[1]) - $ratio) -gt 0.01) { continue }
            if ($nat -and $m[1] -gt $nat.H) { continue }
            $k = "$($m[0])x$($m[1])"
            if (-not $res.ContainsKey($k) -or $res[$k].Hz -lt $m[2]) { $res[$k] = [pscustomobject]@{ Aspect=$aspect; W=$m[0]; H=$m[1]; Hz=$m[2] } }
        }
    } catch {}
    return @($res.Values | Sort-Object H -Descending)
}
function Get-BestNative {
    $nat = Get-NativeMode
    if (-not $nat) { return $null }
    $hz = $nat.Hz
    try { foreach ($m in [R6PB.Disp]::Modes()) { if ($m[0] -eq $nat.W -and $m[1] -eq $nat.H -and $m[2] -gt $hz) { $hz = $m[2] } } } catch {}
    return [pscustomobject]@{ W=$nat.W; H=$nat.H; Hz=$hz }
}
function Get-StretchMode([string]$aspect) { return (Get-AspectModes $aspect | Select-Object -First 1) }
function Get-SuggestedStretch([string]$aspect) {
    $nat = Get-NativeMode; $ratio = $AspectRatios[$aspect]
    if (-not $nat -or -not $ratio) { return $null }
    return "$([int][math]::Round($nat.H * $ratio))x$($nat.H)"
}

# ---- Aprender de mi juego ----
$LearnFile = Join-Path $AppDir 'aprendido.json'
$script:Learned = @{}
if (Test-Path $LearnFile) {
    try { $raw = Get-Content $LearnFile -Raw | ConvertFrom-Json; foreach ($p in $raw.PSObject.Properties) { $script:Learned[$p.Name] = $p.Value } } catch {}
}
function Save-Learned { $script:Learned | ConvertTo-Json -Depth 6 | Set-Content -Path $LearnFile -Encoding UTF8 }

$LearnItems = @(
    @{ Id='aspect|4:3';   Label='Relación de aspecto 4:3';   Kind='enum'; Option='Relación de aspecto'; Target='4:3';  Hint='Aspect' },
    @{ Id='aspect|3:2';   Label='Relación de aspecto 3:2';   Kind='enum'; Option='Relación de aspecto'; Target='3:2';  Hint='Aspect' },
    @{ Id='aspect|16:10'; Label='Relación de aspecto 16:10'; Kind='enum'; Option='Relación de aspecto'; Target='16:10'; Hint='Aspect' },
    @{ Id='aspect|5:4';   Label='Relación de aspecto 5:4';   Kind='enum'; Option='Relación de aspecto'; Target='5:4';  Hint='Aspect' },
    @{ Id='brightness';   Label='Brillo';                    Kind='num';  Option='Brillo';              Hint='Bright|Gamma' },
    @{ Id='render';       Label='Render scaling';            Kind='num';  Option='Render scaling (escalado de renderizado)'; Hint='Render|Scal' }
)

function Get-IniMap([string]$ini) {
    $map = @{}; $sec = ''
    foreach ($l in [IO.File]::ReadAllLines($ini)) {
        if ($l -match '^\s*\[([^\]]+)\]') { $sec = $Matches[1].Trim(); continue }
        if ($l -match '^\s*;') { continue }
        if ($l -match '^\s*([^=;\s]+)\s*=(.*)$') { $map["$sec|$($Matches[1])"] = $Matches[2].Trim() }
    }
    return $map
}
# Compara dos fotos del archivo y guarda qué clave cambió. Devuelve texto con el resultado.
function Complete-Learn($item, $before, $after, [double]$gameValue) {
    $diff = @()
    foreach ($k in $after.Keys) {
        $sec = ($k -split '\|')[0]
        if ($sec -match 'HARDWARE_INFO|READ_ONLY') { continue }
        if ($k -match 'InitialWindowPosition') { continue }
        if (-not $before.ContainsKey($k) -or $before[$k] -ne $after[$k]) {
            $diff += [pscustomobject]@{ Section=$sec; Key=($k -split '\|', 2)[1]; Value=$after[$k] }
        }
    }
    if ($diff.Count -eq 0) { return @{ Ok=$false; Msg="No cambió nada en el archivo.`n`nSi esa opción ya tenía ese valor, ponla en otro, cierra el juego, y vuelve a empezar." } }
    $cand = @($diff | Where-Object { $_.Key -match $item.Hint })
    if ($cand.Count -eq 0 -and $diff.Count -eq 1) { $cand = $diff }
    if ($cand.Count -eq 0) {
        $list = ($diff | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', '
        return @{ Ok=$false; Msg="Cambiaron varias cosas y no sé cuál es '$($item.Option)': $list`n`nVuelve a intentarlo cambiando SOLO esa opción." }
    }
    if ($item.Kind -eq 'enum') {
        $script:Learned[$item.Id] = [pscustomobject]@{ Changes = @($cand | ForEach-Object { [pscustomobject]@{ Section=$_.Section; Key=$_.Key; Value=$_.Value } }) }
        Save-Learned
        return @{ Ok=$true; Msg="Aprendido: $($item.Label) = " + (($cand | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ') }
    }
    $c = $cand[0]
    $v = 0.0
    if (-not [double]::TryParse($c.Value, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) {
        return @{ Ok=$false; Msg="La clave $($c.Key) cambió a '$($c.Value)', que no es un número. No se guardó." }
    }
    $script:Learned[$item.Id] = [pscustomobject]@{ Section=$c.Section; Key=$c.Key; Factor=($v / $gameValue); Decimals=($c.Value -match '\.') }
    Save-Learned
    return @{ Ok=$true; Msg="Aprendido: $($item.Label) se guarda en $($c.Key) (en el juego $gameValue = $($c.Value) en el archivo)." }
}
function Get-LearnedValue($id, [double]$gameValue) {
    $l = $script:Learned[$id]
    if (-not $l) { return $null }
    $v = $gameValue * [double]$l.Factor
    $txt = [string]([int][math]::Round($v))
    if ($l.Decimals) { $txt = Format-Inv '{0:F6}' $v }
    return [pscustomobject]@{ Section=$l.Section; Key=$l.Key; Value=$txt }
}

# ==========================================================
#  AUDIO: MODO JUEGO AUTOMÁTICO PARA R6
# ==========================================================
# Puente con el audio de Windows (Core Audio): volumen, salida predeterminada y volumen por app.
$VolCs = @'
using System; using System.Collections.Generic; using System.Globalization; using System.Runtime.InteropServices;
namespace R6PBA {
  [StructLayout(LayoutKind.Sequential)] struct PROPERTYKEY { public Guid fmtid; public int pid; }
  [StructLayout(LayoutKind.Explicit)] struct PROPVARIANT { [FieldOffset(0)] public short vt; [FieldOffset(8)] public IntPtr p; [FieldOffset(16)] public IntPtr p2; }

  [ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPropertyStore {
    [PreserveSig] int GetCount(out int c);
    [PreserveSig] int GetAt(int i, out PROPERTYKEY k);
    [PreserveSig] int GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
  }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
    [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore ps);
    [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    [PreserveSig] int GetState(out int st);
  }
  [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceCollection {
    [PreserveSig] int GetCount(out int c);
    [PreserveSig] int Item(int i, out IMMDevice d);
  }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection col);
    [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice dev);
  }
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorCom { }

  [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioEndpointVolume {
    [PreserveSig] int RegisterControlChangeNotify(IntPtr n);
    [PreserveSig] int UnregisterControlChangeNotify(IntPtr n);
    [PreserveSig] int GetChannelCount(out int c);
    [PreserveSig] int SetMasterVolumeLevel(float db, ref Guid ctx);
    [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid ctx);
    [PreserveSig] int GetMasterVolumeLevel(out float db);
    [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
  }
  // IPolicyConfig (interfaz interna de Windows 7-11 usada por los programas que cambian la salida predeterminada)
  [ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPolicyConfig {
    [PreserveSig] int GetMixFormat(IntPtr a, IntPtr b);
    [PreserveSig] int GetDeviceFormat(IntPtr a, int b, IntPtr c);
    [PreserveSig] int ResetDeviceFormat(IntPtr a);
    [PreserveSig] int SetDeviceFormat(IntPtr a, IntPtr b, IntPtr c);
    [PreserveSig] int GetProcessingPeriod(IntPtr a, int b, IntPtr c, IntPtr d);
    [PreserveSig] int SetProcessingPeriod(IntPtr a, IntPtr b);
    [PreserveSig] int GetShareMode(IntPtr a, IntPtr b);
    [PreserveSig] int SetShareMode(IntPtr a, IntPtr b);
    [PreserveSig] int GetPropertyValue(IntPtr a, IntPtr b, IntPtr c);
    [PreserveSig] int SetPropertyValue(IntPtr a, IntPtr b, IntPtr c);
    [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
  }
  [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class PolicyConfigClient { }

  [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionManager2 {
    [PreserveSig] int GetAudioSessionControl(IntPtr a, int b, IntPtr c);
    [PreserveSig] int GetSimpleAudioVolume(IntPtr a, int b, IntPtr c);
    [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator e);
  }
  [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionEnumerator {
    [PreserveSig] int GetCount(out int c);
    [PreserveSig] int GetSession(int i, out IAudioSessionControl2 s);
  }
  [ComImport, Guid("bfb7ff88-7239-4fc9-8fa2-07c950be9c6d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionControl2 {
    [PreserveSig] int GetState(out int s);
    [PreserveSig] int GetDisplayName(out IntPtr n);
    [PreserveSig] int SetDisplayName(IntPtr n, IntPtr c);
    [PreserveSig] int GetIconPath(out IntPtr p);
    [PreserveSig] int SetIconPath(IntPtr p, IntPtr c);
    [PreserveSig] int GetGroupingParam(out Guid g);
    [PreserveSig] int SetGroupingParam(IntPtr g, IntPtr c);
    [PreserveSig] int RegisterAudioSessionNotification(IntPtr n);
    [PreserveSig] int UnregisterAudioSessionNotification(IntPtr n);
    [PreserveSig] int GetSessionIdentifier(out IntPtr s);
    [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr s);
    [PreserveSig] int GetProcessId(out int pid);
  }
  [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ISimpleAudioVolume {
    [PreserveSig] int SetMasterVolume(float level, ref Guid ctx);
    [PreserveSig] int GetMasterVolume(out float level);
  }

  public static class Vol {
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref PROPVARIANT pv);
    static void Check(int hr) { if (hr < 0) Marshal.ThrowExceptionForHR(hr); }
    static IMMDeviceEnumerator En() { return (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom()); }
    static IMMDevice Def() { IMMDevice d; Check(En().GetDefaultAudioEndpoint(0, 1, out d)); return d; }
    static object Act(IMMDevice d, Guid iid) { object o; Check(d.Activate(ref iid, 23, IntPtr.Zero, out o)); return o; }
    static IAudioEndpointVolume Ep() { return (IAudioEndpointVolume)Act(Def(), typeof(IAudioEndpointVolume).GUID); }

    public static float Get() { float v; Check(Ep().GetMasterVolumeLevelScalar(out v)); return v; }
    public static void Set(float v) { Guid g = Guid.Empty; Check(Ep().SetMasterVolumeLevelScalar(Math.Max(0f, Math.Min(1f, v)), ref g)); }
    public static string DefaultId() { string id; Check(Def().GetId(out id)); return id; }

    static string Name(IMMDevice d) {
      IPropertyStore ps;
      if (d.OpenPropertyStore(0, out ps) < 0 || ps == null) return "";
      PROPERTYKEY k = new PROPERTYKEY(); k.fmtid = new Guid("a45c254e-df1c-4efd-8020-67d146a850e0"); k.pid = 14;
      PROPVARIANT v;
      if (ps.GetValue(ref k, out v) < 0) return "";
      string s = (v.vt == 31 && v.p != IntPtr.Zero) ? Marshal.PtrToStringUni(v.p) : "";
      PropVariantClear(ref v);
      return s;
    }
    // Salidas activas: "id|nombre"
    public static string[] Devices() {
      IMMDeviceCollection c; Check(En().EnumAudioEndpoints(0, 1, out c));
      int n; Check(c.GetCount(out n));
      List<string> l = new List<string>();
      for (int i = 0; i < n; i++) {
        IMMDevice d; if (c.Item(i, out d) < 0 || d == null) continue;
        string id; if (d.GetId(out id) < 0) continue;
        l.Add(id + "|" + Name(d));
      }
      return l.ToArray();
    }
    public static void SetDefault(string id) {
      IPolicyConfig p = (IPolicyConfig)(new PolicyConfigClient());
      Check(p.SetDefaultEndpoint(id, 0));   // consola (juegos)
      Check(p.SetDefaultEndpoint(id, 1));   // multimedia
    }
    // Volumen de cada app que suena en la salida predeterminada: "pid|volumen"
    public static string[] Sessions() {
      List<string> l = new List<string>();
      IAudioSessionManager2 m = (IAudioSessionManager2)Act(Def(), typeof(IAudioSessionManager2).GUID);
      IAudioSessionEnumerator e; Check(m.GetSessionEnumerator(out e));
      int n; Check(e.GetCount(out n));
      for (int i = 0; i < n; i++) {
        IAudioSessionControl2 s; if (e.GetSession(i, out s) < 0 || s == null) continue;
        int pid; if (s.GetProcessId(out pid) < 0 || pid == 0) continue;
        ISimpleAudioVolume sv = s as ISimpleAudioVolume; if (sv == null) continue;
        float v; if (sv.GetMasterVolume(out v) < 0) continue;
        l.Add(pid.ToString(CultureInfo.InvariantCulture) + "|" + v.ToString(CultureInfo.InvariantCulture));
      }
      return l.ToArray();
    }
    public static int SetSession(int pid, float vol) {
      int changed = 0;
      IAudioSessionManager2 m = (IAudioSessionManager2)Act(Def(), typeof(IAudioSessionManager2).GUID);
      IAudioSessionEnumerator e; Check(m.GetSessionEnumerator(out e));
      int n; Check(e.GetCount(out n));
      for (int i = 0; i < n; i++) {
        IAudioSessionControl2 s; if (e.GetSession(i, out s) < 0 || s == null) continue;
        int p; if (s.GetProcessId(out p) < 0 || p != pid) continue;
        ISimpleAudioVolume sv = s as ISimpleAudioVolume; if (sv == null) continue;
        Guid g = Guid.Empty; if (sv.SetMasterVolume(Math.Max(0f, Math.Min(1f, vol)), ref g) >= 0) changed++;
      }
      return changed;
    }
  }
}
'@
if (-not ('R6PBA.Vol' -as [type])) { try { Add-Type -TypeDefinition $VolCs -ErrorAction Stop } catch {} }

$AudioFile   = Join-Path $AppDir 'audio.json'
$WatcherFile = Join-Path $AppDir 'R6AudioWatcher.ps1'
$AudioTask   = 'R6PingBooster Audio'
$EapoDir     = Join-Path $env:ProgramFiles 'EqualizerAPO\config'
# Apps de voz que nunca se bajan (necesitas oír a tu equipo)
$VoiceApps   = 'Discord', 'DiscordPTB', 'DiscordCanary', 'TeamSpeak', 'ts3client_win64', 'Mumble', 'RainbowSix', 'RainbowSix_Vulkan', 'RainbowSix_BE'

# Ecualizadores para Equalizer APO. Bajan el retumbe de explosiones y realzan el rango de pasos, recargas y vidrios.
$EqPresets = [ordered]@{
    'Pasos (recomendado)' = @('Preamp: -6 dB', 'Filter: ON LSC Fc 80 Hz Gain -3 dB', 'Filter: ON PK Fc 250 Hz Gain -1.5 dB Q 1.0', 'Filter: ON PK Fc 1500 Hz Gain 2 dB Q 1.0', 'Filter: ON PK Fc 3500 Hz Gain 4 dB Q 1.2', 'Filter: ON PK Fc 6000 Hz Gain 2 dB Q 1.5')
    'Pasos fuerte'        = @('Preamp: -9 dB', 'Filter: ON LSC Fc 80 Hz Gain -5 dB', 'Filter: ON PK Fc 250 Hz Gain -2 dB Q 1.0', 'Filter: ON PK Fc 1500 Hz Gain 3 dB Q 1.0', 'Filter: ON PK Fc 3500 Hz Gain 6 dB Q 1.2', 'Filter: ON PK Fc 6000 Hz Gain 3 dB Q 1.5')
    'Suave'               = @('Preamp: -3 dB', 'Filter: ON LSC Fc 80 Hz Gain -2 dB', 'Filter: ON PK Fc 3500 Hz Gain 2.5 dB Q 1.2', 'Filter: ON PK Fc 6000 Hz Gain 1 dB Q 1.5')
}
function Get-EqText([string]$preset) {
    if (-not $EqPresets.Contains($preset)) { $preset = 'Pasos (recomendado)' }
    return ("# R6 Ping Booster - ecualizador '$preset' para Rainbow Six Siege`r`n" + ($EqPresets[$preset] -join "`r`n") + "`r`n")
}

# Spatial Audio propio (Equalizer APO). Audífonos: mezcla un poco de cada lado en el otro, con el retraso
# natural entre oídos (crossfeed), y agrega reflejos cortos de un cuarto virtual: el sonido se oye "afuera"
# de la cabeza y alrededor. Bocinas: ensancha la imagen estéreo (más lados, mismo centro).
# Rendimiento (0) = casi sin efecto, dirección más nítida. Inmersión (100) = más envolvente.
# Distancia (1-10) = qué tan lejos se oyen las bocinas virtuales (más reflejo, un poco menos de agudos).
function Get-SpatialText([string]$mode, [int]$imm, [int]$dist) {
    $t = [math]::Max(0, [math]::Min(100, $imm)) / 100.0
    $d = [math]::Max(1, [math]::Min(10, $dist))
    $f = { param($v) Format-Inv '{0:0.###}' $v }
    $o = New-Object System.Collections.Generic.List[string]
    if ($mode -eq 'Bocinas') {
        $k = 1 + 0.9 * $t
        $r = (0.02 + 0.015 * $d) * (0.4 + 0.6 * $t)
        $a = 0.5 * (1 + $k); $b = 0.5 * (1 - $k)
        $pre = -20 * [math]::Log10($a + 2 * $r)
        $o.Add("# R6 Ping Booster - Spatial Audio (bocinas) inmersion $imm distancia $d")
        $o.Add("Preamp: $(& $f $pre) dB")
        $o.Add('Copy: EL=L ER=R')
        $o.Add('Channel: EL ER')
        $o.Add("Filter: ON LP Fc $(& $f (7000 - 350 * $d)) Hz")
        $o.Add("Delay: $(& $f (5 + 1.8 * $d)) ms")
        $o.Add('Channel: all')
        $o.Add("Copy: L=$(& $f $a)*L+$(& $f $b)*R+$(& $f $r)*ER R=$(& $f $a)*R+$(& $f $b)*L+$(& $f $r)*EL")
    } else {
        $b = 0.10 + 0.35 * $t
        $r1 = (0.02 + 0.02 * $d) * (0.35 + 0.65 * $t)
        $r2 = $r1 * 0.6
        $dl1 = 4 + 1.6 * $d
        $lp = 7000 - 350 * $d
        $pre = -20 * [math]::Log10(1 + $r1 + $r2) - 0.5
        $bass = -20 * [math]::Log10(1 + $b)
        $o.Add("# R6 Ping Booster - Spatial Audio (audifonos) inmersion $imm distancia $d")
        $o.Add("Preamp: $(& $f $pre) dB")
        $o.Add('Copy: XL=L XR=R EL=L ER=R QL=R QR=L')
        $o.Add('Channel: XL XR')
        $o.Add('Filter: ON LP Fc 700 Hz')
        $o.Add('Delay: 0.3 ms')
        $o.Add('Channel: EL ER')
        $o.Add("Filter: ON LP Fc $(& $f $lp) Hz")
        $o.Add("Delay: $(& $f $dl1) ms")
        $o.Add('Channel: QL QR')
        $o.Add("Filter: ON LP Fc $(& $f ($lp * 0.7)) Hz")
        $o.Add("Delay: $(& $f ($dl1 * 1.7 + 3)) ms")
        $o.Add('Channel: all')
        $o.Add("Copy: L=L+$(& $f $b)*XR+$(& $f $r1)*EL+$(& $f $r2)*QL R=R+$(& $f $b)*XL+$(& $f $r1)*ER+$(& $f $r2)*QR")
        $o.Add('Channel: L R')
        $o.Add("Filter: ON LS Fc 700 Hz Gain $(& $f $bass) dB")
        if ($d -gt 1) { $o.Add("Filter: ON HS Fc 5000 Hz Gain $(& $f (-0.35 * ($d - 1))) dB") }
        $o.Add('Channel: all')
    }
    return (($o -join "`r`n") + "`r`n")
}
# Lo que se activa al abrir R6: ecualizador y/o Spatial Audio
# Potencia de volumen (ganancia antes de todo) y balance izquierda/derecha
function Get-GainText([double]$gain) {
    $gain = [math]::Max(-6.0, [math]::Min(12.0, $gain))
    if ($gain -eq 0) { return '' }
    return ("# R6 Ping Booster - potencia de volumen`r`nPreamp: " + (Format-Inv '{0:0.0}' $gain) + " dB`r`n")
}
function Get-BalanceText([double]$bal) {
    $bal = [math]::Max(-6.0, [math]::Min(6.0, $bal))
    if ($bal -eq 0) { return '' }
    $ch = 'L'; if ($bal -lt 0) { $ch = 'R' }   # negativo = se oye más la izquierda (baja la derecha)
    return ("# R6 Ping Booster - balance`r`nChannel: $ch`r`nPreamp: -" + (Format-Inv '{0:0.0}' ([math]::Abs($bal))) + " dB`r`nChannel: all`r`n")
}
function Get-R6AudioText($c) {
    $txt = Get-GainText ([double]$c.Gain)
    if ($c.UseEQ) { $txt += Get-EqText ([string]$c.EqPreset) }
    if ($c.UseSpatial) { $txt += Get-SpatialText ([string]$c.SpatialMode) ([int]$c.SpatialImm) ([int]$c.SpatialDist) }
    $txt += Get-BalanceText ([double]$c.Balance)
    if (-not $txt) { $txt = "# R6 Ping Booster: sin ecualizador ni Spatial Audio`r`n" }
    return $txt
}
# ¿Equalizer APO está instalado en esta salida? ($null = no se sabe)
function Test-EapoOnDevice([string]$id) {
    if (-not $id) { return $null }
    $guid = ($id -split '\}\.')[-1]
    if ($guid -notmatch '^\{') { $guid = '{' + $guid }
    $k = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render\$guid\FxProperties"
    if (-not (Test-Path $k)) { return $null }
    try {
        $p = Get-ItemProperty $k -ErrorAction Stop
        foreach ($pr in $p.PSObject.Properties) { if ("$($pr.Value)" -match 'EACD2258') { return $true } }
        return $false
    } catch { return $null }
}

function Get-AudioCfg {
    $d = [ordered]@{ GameVolume = 70; UseEQ = $true; EqPreset = 'Pasos (recomendado)'; UseSpatial = $false; SpatialMode = 'Audifonos'; SpatialImm = 25; SpatialDist = 3; Gain = 0.0; Balance = 0.0; Priority = $true; CloseApps = $false; OutputId = ''; OutputName = ''; OthersPct = 30; NoDucking = $true }
    if (Test-Path $AudioFile) {
        try { $j = Get-Content $AudioFile -Raw | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { $d[$p.Name] = $p.Value } } catch {}
    }
    return [pscustomobject]$d
}
function Save-AudioCfg($c) { $c | ConvertTo-Json | Set-Content -Path $AudioFile -Encoding UTF8 }
function Get-SysVolume { try { return [int][math]::Round([R6PBA.Vol]::Get() * 100) } catch { return $null } }
function Set-SysVolume([int]$v) { try { [R6PBA.Vol]::Set([float]($v / 100.0)); return $true } catch { return $false } }
function Get-AudioOutputs {
    $out = @()
    try {
        $def = [R6PBA.Vol]::DefaultId()
        foreach ($s in [R6PBA.Vol]::Devices()) {
            $id, $name = $s -split '\|', 2
            $out += [pscustomobject]@{ Id = $id; Name = $name; IsDefault = ($id -eq $def) }
        }
    } catch {}
    return $out
}
function Set-AudioOutput([string]$id) { try { [R6PBA.Vol]::SetDefault($id); return $true } catch { return $false } }
function Test-Eapo { return (Test-Path (Join-Path $EapoDir 'config.txt')) }
function Get-AudioTaskState {
    $t = Get-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue
    if (-not $t) { return 'off' }
    return "$($t.State)"
}
function Get-Headsets {
    $d = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Class -in 'AudioEndpoint', 'MEDIA' -and $_.FriendlyName -match 'HyperX|Cloud' })
    return @($d | Select-Object -ExpandProperty FriendlyName -Unique)
}
# Windows baja el volumen de todo (¡incluido R6!) cuando detecta una llamada en Discord. 3 = "No hacer nada".
function Set-NoDucking { Set-RegValue 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' 3; Log '  Windows ya no bajará el volumen del juego durante llamadas de Discord.' }
function Get-DuckingOff { return ((Get-ItemProperty 'HKCU:\Software\Microsoft\Multimedia\Audio' -ErrorAction SilentlyContinue).UserDuckingPreference -eq 3) }

# Probar el ecualizador sin abrir el juego
function Start-EqTest($c) {
    if (-not (Test-Eapo)) { return $false }
    $bak = Join-Path $EapoDir 'config-antes-prueba.txt'
    if (-not (Test-Path $bak)) { Copy-Item (Join-Path $EapoDir 'config.txt') $bak -Force }
    [IO.File]::WriteAllText((Join-Path $EapoDir 'r6-pasos.txt'), (Get-R6AudioText $c), [System.Text.Encoding]::ASCII)
    Set-Content (Join-Path $EapoDir 'config.txt') 'Include: r6-pasos.txt' -Encoding ASCII
    return $true
}
function Stop-EqTest {
    $cfg = Join-Path $EapoDir 'config.txt'
    $bak = Join-Path $EapoDir 'config-antes-prueba.txt'
    if (Test-Path $bak) { Move-Item $bak $cfg -Force }
    # Si aun así quedó el ecualizador de la app (por ejemplo, una prueba anterior que no se quitó), se quita
    if ((Test-Path $cfg) -and ((Get-Content $cfg -Raw) -match 'r6-pasos\.txt') -and -not (Test-Path (Join-Path $EapoDir 'config-antes-r6.txt'))) {
        Set-Content $cfg '# Sin ecualizador (R6 Ping Booster quitó su prueba)' -Encoding ASCII
    }
}

$WatcherBody = @'
# Vigila Rainbow Six Siege: al abrirlo pone tu modo juego y al cerrarlo regresa todo como estaba.
$ErrorActionPreference = 'SilentlyContinue'
$dir = Join-Path $env:LOCALAPPDATA 'R6PingBooster'
$cfgFile = Join-Path $dir 'audio.json'
$logFile = Join-Path $dir 'audio.log'
$eapo = Join-Path $env:ProgramFiles 'EqualizerAPO\config'
$stateFile = Join-Path $dir 'audio-estado.json'
$monFile = Join-Path $dir 'monitor.json'
$voice = 'Discord','DiscordPTB','DiscordCanary','TeamSpeak','ts3client_win64','Mumble','RainbowSix','RainbowSix_Vulkan','RainbowSix_BE'
function L($m) { Add-Content $logFile ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) }
Add-Type -TypeDefinition $VolCs
Add-Type -TypeDefinition $MonCs
. ([scriptblock]::Create($MonProfileFns))
function Restore-Normal {
    if (Test-Path $stateFile) {
        $st = Get-Content $stateFile -Raw | ConvertFrom-Json
        if ($st.DefaultId) { try { [R6PBA.Vol]::SetDefault($st.DefaultId) } catch {} }
        if ($null -ne $st.Volume) { try { [R6PBA.Vol]::Set([float]$st.Volume) } catch {} }
        foreach ($s in @($st.Sessions)) { try { [void][R6PBA.Vol]::SetSession([int]$s.Pid, [float]$s.Vol) } catch {} }
        Undo-MonProfile @($st.Monitor)
        if ($st.Gamma) { try { [void][R6PBM.Mon]::RestoreGamma() } catch {} }
        if ($st.PrevHz) { try { [void][R6PBM.Mon]::SetRefresh([int]$st.PrevHz, $false) } catch {} }
        Remove-Item $stateFile -Force
    }
    $bak = Join-Path $eapo 'config-antes-r6.txt'
    if (Test-Path $bak) { Move-Item $bak (Join-Path $eapo 'config.txt') -Force }
}
# Si la PC se apagó a mitad de partida, primero deja todo normal
if (-not (Get-Process -Name 'RainbowSix','RainbowSix_Vulkan')) { Restore-Normal }
$inGame = [bool](Test-Path $stateFile)
$prioAt = $null
L 'Vigilante del modo juego iniciado.'
while ($true) {
    $running = [bool](Get-Process -Name 'RainbowSix','RainbowSix_Vulkan')
    if ($running -and -not $inGame) {
        $inGame = $true
        $cfg = Get-Content $cfgFile -Raw | ConvertFrom-Json
        $st = @{ Volume = $null; DefaultId = $null; Sessions = @() }
        try { $st.DefaultId = [R6PBA.Vol]::DefaultId() } catch {}
        if ($cfg.OutputId -and $cfg.OutputId -ne $st.DefaultId) {
            try { [R6PBA.Vol]::SetDefault($cfg.OutputId); L "Salida cambiada a: $($cfg.OutputName)" } catch { L 'No se pudo cambiar la salida de audio.'; $st.DefaultId = $null }
        } else { $st.DefaultId = $null }
        try { $st.Volume = [R6PBA.Vol]::Get(); [R6PBA.Vol]::Set([float]($cfg.GameVolume / 100.0)) } catch {}
        if ($cfg.OthersPct -gt 0 -and $cfg.OthersPct -lt 100) {
            try {
                foreach ($s in [R6PBA.Vol]::Sessions()) {
                    $sp, $sv = $s -split '\|'
                    $pr = Get-Process -Id ([int]$sp)
                    if (-not $pr -or $voice -contains $pr.ProcessName) { continue }
                    $st.Sessions += @{ Pid = [int]$sp; Vol = [double]$sv }
                    [void][R6PBA.Vol]::SetSession([int]$sp, [float]([double]$sv * $cfg.OthersPct / 100.0))
                }
                if ($st.Sessions.Count -gt 0) { L "Otras apps bajadas al $($cfg.OthersPct)% ($($st.Sessions.Count))." }
            } catch {}
        }
        $gammaOn = $false
        $mc = $null; $gp = $null
        if (Test-Path $monFile) {
            $mc = Get-Content $monFile -Raw | ConvertFrom-Json
            if ($mc.Enabled -and $mc.Profiles) {
                $gp = Find-MonProfile $mc $mc.GameProfile
                if (-not $gp -and $mc.Version -lt 2) { $gp = $mc }
            }
            if ($gp) {
                $st.Monitor = @(Invoke-MonProfile $gp $mc.Monitor)
                if ($gp.UseGamma) { [void][R6PBM.Mon]::SaveGamma(); if ([R6PBM.Mon]::SetGamma([double]$gp.Gamma)) { $st.Gamma = $true; $gammaOn = $true; $gammaNext = (Get-Date).AddSeconds(5) } }
                if ($gp.ForceMaxHz) { $r = [R6PBM.Mon]::Refresh(); if ($r -and $r[0] -lt $r[1] -and [R6PBM.Mon]::SetRefresh($r[1], $false) -eq 0) { $st.PrevHz = $r[0]; L "Monitor a $($r[1]) Hz." } }
                L "Perfil del monitor '$($gp.Name)' puesto."
            }
        }
        $st | ConvertTo-Json -Depth 4 | Set-Content $stateFile
        if (($cfg.UseEQ -or $cfg.UseSpatial -or ([double]$cfg.Gain -ne 0) -or ([double]$cfg.Balance -ne 0)) -and (Test-Path (Join-Path $eapo 'config.txt')) -and (Test-Path (Join-Path $eapo 'r6-pasos.txt'))) {
            Copy-Item (Join-Path $eapo 'config.txt') (Join-Path $eapo 'config-antes-r6.txt') -Force
            Set-Content (Join-Path $eapo 'config.txt') 'Include: r6-pasos.txt' -Encoding ASCII
        }
        L "R6 abierto: volumen $($cfg.GameVolume)%, ecualizador: $(if ($cfg.UseEQ) { $cfg.EqPreset } else { 'no' }), Spatial Audio: $(if ($cfg.UseSpatial) { "$($cfg.SpatialMode) $($cfg.SpatialImm)/$($cfg.SpatialDist)" } else { 'no' })."
        if ($cfg.CloseApps) {
            $bg = Get-Process -Name 'OneDrive','Dropbox','GoogleDriveFS','MEGAsync','iCloudDrive','qbittorrent','uTorrent','BitTorrent','Deluge','transmission-qt','IDMan'
            if ($bg) { $bg | Stop-Process -Force; L ("Apps cerradas: " + (($bg.ProcessName | Select-Object -Unique) -join ', ')) }
        }
        $prioAt = $null
        if ($cfg.Priority) { $prioAt = (Get-Date).AddSeconds(20) }
    } elseif (-not $running -and $inGame) {
        $inGame = $false
        $gammaOn = $false
        Restore-Normal
        if (Test-Path $monFile) {
            $mc = Get-Content $monFile -Raw | ConvertFrom-Json
            if ($mc.Enabled -and $mc.AfterGame -and $mc.AfterGame -ne 'restore') {
                $ap = Find-MonProfile $mc $mc.AfterGame
                if ($ap) { [void](Invoke-MonProfile $ap $mc.Monitor); if ($ap.UseGamma) { [void][R6PBM.Mon]::SetGamma([double]$ap.Gamma) }; L "Perfil del monitor '$($ap.Name)' puesto al salir." }
            }
        }
        L 'R6 cerrado: audio, monitor y apps regresados a la normalidad.'
    }
    # Algunos juegos regresan la gamma al cargar: la volvemos a poner cada pocos segundos
    if ($inGame -and $gammaOn -and (Get-Date) -ge $gammaNext) { [void][R6PBM.Mon]::SetGamma([double]$gp.Gamma); $gammaNext = (Get-Date).AddSeconds(5) }
    if ($inGame -and $prioAt -and (Get-Date) -ge $prioAt) {
        $prioAt = $null
        foreach ($p in Get-Process -Name 'RainbowSix','RainbowSix_Vulkan') {
            try { $p.PriorityClass = 'High'; L "Prioridad alta para $($p.ProcessName)." } catch { L "El anticheat no dejó cambiar la prioridad de $($p.ProcessName)." }
        }
    }
    Start-Sleep -Seconds 3
}
'@

function Get-WatcherText {
    return "# R6PingBooster vigilante v$AppVersion`r`n`$VolCs = @'`r`n" + $VolCs + "`r`n'@`r`n`$MonCs = @'`r`n" + $MonCs + "`r`n'@`r`n`$MonProfileFns = @'`r`n" + $MonProfileFns + "`r`n'@`r`n" + $WatcherBody
}
# Si el vigilante instalado es de otra versión, lo reemplaza y lo reinicia SIN tocar audio ni nada más.
function Update-WatcherIfOld {
    if ((Get-AudioTaskState) -eq 'off') { return $false }
    $first = ''; if (Test-Path $WatcherFile) { $first = (Get-Content $WatcherFile -TotalCount 1) }
    if ($first -eq "# R6PingBooster vigilante v$AppVersion") { return $false }
    [IO.File]::WriteAllText($WatcherFile, (Get-WatcherText), (New-Object System.Text.UTF8Encoding($true)))
    Stop-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue
    Start-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue
    return $true
}
function Enable-AudioAuto {
    $c = Get-AudioCfg; Save-AudioCfg $c
    [IO.File]::WriteAllText($WatcherFile, (Get-WatcherText), (New-Object System.Text.UTF8Encoding($true)))
    if (Test-Eapo) { [IO.File]::WriteAllText((Join-Path $EapoDir 'r6-pasos.txt'), (Get-R6AudioText $c), [System.Text.Encoding]::ASCII) }
    if ($c.NoDucking) { Set-NoDucking }
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$WatcherFile`""
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    # Reinicia el vigilante para que use la configuración nueva
    if (Get-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue }
    Register-ScheduledTask -TaskName $AudioTask -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
    Start-ScheduledTask -TaskName $AudioTask
    $script:AudioOn = $true
    Log "  Modo juego automático activado (volumen $($c.GameVolume)%, otras apps $($c.OthersPct)%, ecualizador '$($c.EqPreset)')."
}
function Disable-AudioAuto {
    if (Get-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $AudioTask -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $AudioTask -Confirm:$false -ErrorAction SilentlyContinue
    }
    $bak = Join-Path $EapoDir 'config-antes-r6.txt'
    if (Test-Path $bak) { Move-Item $bak (Join-Path $EapoDir 'config.txt') -Force }
    $st = Join-Path $AppDir 'audio-estado.json'
    if (Test-Path $st) {
        try {
            $j = Get-Content $st -Raw | ConvertFrom-Json
            if ($j.DefaultId) { [void](Set-AudioOutput $j.DefaultId) }
            if ($null -ne $j.Volume) { [R6PBA.Vol]::Set([float]$j.Volume) }
            foreach ($s in @($j.Sessions)) { try { [void][R6PBA.Vol]::SetSession([int]$s.Pid, [float]$s.Vol) } catch {} }
            Undo-MonProfile @($j.Monitor)
            if ($j.Gamma) { try { [void][R6PBM.Mon]::SetGamma(1.0) } catch {} }
            if ($j.PrevHz) { try { [void][R6PBM.Mon]::SetRefresh([int]$j.PrevHz, $false) } catch {} }
        } catch {}
        Remove-Item $st -Force
    }
    $script:AudioOn = $false
    Log '  Modo juego automático desactivado.'
}

# ==========================================================
#  MONITOR: BRILLO, CONTRASTE, NITIDEZ (DDC/CI), SOMBRAS (GAMMA) Y FRECUENCIA
# ==========================================================
$MonCs = @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
namespace R6PBM {
  public static class Mon {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct PHYSICAL_MONITOR { public IntPtr h; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string desc; }
    delegate bool MonEnum(IntPtr hMon, IntPtr hdc, IntPtr rect, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonEnum cb, IntPtr data);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr hMon, out uint n);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr hMon, uint n, [Out] PHYSICAL_MONITOR[] arr);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool DestroyPhysicalMonitor(IntPtr h);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr h, byte code, IntPtr type, out uint cur, out uint max);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool SetVCPFeature(IntPtr h, byte code, uint val);
    [DllImport("dxva2.dll", SetLastError = true)] static extern bool GetCapabilitiesStringLength(IntPtr h, out uint len);
    [DllImport("dxva2.dll", SetLastError = true, CharSet = CharSet.Ansi)] static extern bool CapabilitiesRequestAndCapabilitiesReply(IntPtr h, StringBuilder s, uint len);

    static List<PHYSICAL_MONITOR> Open() {
      List<PHYSICAL_MONITOR> l = new List<PHYSICAL_MONITOR>();
      MonEnum cb = delegate (IntPtr hMon, IntPtr hdc, IntPtr rect, IntPtr data) {
        uint n;
        if (GetNumberOfPhysicalMonitorsFromHMONITOR(hMon, out n) && n > 0) {
          PHYSICAL_MONITOR[] a = new PHYSICAL_MONITOR[n];
          if (GetPhysicalMonitorsFromHMONITOR(hMon, n, a)) l.AddRange(a);
        }
        return true;
      };
      EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, cb, IntPtr.Zero);
      GC.KeepAlive(cb);
      return l;
    }
    static void Close(List<PHYSICAL_MONITOR> l) { foreach (PHYSICAL_MONITOR m in l) DestroyPhysicalMonitor(m.h); }

    // "indice|descripcion"
    public static string[] List() {
      List<PHYSICAL_MONITOR> l = Open(); List<string> r = new List<string>();
      for (int i = 0; i < l.Count; i++) r.Add(i + "|" + l[i].desc);
      Close(l); return r.ToArray();
    }
    // {actual, máximo} o null si el monitor no lo permite
    public static int[] Get(int idx, int code) {
      List<PHYSICAL_MONITOR> l = Open(); int[] r = null;
      try { if (idx < l.Count) { uint c, m; if (GetVCPFeatureAndVCPFeatureReply(l[idx].h, (byte)code, IntPtr.Zero, out c, out m)) r = new int[] { (int)c, (int)m }; } }
      finally { Close(l); }
      return r;
    }
    public static bool Set(int idx, int code, int val) {
      List<PHYSICAL_MONITOR> l = Open(); bool ok = false;
      try { if (idx < l.Count) ok = SetVCPFeature(l[idx].h, (byte)code, (uint)Math.Max(0, val)); }
      finally { Close(l); }
      return ok;
    }
    public static string Caps(int idx) {
      List<PHYSICAL_MONITOR> l = Open(); string s = "";
      try {
        uint len;
        if (idx < l.Count && GetCapabilitiesStringLength(l[idx].h, out len) && len > 0) {
          StringBuilder sb = new StringBuilder((int)len + 1);
          if (CapabilitiesRequestAndCapabilitiesReply(l[idx].h, sb, len)) s = sb.ToString();
        }
      } finally { Close(l); }
      return s;
    }

    // ---- Gamma (levantar sombras) en la pantalla principal ----
    [StructLayout(LayoutKind.Sequential)] struct RAMP {
      [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)] public ushort[] R;
      [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)] public ushort[] G;
      [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)] public ushort[] B;
    }
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr w);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr w, IntPtr dc);
    [DllImport("gdi32.dll")] static extern bool SetDeviceGammaRamp(IntPtr dc, ref RAMP r);
    [DllImport("gdi32.dll")] static extern bool GetDeviceGammaRamp(IntPtr dc, ref RAMP r);
    static RAMP saved; static bool hasSaved = false;
    static RAMP NewRamp() { RAMP r = new RAMP(); r.R = new ushort[256]; r.G = new ushort[256]; r.B = new ushort[256]; return r; }
    static bool Apply(RAMP r) { IntPtr dc = GetDC(IntPtr.Zero); try { return SetDeviceGammaRamp(dc, ref r); } finally { ReleaseDC(IntPtr.Zero, dc); } }
    public static bool SaveGamma() {
      RAMP r = NewRamp(); IntPtr dc = GetDC(IntPtr.Zero);
      try { if (GetDeviceGammaRamp(dc, ref r)) { saved = r; hasSaved = true; } } finally { ReleaseDC(IntPtr.Zero, dc); }
      return hasSaved;
    }
    public static bool RestoreGamma() { if (hasSaved) return Apply(saved); return SetGamma(1.0); }
    public static ushort[] GetRamp() {
      RAMP r = NewRamp(); IntPtr dc = GetDC(IntPtr.Zero);
      try { if (!GetDeviceGammaRamp(dc, ref r)) return null; } finally { ReleaseDC(IntPtr.Zero, dc); }
      ushort[] a = new ushort[768]; Array.Copy(r.R, 0, a, 0, 256); Array.Copy(r.G, 0, a, 256, 256); Array.Copy(r.B, 0, a, 512, 256);
      return a;
    }
    public static bool SetRamp(ushort[] a) {
      if (a == null || a.Length != 768) return false;
      RAMP r = NewRamp(); Array.Copy(a, 0, r.R, 0, 256); Array.Copy(a, 256, r.G, 0, 256); Array.Copy(a, 512, r.B, 0, 256);
      return Apply(r);
    }
    // g > 1 aclara las zonas oscuras sin quemar las claras (1.0 = normal)
    public static bool SetGamma(double g) {
      if (g < 0.5) g = 0.5; if (g > 2.0) g = 2.0;
      RAMP r = NewRamp();
      for (int i = 0; i < 256; i++) {
        double v = Math.Pow(i / 255.0, 1.0 / g) * 65535.0;
        ushort u = (ushort)Math.Max(0, Math.Min(65535, (int)Math.Round(v)));
        r.R[i] = u; r.G[i] = u; r.B[i] = u;
      }
      return Apply(r);
    }

    // ---- Frecuencia (Hz) de la pantalla principal ----
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    struct DEVMODE {
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
      public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra; public int dmFields;
      public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
      public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
      public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
      public int dmDisplayFlags; public int dmDisplayFrequency;
      public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
      public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
    }
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
    // {Hz actual, Hz máximo a la misma resolución}
    public static int[] Refresh() {
      DEVMODE cur = new DEVMODE(); cur.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      if (!EnumDisplaySettings(null, -1, ref cur)) return null;
      int max = cur.dmDisplayFrequency;
      DEVMODE dm = new DEVMODE(); dm.dmSize = cur.dmSize;
      for (int i = 0; EnumDisplaySettings(null, i, ref dm); i++)
        if (dm.dmPelsWidth == cur.dmPelsWidth && dm.dmPelsHeight == cur.dmPelsHeight && dm.dmBitsPerPel == cur.dmBitsPerPel && dm.dmDisplayFrequency > max) max = dm.dmDisplayFrequency;
      return new int[] { cur.dmDisplayFrequency, max };
    }
    // persist=false: solo mientras dure la sesión; true: queda guardado en Windows. Devuelve 0 si funcionó.
    public static int SetRefresh(int hz, bool persist) {
      DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      if (!EnumDisplaySettings(null, -1, ref dm)) return -1;
      dm.dmDisplayFrequency = hz; dm.dmFields = 0x400000;
      return ChangeDisplaySettings(ref dm, persist ? 1 : 0);
    }
  }
}
'@
if (-not ('R6PBM.Mon' -as [type])) { try { Add-Type -TypeDefinition $MonCs -ErrorAction Stop } catch {} }

$MonitorFile = Join-Path $AppDir 'monitor.json'

# Funciones de perfiles compartidas por la app y por el vigilante del modo juego
$MonProfileFns = @'
$MonPctCodes = [ordered]@{ Brightness = 0x10; Contrast = 0x12; Sharpness = 0x87; Red = 0x16; Green = 0x18; Blue = 0x1A }
$MonRawCodes = [ordered]@{ Mode = 0xDC; Preset = 0x14 }
function Get-MonTargets([string]$filter) {
    $r = @()
    foreach ($s in [R6PBM.Mon]::List()) {
        $i, $n = $s -split '\|', 2
        if (-not $filter -or $filter -eq '*' -or $n -eq $filter) { $r += [pscustomobject]@{ Index = [int]$i; Name = $n } }
    }
    return $r
}
# Pone un perfil y devuelve los valores que había antes, en el orden en que hay que regresarlos.
# Primero el modo de imagen y la temperatura (pueden reiniciar el brillo), después lo demás.
function Invoke-MonProfile($p, [string]$filter) {
    $prev = @()
    $didBright = $false
    foreach ($m in @(Get-MonTargets $filter)) {
        # 1) Leer TODO lo que se va a tocar antes de cambiar nada (el modo de imagen puede reiniciar el brillo)
        $plan = @()
        foreach ($k in $MonRawCodes.Keys) {
            if (-not $p."Use$k") { continue }
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $MonRawCodes[$k]) } catch {}
            if ($g) { $plan += [pscustomobject]@{ Key = $k; Code = $MonRawCodes[$k]; Cur = $g[0]; Want = [int]$p.$k; Raw = $true } }
        }
        foreach ($k in $MonPctCodes.Keys) {
            if ($k -in 'Red', 'Green', 'Blue') { if (-not $p.UseRGB) { continue } } elseif (-not $p."Use$k") { continue }
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $MonPctCodes[$k]) } catch {}
            if ($g -and $g[1] -gt 0) {
                $pct = [math]::Min(100, [math]::Max(0, [int]$p.$k))
                $plan += [pscustomobject]@{ Key = $k; Code = $MonPctCodes[$k]; Cur = $g[0]; Want = [int][math]::Round($g[1] * $pct / 100.0); Raw = $false }
            }
        }
        foreach ($x in $plan) { $prev += [pscustomobject]@{ Index = $m.Index; Code = $x.Code; Val = $x.Cur } }
        # 2) Poner: primero modo y temperatura (con espera), luego lo demás
        $modeChanged = $false
        foreach ($x in @($plan | Where-Object { $_.Raw })) {
            if ($x.Cur -eq $x.Want) { continue }
            try { [void][R6PBM.Mon]::Set($m.Index, $x.Code, $x.Want) } catch {}
            $modeChanged = $true
            Start-Sleep -Milliseconds 700
        }
        foreach ($x in @($plan | Where-Object { -not $_.Raw })) {
            if (-not $modeChanged -and $x.Cur -eq $x.Want) { if ($x.Key -eq 'Brightness') { $didBright = $true }; continue }
            try { if ([R6PBM.Mon]::Set($m.Index, $x.Code, $x.Want) -and $x.Key -eq 'Brightness') { $didBright = $true } } catch {}
            Start-Sleep -Milliseconds 80
        }
    }
    if ($p.UseBrightness -and -not $didBright) {
        # Laptops: la pantalla integrada se controla por WMI
        $w = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
        $wm = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($w -and $wm) {
            $prev += [pscustomobject]@{ Index = -1; Code = 'WMI'; Val = [int]$w.CurrentBrightness }
            try { Invoke-CimMethod -InputObject $wm -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]0; Brightness = [byte]([int]$p.Brightness) } | Out-Null } catch {}
        }
    }
    return , $prev
}
# Regresa valores guardados. Solo reenvía los que cambiaron (volver a mandar el mismo modo de imagen
# reinicia el brillo y los colores en muchos monitores), espera entre órdenes porque los monitores
# ignoran las que llegan muy seguidas, y comprueba leyendo de nuevo; reintenta hasta 3 veces.
# Deja en $script:MonUndoFailed lo que el monitor no quiso regresar.
function Undo-MonProfile($prev) {
    $script:MonUndoFailed = @()
    $todo = @()
    foreach ($x in @($prev)) {
        if ($null -eq $x) { continue }
        if ($x.Code -eq 'WMI') {
            $wm = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wm) { try { Invoke-CimMethod -InputObject $wm -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]0; Brightness = [byte]([int]$x.Val) } | Out-Null } catch {} }
            continue
        }
        $todo += $x
    }
    # Primero modo de imagen y temperatura, después lo demás
    $raw = @($todo | Where-Object { [int]$_.Code -in 0xDC, 0x14 })
    $pct = @($todo | Where-Object { [int]$_.Code -notin 0xDC, 0x14 })
    for ($try = 1; $try -le 3; $try++) {
        $pending = @()
        foreach ($group in @(, $raw) + @(, $pct)) {
            $changedRaw = $false
            foreach ($x in $group) {
                $g = $null; try { $g = [R6PBM.Mon]::Get([int]$x.Index, [int]$x.Code) } catch {}
                if ($g -and $g[0] -eq [int]$x.Val) { continue }
                try { [void][R6PBM.Mon]::Set([int]$x.Index, [int]$x.Code, [int]$x.Val) } catch {}
                if ([int]$x.Code -in 0xDC, 0x14) { $changedRaw = $true; Start-Sleep -Milliseconds 700 } else { Start-Sleep -Milliseconds (80 * $try) }
                $pending += $x
            }
            if ($changedRaw) { Start-Sleep -Milliseconds 500 }
        }
        if ($pending.Count -eq 0) { return }
        Start-Sleep -Milliseconds (250 * $try)
        $bad = @()
        foreach ($x in $pending) {
            $g = $null; try { $g = [R6PBM.Mon]::Get([int]$x.Index, [int]$x.Code) } catch {}
            if (-not $g -or $g[0] -ne [int]$x.Val) { $bad += $x }
        }
        if ($bad.Count -eq 0) { return }
        $raw = @($bad | Where-Object { [int]$_.Code -in 0xDC, 0x14 })
        $pct = @($bad | Where-Object { [int]$_.Code -notin 0xDC, 0x14 })
        if ($try -eq 3) { $script:MonUndoFailed = $bad }
    }
    # Plan B para los colores: muchos monitores no dejan escribir rojo/verde/azul directamente, pero
    # los recargan solos al volver a elegir la temperatura de color (modo de usuario).
    $rgbBad = @($script:MonUndoFailed | Where-Object { [int]$_.Code -in 0x16, 0x18, 0x1A })
    if ($rgbBad.Count -gt 0) {
        foreach ($ix in @($rgbBad | ForEach-Object { [int]$_.Index } | Select-Object -Unique)) {
            $pre = @($todo | Where-Object { [int]$_.Index -eq $ix -and [int]$_.Code -eq 0x14 }) | Select-Object -First 1
            if ($pre) {
                try { [void][R6PBM.Mon]::Set($ix, 0x14, [int]$pre.Val) } catch {}
                Start-Sleep -Milliseconds 1000
            }
            foreach ($x in @($rgbBad | Where-Object { [int]$_.Index -eq $ix })) {
                $g = $null; try { $g = [R6PBM.Mon]::Get($ix, [int]$x.Code) } catch {}
                if ($g -and $g[0] -ne [int]$x.Val) { try { [void][R6PBM.Mon]::Set($ix, [int]$x.Code, [int]$x.Val) } catch {}; Start-Sleep -Milliseconds 200 }
            }
        }
        Start-Sleep -Milliseconds 300
        $still = @()
        foreach ($x in @($script:MonUndoFailed)) {
            $g = $null; try { $g = [R6PBM.Mon]::Get([int]$x.Index, [int]$x.Code) } catch {}
            if (-not $g -or $g[0] -ne [int]$x.Val) { $still += $x }
        }
        $script:MonUndoFailed = $still
    }
}
function Get-MonCodeName($code) {
    switch ([int]$code) { 0x10 { 'brillo' } 0x12 { 'contraste' } 0x87 { 'nitidez' } 0x16 { 'rojo' } 0x18 { 'verde' } 0x1A { 'azul' } 0xDC { 'modo de imagen' } 0x14 { 'temperatura' } default { ('0x{0:X2}' -f [int]$code) } }
}
function Find-MonProfile($cfg, [string]$name) {
    foreach ($p in @($cfg.Profiles)) { if ($p.Name -eq $name) { return $p } }
    return $null
}
'@
. ([scriptblock]::Create($MonProfileFns))

$MonModeNames = @{ 0x00 = 'Estándar'; 0x01 = 'Productividad'; 0x02 = 'Mixto'; 0x03 = 'Cine'; 0x04 = 'Usuario'; 0x05 = 'Juegos'; 0x06 = 'Deportes'; 0x07 = 'Profesional'; 0x08 = 'Estándar (ahorro medio)'; 0x09 = 'Estándar (ahorro alto)'; 0x0A = 'Demostración'; 0xF0 = 'Contraste dinámico' }
$MonPresetNames = @{ 0x01 = 'sRGB'; 0x02 = 'Nativo del monitor'; 0x03 = '4000 K'; 0x04 = '5000 K'; 0x05 = '6500 K (normal)'; 0x06 = '7500 K'; 0x07 = '8200 K'; 0x08 = '9300 K (frío)'; 0x09 = '10000 K'; 0x0A = '11500 K'; 0x0B = 'Usuario 1'; 0x0C = 'Usuario 2'; 0x0D = 'Usuario 3' }

function New-MonProfile([string]$name) {
    return [pscustomobject][ordered]@{
        Name = $name
        UseBrightness = $false; Brightness = 80; UseContrast = $false; Contrast = 70; UseSharpness = $false; Sharpness = 50
        UseRGB = $false; Red = 100; Green = 100; Blue = 100
        UseMode = $false; Mode = 5; UsePreset = $false; Preset = 5
        UseGamma = $false; Gamma = 1.0; ForceMaxHz = $false
    }
}
function Get-DefaultMonProfiles {
    $a = New-MonProfile 'Competitivo R6'
    $a.UseBrightness = $true; $a.Brightness = 90; $a.UseGamma = $true; $a.Gamma = 1.15; $a.ForceMaxHz = $true
    $b = New-MonProfile 'Competitivo (cuarto con luz)'
    $b.UseBrightness = $true; $b.Brightness = 100; $b.UseContrast = $true; $b.Contrast = 75; $b.UseGamma = $true; $b.Gamma = 1.25; $b.ForceMaxHz = $true
    $c = New-MonProfile 'Noche (cuarto oscuro)'
    $c.UseBrightness = $true; $c.Brightness = 55; $c.UseGamma = $true; $c.Gamma = 1.2; $c.ForceMaxHz = $true
    $d = New-MonProfile 'Escritorio'
    $d.UseBrightness = $true; $d.Brightness = 60; $d.UseGamma = $true; $d.Gamma = 1.0
    return @($a, $b, $c, $d)
}
# Completa un perfil con los campos que le falten (perfiles guardados con versiones anteriores)
function Complete-MonProfile($p) {
    $full = New-MonProfile ([string]$p.Name)
    foreach ($prop in $p.PSObject.Properties) { if ($full.PSObject.Properties[$prop.Name]) { $full.($prop.Name) = $prop.Value } }
    return $full
}
function Get-MonitorCfg {
    $cfg = [pscustomobject][ordered]@{ Version = 2; Enabled = $true; GameProfile = 'Competitivo R6'; AfterGame = 'restore'; Monitor = '*'; Profiles = @(Get-DefaultMonProfiles) }
    if (Test-Path $MonitorFile) {
        try {
            $j = Get-Content $MonitorFile -Raw | ConvertFrom-Json
            if ($j.Version -ge 2) {
                foreach ($k in 'Enabled', 'GameProfile', 'AfterGame', 'Monitor') { if ($null -ne $j.$k) { $cfg.$k = $j.$k } }
                if (@($j.Profiles).Count -gt 0) { $cfg.Profiles = @($j.Profiles | ForEach-Object { Complete-MonProfile $_ }) }
            } else {
                # Perfil único de la versión 1.8.0
                $old = Complete-MonProfile $j
                $old.Name = 'Mi perfil R6'
                $cfg.Profiles = @($old) + @(Get-DefaultMonProfiles)
                $cfg.GameProfile = 'Mi perfil R6'
            }
        } catch {}
    }
    return $cfg
}
function Save-MonitorCfg($c) { $c | ConvertTo-Json -Depth 6 | Set-Content -Path $MonitorFile -Encoding UTF8 }

function Get-Monitors {
    $r = @()
    try { foreach ($s in [R6PBM.Mon]::List()) { $i, $n = $s -split '\|', 2; $r += [pscustomobject]@{ Index = [int]$i; Name = $n } } } catch {}
    return $r
}
# Lee el texto de capacidades del monitor: modelo y qué códigos acepta (con sus valores).
# Acepta el formato con espacios "vcp(10 12 14(05 08))" y el compacto "vcp(101214(0508))".
function ConvertFrom-MonCaps([string]$caps) {
    $model = $null
    if ($caps -match 'model\(([^)]*)\)') { $model = $Matches[1].Trim() }
    $codes = @{}
    $i = $caps.IndexOf('vcp(')
    if ($i -ge 0) {
        $i += 4; $depth = 0; $cur = $null; $hex = ''
        for (; $i -lt $caps.Length; $i++) {
            $ch = [string]$caps[$i]
            if ($ch -match '^[0-9A-Fa-f]$') {
                $hex += $ch
                if ($hex.Length -eq 2) {
                    $v = [Convert]::ToInt32($hex, 16); $hex = ''
                    if ($depth -eq 0) { $cur = $v; if (-not $codes.ContainsKey($v)) { $codes[$v] = @() } }
                    elseif ($null -ne $cur -and $depth -eq 1) { $codes[$cur] += $v }
                }
                continue
            }
            $hex = ''
            if ($ch -eq '(') { $depth++ }
            elseif ($ch -eq ')') { if ($depth -eq 0) { break }; $depth-- }
        }
    }
    return [pscustomobject]@{ Model = $model; Codes = $codes }
}
# Qué permite el monitor elegido: usa el texto de capacidades y, si no hay, pregunta código por código.
function Get-MonSupport([string]$filter) {
    $sup = [ordered]@{ Model = $null; Pct = @{}; Modes = @(); Presets = @(); Ddc = $false; Wmi = $false }
    foreach ($m in @(Get-MonTargets $filter)) {
        $caps = ''; try { $caps = [R6PBM.Mon]::Caps($m.Index) } catch {}
        $cp = ConvertFrom-MonCaps $caps
        if ($cp.Model -and -not $sup.Model) { $sup.Model = $cp.Model }
        foreach ($k in $MonPctCodes.Keys) {
            if ($sup.Pct[$k]) { continue }
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $MonPctCodes[$k]) } catch {}
            if ($g -and $g[1] -gt 0) { $sup.Pct[$k] = [pscustomobject]@{ Cur = $g[0]; Max = $g[1]; Pct = [int][math]::Round(100.0 * $g[0] / $g[1]) }; $sup.Ddc = $true }
        }
        foreach ($pair in @(@('Modes', 0xDC), @('Presets', 0x14))) {
            if ($sup[$pair[0]].Count -gt 0) { continue }
            if ($cp.Codes.ContainsKey($pair[1]) -and $cp.Codes[$pair[1]].Count -gt 0) { $sup[$pair[0]] = @($cp.Codes[$pair[1]]); $sup.Ddc = $true }
            else { $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $pair[1]) } catch {}; if ($g) { $sup[$pair[0]] = @($g[0]); $sup.Ddc = $true } }
        }
    }
    if (-not $sup.Pct['Brightness']) {
        $w = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($w) { $sup.Pct['Brightness'] = [pscustomobject]@{ Cur = [int]$w.CurrentBrightness; Max = 100; Pct = [int]$w.CurrentBrightness }; $sup.Wmi = $true }
    }
    return [pscustomobject]$sup
}
function Get-RefreshInfo { try { $r = [R6PBM.Mon]::Refresh(); if ($r) { return [pscustomobject]@{ Hz = $r[0]; Max = $r[1] } } } catch {}; return $null }
# Hace un perfil con los valores que tiene el monitor ahora mismo
function New-MonProfileFromCurrent([string]$name, $sup) {
    $p = New-MonProfile $name
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness') { if ($sup.Pct[$k]) { $p."Use$k" = $true; $p.$k = $sup.Pct[$k].Pct } }
    if ($sup.Pct['Red'] -and $sup.Pct['Green'] -and $sup.Pct['Blue']) { $p.UseRGB = $true; $p.Red = $sup.Pct['Red'].Pct; $p.Green = $sup.Pct['Green'].Pct; $p.Blue = $sup.Pct['Blue'].Pct }
    $p.UseGamma = $true; $p.Gamma = 1.0
    return $p
}

# Convierte la foto "como estaba" en un perfil para verla en los controles
function ConvertTo-MonProfileFromSnapshot($snap) {
    $p = New-MonProfile 'Como estaba'
    if (-not $snap) { return $p }
    $keyOf = @{ 0x10 = 'Brightness'; 0x12 = 'Contrast'; 0x87 = 'Sharpness'; 0x16 = 'Red'; 0x18 = 'Green'; 0x1A = 'Blue'; 0xDC = 'Mode'; 0x14 = 'Preset' }
    $seen = @{}
    foreach ($v in @($snap.Values)) {
        if ($v.Code -eq 'WMI') { $p.UseBrightness = $true; $p.Brightness = [int]$v.Val; continue }
        $k = $keyOf[[int]$v.Code]; if (-not $k -or $seen[$k]) { continue }
        $seen[$k] = $true
        if ($k -in 'Mode', 'Preset') { $p."Use$k" = $true; $p.$k = [int]$v.Val; continue }
        $max = 100; $g = $null; try { $g = [R6PBM.Mon]::Get([int]$v.Index, [int]$v.Code) } catch {}; if ($g -and $g[1] -gt 0) { $max = $g[1] }
        $p.$k = [int][math]::Round(100.0 * [int]$v.Val / $max)
        if ($k -in 'Red', 'Green', 'Blue') { $p.UseRGB = $true } else { $p."Use$k" = $true }
    }
    $p.UseGamma = $true; $p.Gamma = 1.0
    if ($snap.Ramp -and @($snap.Ramp).Count -eq 768) {
        $mid = [double]@($snap.Ramp)[128] / 65535.0
        if ($mid -gt 0.01 -and $mid -lt 0.99) { $p.Gamma = [math]::Round([math]::Log(128 / 255.0) / [math]::Log($mid), 2) }
        if ($p.Gamma -lt 0.8 -or $p.Gamma -gt 1.6) { $p.Gamma = 1.0 }
    }
    return $p
}

# Probar o aplicar un perfil desde la app
$script:MonTest = $null
function Start-MonitorTest($p, [string]$filter) {
    $script:MonTest = [ordered]@{ Prev = @(Invoke-MonProfile $p $filter); Gamma = $false; Hz = $null }
    if ($p.UseGamma) { try { [void][R6PBM.Mon]::SaveGamma(); $script:MonTest.Gamma = [R6PBM.Mon]::SetGamma([double]$p.Gamma) } catch {} }
    if ($p.ForceMaxHz) { $ri = Get-RefreshInfo; if ($ri -and $ri.Hz -lt $ri.Max) { $script:MonTest.Hz = $ri.Hz; try { [void][R6PBM.Mon]::SetRefresh($ri.Max, $false) } catch {} } }
}
function Stop-MonitorTest {
    if (-not $script:MonTest) { return }
    Undo-MonProfile $script:MonTest.Prev
    if ($script:MonTest.Gamma) { try { [void][R6PBM.Mon]::RestoreGamma() } catch {} }
    if ($script:MonTest.Hz) { try { [void][R6PBM.Mon]::SetRefresh($script:MonTest.Hz, $false) } catch {} }
    $script:MonTest = $null
}
function Invoke-MonProfileNow($p, [string]$filter) {
    [void](Invoke-MonProfile $p $filter)
    if ($p.UseGamma) { try { [void][R6PBM.Mon]::SetGamma([double]$p.Gamma) } catch {} }
    if ($p.ForceMaxHz) { $ri = Get-RefreshInfo; if ($ri -and $ri.Hz -lt $ri.Max) { try { [void][R6PBM.Mon]::SetRefresh($ri.Max, $true) } catch {} } }
}

# ---- "Como estaba": foto completa del monitor para poder regresar ----
$MonOrigFile = Join-Path $AppDir 'monitor-original.json'
function Get-MonSnapshot([string]$filter) {
    $vals = @()
    $targets = @(Get-MonTargets $filter)
    foreach ($m in $targets) {
        foreach ($code in @(@($MonRawCodes.Values) + @($MonPctCodes.Values))) {
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $code) } catch {}
            if ($g) { $vals += [pscustomobject]@{ Index = $m.Index; Name = $m.Name; Code = [int]$code; Val = [int]$g[0] } }
        }
    }
    if (@($vals | Where-Object { $_.Code -eq 0x10 }).Count -eq 0) {
        $w = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($w) { $vals += [pscustomobject]@{ Index = -1; Name = 'Laptop'; Code = 'WMI'; Val = [int]$w.CurrentBrightness } }
    }
    $ramp = $null; try { $r = [R6PBM.Mon]::GetRamp(); if ($r) { $ramp = @($r | ForEach-Object { [int]$_ }) } } catch {}
    $ri = Get-RefreshInfo
    return [pscustomobject]@{ Taken = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Values = $vals; Ramp = $ramp; Hz = $(if ($ri) { $ri.Hz } else { $null }) }
}
# Regresa una foto. Ubica cada monitor por su nombre por si Windows cambió el orden.
function Restore-MonSnapshot($snap, [bool]$persistHz = $true, $onlyCode = $null) {
    if (-not $snap) { return 0 }
    # Ubica el monitor por nombre solo si el nombre es único (muchos se llaman "Monitor PnP genérico")
    $byName = @{}; $dup = @{}
    foreach ($m in @(Get-Monitors)) { if ($byName.ContainsKey($m.Name)) { $dup[$m.Name] = $true } else { $byName[$m.Name] = $m.Index } }
    foreach ($n in @($dup.Keys)) { $byName.Remove($n) }
    $list = @()
    foreach ($v in @($snap.Values)) {
        if ($null -ne $onlyCode -and $v.Code -ne $onlyCode) { continue }
        $ix = [int]$v.Index; if ($v.Name -and $byName.ContainsKey([string]$v.Name)) { $ix = $byName[[string]$v.Name] }
        $list += [pscustomobject]@{ Index = $ix; Code = $v.Code; Val = $v.Val }
    }
    Undo-MonProfile $list
    if ($null -eq $onlyCode) {
        $okRamp = $false
        if ($snap.Ramp -and @($snap.Ramp).Count -eq 768) {
            # Si la foto tenía la gamma aclarada por un error anterior, se regresa a la normal
            $mid = [int]@($snap.Ramp)[128]
            if ($mid -gt 36000) { try { $okRamp = [R6PBM.Mon]::SetGamma(1.0) } catch {} }
            else { try { $okRamp = [R6PBM.Mon]::SetRamp([uint16[]]@($snap.Ramp | ForEach-Object { [uint16]$_ })) } catch {} }
        }
        if (-not $okRamp) { try { [void][R6PBM.Mon]::SetGamma(1.0) } catch {} }
        Start-Sleep -Milliseconds 100
        try { $now = [R6PBM.Mon]::GetRamp(); if ($now -and [int]$now[128] -gt 36000) { [void][R6PBM.Mon]::SetGamma(1.0) } } catch {}
        if ($snap.Hz) { $ri = Get-RefreshInfo; if ($ri -and $ri.Hz -ne [int]$snap.Hz) { try { [void][R6PBM.Mon]::SetRefresh([int]$snap.Hz, $persistHz) } catch {} } }
    }
    return $list.Count
}
function Get-MonOriginal {
    if (Test-Path $MonOrigFile) { try { return (Get-Content $MonOrigFile -Raw | ConvertFrom-Json) } catch {} }
    return $null
}
function Save-MonOriginal($snap) { $snap | ConvertTo-Json -Depth 5 -Compress | Set-Content -Path $MonOrigFile -Encoding UTF8 }
# Restablecer de fábrica por DDC/CI (código 0x04): regresa TODO el menú del monitor a como vino.
# 0x04 = todo de fábrica, 0x05 = brillo y contraste de fábrica, 0x08 = colores de fábrica
function Reset-MonFactory([string]$filter, [int]$code = 0x04) {
    $n = 0
    foreach ($m in @(Get-MonTargets $filter)) { try { if ([R6PBM.Mon]::Set($m.Index, $code, 1)) { $n++ } } catch {}; Start-Sleep -Milliseconds 200 }
    if ($code -eq 0x04) { try { [void][R6PBM.Mon]::SetGamma(1.0) } catch {} }
    return $n
}
# Foto de "antes del último cambio"
$MonLastFile = Join-Path $AppDir 'monitor-antes.json'
function Save-MonLast([string]$filter) {
    $snap = Get-MonSnapshot $filter
    $snap | ConvertTo-Json -Depth 5 -Compress | Set-Content -Path $MonLastFile -Encoding UTF8
    return $snap
}
function Get-MonLast { if (Test-Path $MonLastFile) { try { return (Get-Content $MonLastFile -Raw | ConvertFrom-Json) } catch {} }; return $null }
# Compara el monitor con una foto: lista de "brillo 50 ✔" / "brillo 80 (debía ser 50) ✖"
function Compare-MonSnapshot($snap) {
    $ok = @(); $bad = @()
    $byName = @{}; $dup = @{}
    foreach ($m in @(Get-Monitors)) { if ($byName.ContainsKey($m.Name)) { $dup[$m.Name] = $true } else { $byName[$m.Name] = $m.Index } }
    foreach ($v in @($snap.Values)) {
        if ($v.Code -eq 'WMI') { continue }
        $ix = [int]$v.Index; if ($v.Name -and $byName.ContainsKey([string]$v.Name) -and -not $dup.ContainsKey([string]$v.Name)) { $ix = $byName[[string]$v.Name] }
        $g = $null; try { $g = [R6PBM.Mon]::Get($ix, [int]$v.Code) } catch {}
        $n = Get-MonCodeName $v.Code
        if ($g -and $g[0] -eq [int]$v.Val) { $ok += "$n $($v.Val)" } else { $bad += "$n $(if ($g) { $g[0] } else { '?' }) (debía ser $($v.Val))" }
    }
    return [pscustomobject]@{ Ok = $ok; Bad = $bad }
}
# Pone un solo ajuste del perfil (para la vista en vivo). Si está desmarcado, regresa ese ajuste a la foto.
function Set-MonOne([string]$key, $p, [string]$filter, $snap) {
    $codes = @()
    switch ($key) {
        'RGB'   { $codes = @('Red', 'Green', 'Blue') }
        'Gamma' {
            if ($p.UseGamma) { return [bool]([R6PBM.Mon]::SetGamma([double]$p.Gamma)) }
            if ($snap -and $snap.Ramp -and @($snap.Ramp).Count -eq 768) { return [bool]([R6PBM.Mon]::SetRamp([uint16[]]@($snap.Ramp | ForEach-Object { [uint16]$_ }))) }
            return [bool]([R6PBM.Mon]::SetGamma(1.0))
        }
        'Hz' {
            $ri = Get-RefreshInfo; if (-not $ri) { return $false }
            if ($p.ForceMaxHz) { if ($ri.Hz -lt $ri.Max) { return ([R6PBM.Mon]::SetRefresh($ri.Max, $false) -eq 0) }; return $true }
            if ($snap -and $snap.Hz -and $ri.Hz -ne [int]$snap.Hz) { return ([R6PBM.Mon]::SetRefresh([int]$snap.Hz, $false) -eq 0) }
            return $true
        }
        default { $codes = @($key) }
    }
    $ok = $false
    foreach ($k in $codes) {
        $use = $p."Use$k"; if ($k -in 'Red', 'Green', 'Blue') { $use = $p.UseRGB }
        $code = $MonPctCodes[$k]; $raw = $false
        if ($null -eq $code) { $code = $MonRawCodes[$k]; $raw = $true }
        if ($null -eq $code) { continue }
        if (-not $use) { if ($snap) { [void](Restore-MonSnapshot $snap $false ([int]$code)) }; $ok = $true; continue }
        foreach ($m in @(Get-MonTargets $filter)) {
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $code) } catch {}
            if (-not $g) { continue }
            $val = [int]$p.$k
            if (-not $raw -and $g[1] -gt 0) { $val = [int][math]::Round($g[1] * [math]::Min(100, [math]::Max(0, [int]$p.$k)) / 100.0) }
            try { if ([R6PBM.Mon]::Set($m.Index, $code, $val)) { $ok = $true } } catch {}
        }
        if (-not $ok -and $k -eq 'Brightness') {
            $wm = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wm) { try { Invoke-CimMethod -InputObject $wm -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]0; Brightness = [byte]([int]$p.Brightness) } | Out-Null; $ok = $true } catch {} }
        }
    }
    return $ok
}
# Reporte para encontrar fallas (se copia al portapapeles)
function Get-MonDiagnostic {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("R6 Ping Booster v$AppVersion - diagnóstico del monitor ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))")
    $mons = @(Get-Monitors)
    [void]$sb.AppendLine("Monitores físicos: $($mons.Count)")
    foreach ($m in $mons) {
        [void]$sb.AppendLine("[$($m.Index)] $($m.Name)")
        $caps = ''; try { $caps = [R6PBM.Mon]::Caps($m.Index) } catch { $caps = "error: $($_.Exception.Message)" }
        [void]$sb.AppendLine("  Capacidades: $(if ($caps) { $caps } else { '(no respondió)' })")
        foreach ($pair in @(@('Brillo', 0x10), @('Contraste', 0x12), @('Nitidez', 0x87), @('Rojo', 0x16), @('Verde', 0x18), @('Azul', 0x1A), @('Modo', 0xDC), @('Temperatura', 0x14))) {
            $g = $null; try { $g = [R6PBM.Mon]::Get($m.Index, $pair[1]) } catch {}
            [void]$sb.AppendLine(("  {0,-12} 0x{1:X2}: {2}" -f $pair[0], $pair[1], $(if ($g) { "$($g[0]) de $($g[1])" } else { 'no soportado' })))
        }
    }
    $w = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
    [void]$sb.AppendLine("Brillo por WMI (laptop): $(if ($w) { $w.CurrentBrightness } else { 'no' })")
    $r = $null; try { $r = [R6PBM.Mon]::GetRamp() } catch {}
    $gm = 'no se pudo leer'; if ($r) { $gm = "leída (gris medio = $($r[128]) de 65535; normal ~ 32896)" }
    [void]$sb.AppendLine("Gamma: $gm")
    $ri = Get-RefreshInfo
    [void]$sb.AppendLine("Frecuencia: $(if ($ri) { "$($ri.Hz) Hz de $($ri.Max) Hz" } else { 'no se pudo leer' })")
    [void]$sb.AppendLine("Escala de Windows: $([math]::Round($script:DpiScale * 100))%")
    return $sb.ToString()
}

# ==========================================================
#  EXTRAS: BUFFERBLOAT, LANZAR EL JUEGO, AJUSTES, ACTUALIZACIONES
# ==========================================================

# ---- Prueba de bufferbloat: ping en reposo vs. ping con la conexión llena ----
function Get-BloatGrade([double]$added) {
    if ($added -lt 5)   { return 'A+' }
    if ($added -lt 30)  { return 'A' }
    if ($added -lt 60)  { return 'B' }
    if ($added -lt 200) { return 'C' }
    if ($added -lt 400) { return 'D' }
    return 'F'
}
function Test-Bufferbloat([string]$target = '1.1.1.1') {
    $idle = Measure-Ping $target 10
    Add-Type -AssemblyName System.Net.Http
    $hc = New-Object System.Net.Http.HttpClient
    $hc.Timeout = [TimeSpan]::FromSeconds(60)
    $copies = @()
    try {
        for ($i = 0; $i -lt 4; $i++) {
            $st = $hc.GetStreamAsync('https://speed.cloudflare.com/__down?bytes=250000000')
            while (-not $st.IsCompleted) { Start-Sleep -Milliseconds 20; [System.Windows.Forms.Application]::DoEvents() }
            if (-not $st.IsFaulted) { $copies += $st.Result.CopyToAsync([IO.Stream]::Null) }
        }
        if ($copies.Count -eq 0) { throw 'No se pudo iniciar la descarga de prueba.' }
        Start-Sleep -Milliseconds 1500
        $loaded = Measure-Ping $target 30
    } finally {
        $hc.Dispose()
    }
    if ($null -eq $idle.Avg -or $null -eq $loaded.Avg) { return $null }
    $added = [math]::Max(0, $loaded.Avg - $idle.Avg)
    return [pscustomobject]@{ Idle=$idle; Loaded=$loaded; Added=[math]::Round($added, 1); Grade=(Get-BloatGrade $added) }
}

# ---- Lanzar R6 desde Steam o Ubisoft Connect ----
function Get-R6Launcher {
    $steamPath = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steamPath) {
        $libs = @(Join-Path $steamPath 'steamapps')
        $vdf = Join-Path $steamPath 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in (Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"' -AllMatches).Matches) {
                $libs += (Join-Path ($m.Groups[1].Value -replace '\\\\', '\') 'steamapps')
            }
        }
        foreach ($l in $libs) {
            if (Test-Path (Join-Path $l 'appmanifest_359550.acf')) { return [pscustomobject]@{ Name='Steam'; Uri='steam://rungameid/359550' } }
        }
    }
    foreach ($root in 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs', 'HKLM:\SOFTWARE\Ubisoft\Launcher\Installs') {
        if (-not (Test-Path $root)) { continue }
        foreach ($k in Get-ChildItem $root -ErrorAction SilentlyContinue) {
            $dir = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).InstallDir
            if ($dir -match 'Rainbow Six') { return [pscustomobject]@{ Name='Ubisoft Connect'; Uri="uplay://launch/$($k.PSChildName)/0" } }
        }
    }
    return $null
}

# ---- Ajustes recordados de la app ----
$SettingsFile = Join-Path $AppDir 'ajustes.json'
function Get-AppSettings {
    if (Test-Path $SettingsFile) { try { return (Get-Content $SettingsFile -Raw | ConvertFrom-Json) } catch {} }
    return $null
}
function Save-AppSettings($obj) { try { $obj | ConvertTo-Json | Set-Content -Path $SettingsFile -Encoding UTF8 } catch {} }

# ---- Buscar actualizaciones en GitHub ----
$AppVersion = '1.14.0'
$RepoUrl = 'https://github.com/ErickPadilla20/r6-ping-booster'
function Get-LatestVersion {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $v = (Invoke-RestMethod -Uri 'https://raw.githubusercontent.com/ErickPadilla20/r6-ping-booster/main/version.txt' -TimeoutSec 4 -UseBasicParsing)
        return ([string]$v).Trim()
    } catch { return $null }
}
function Test-NewerVersion([string]$latest, [string]$current) {
    try { return ([version]$latest -gt [version]$current) } catch { return $false }
}

# ==========================================================
#  INTERFAZ
# ==========================================================
# Ojo: PowerShell no distingue mayúsculas, así que los parámetros NO pueden llamarse como los colores/fuentes ($Text, $Font...).
function New-Lbl($caption, $x, $y, $w, $h, $fnt = $null, $fg = $null) {
    if ($null -eq $fnt) { $fnt = $script:Font }
    if ($null -eq $fg) { $fg = $script:Text }
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $caption; $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, $h); $l.Font = $fnt; $l.ForeColor = $fg
    $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}
function New-Btn($caption, $x, $y, $w = 210, $h = 38, [switch]$Primary) {
    $b = New-Object R6PBUI.Btn
    $b.Text = $caption; $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.Font = $FontBold
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    if ($Primary) {
        $b.BackColor = $Accent; $b.ForeColor = [System.Drawing.Color]::Black
        $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(255, 186, 74)
        $b.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(214, 140, 20)
    } else {
        $b.BackColor = $Panel2; $b.ForeColor = $Text
        $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(66, 72, 88)
        $b.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(84, 91, 110)
    }
    return $b
}
# Pone texto en un cuadro con formato: títulos en MAYÚSCULAS en naranja, viñetas y '>>' resaltados
function Set-RichText($rtb, [string]$txt, [switch]$FirstIsTitle) {
    $txt = $txt -replace "`r", ''
    $rtb.Text = $txt
    $rtb.SelectAll(); $rtb.SelectionColor = $rtb.ForeColor; $rtb.SelectionFont = $rtb.Font
    $boldF = New-Object System.Drawing.Font($rtb.Font, [System.Drawing.FontStyle]::Bold)
    $pos = 0; $i = 0
    foreach ($ln in ($txt -split "`n")) {
        $t = $ln.Trim(); $col = $null; $f = $null
        if ($t) {
            if (($FirstIsTitle -and $i -eq 0) -or ($t -cmatch '^[A-ZÁÉÍÓÚÑÜ0-9][A-ZÁÉÍÓÚÑÜ0-9 /·:\-]{3,}(\s*\(.*\))?$')) { $col = $Accent; $f = $boldF }
            elseif ($t.StartsWith('>>')) { $col = $Good }
            elseif ($t -match '^Datos de ') { $col = $Muted }
            if ($col) { $rtb.Select($pos, $ln.Length); $rtb.SelectionColor = $col; if ($f) { $rtb.SelectionFont = $f } }
            if ($t.StartsWith('•')) { $rtb.Select(($pos + $ln.IndexOf('•')), 1); $rtb.SelectionColor = $Accent }
        }
        $pos += $ln.Length + 1; $i++
    }
    $rtb.Select(0, 0)
}
# Ventana de texto oscura (consejos), con títulos resaltados
function Show-InfoWindow([string]$title, [string]$text) {
    if ($TestMode) { Write-Host "[VENTANA] $title"; return }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = $title; $f.ClientSize = New-Object System.Drawing.Size(600, 460)
    $f.StartPosition = 'CenterParent'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.BackColor = $Bg; $f.Font = $Font; $f.ShowInTaskbar = $false
    if ($form -and $form.Icon) { $f.Icon = $form.Icon }
    $cd = New-Object R6PBUI.Card
    $cd.Location = New-Object System.Drawing.Point(12, 12); $cd.Size = New-Object System.Drawing.Size(576, 392); $cd.BackColor = $CardBg
    $rt = New-Object System.Windows.Forms.RichTextBox
    $rt.ReadOnly = $true; $rt.BorderStyle = 'None'; $rt.DetectUrls = $false; $rt.ScrollBars = 'Vertical'
    $rt.Location = New-Object System.Drawing.Point(14, 12); $rt.Size = New-Object System.Drawing.Size(550, 368)
    $rt.BackColor = $CardBg; $rt.ForeColor = $Text; $rt.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $cd.Controls.Add($rt)
    $ok = New-Btn 'Entendido' 468 414 120 34 -Primary
    $ok.DialogResult = 'OK'; $f.AcceptButton = $ok; $f.CancelButton = $ok
    $f.Controls.AddRange(@($cd, $ok))
    Set-RichText $rt $text
    $f.Add_Shown({ [R6PBUI.Gfx]::DarkTitle($this); [R6PBUI.Gfx]::DarkTree($this) })
    [void]$f.ShowDialog($form)
    $f.Dispose()
}
function New-Page($title) {
    $tp = New-Object System.Windows.Forms.TabPage
    $tp.Text = $title; $tp.BackColor = $Panel; $tp.ForeColor = $Text
    return $tp
}

$script:form = New-Object System.Windows.Forms.Form
$form.SuspendLayout()
$form.Text = 'R6 Ping Booster'
$form.Size = New-Object System.Drawing.Size(990, 740)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $Bg
$form.ForeColor = $Text
$form.Font = $Font

$form.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($form, $true, $null)
$form.Controls.Add((New-Lbl 'R6 PING BOOSTER' 62 8 360 36 $FontHead $Accent))
$form.Controls.Add((New-Lbl "Rainbow Six Siege  ·  v$AppVersion  ·  todo se puede revertir" 64 44 360 20 $FontSm $Muted))
# Fondo del encabezado con degradado y el logo
$form.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $k = $script:DpiScale; if (-not $k) { $k = 1.0 }
    $r = New-Object System.Drawing.Rectangle(0, 0, $s.ClientSize.Width, [int](72 * $k))
    $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, [System.Drawing.Color]::FromArgb(36, 40, 52), $Bg, 90.0)
    $g.FillRectangle($br, $r); $br.Dispose()
    if ($script:LogoBmp) {
        $g.InterpolationMode = 'HighQualityBicubic'
        $g.DrawImage($script:LogoBmp, [int](14 * $k), [int](12 * $k), [int](42 * $k), [int](42 * $k))
    }
})
$script:lblStatus = New-Object R6PBUI.Badge
$lblStatus.Location = New-Object System.Drawing.Point(430, 14); $lblStatus.Size = New-Object System.Drawing.Size(172, 26)
$lblStatus.Font = $FontSm; $lblStatus.ForeColor = $Text
$script:lblAutoBadge = New-Object R6PBUI.Badge
$lblAutoBadge.Location = New-Object System.Drawing.Point(608, 14); $lblAutoBadge.Size = New-Object System.Drawing.Size(172, 26)
$lblAutoBadge.Font = $FontSm; $lblAutoBadge.ForeColor = $Text
$form.Controls.AddRange(@($script:lblStatus, $script:lblAutoBadge))
$lblUpdate = New-Lbl '' 432 46 350 20 $FontBold $Good
$lblUpdate.Cursor = [System.Windows.Forms.Cursors]::Hand
$lblUpdate.Add_Click({ Start-Process $RepoUrl })
$form.Controls.Add($lblUpdate)
$btnPlay = New-Btn '▶  JUGAR R6' 790 16 172 46 -Primary
$btnPlay.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnPlay)
$script:AudioOn = $false
function Update-Status {
    if (-not $script:lblStatus) { return }
    $n = $script:Backup.Count
    if ($n -eq 0) { $script:lblStatus.Text = 'Sin cambios aplicados'; $script:lblStatus.DotColor = $Muted }
    elseif ($n -eq 1) { $script:lblStatus.Text = '1 cambio aplicado'; $script:lblStatus.DotColor = $Good }
    else { $script:lblStatus.Text = "$n cambios aplicados"; $script:lblStatus.DotColor = $Good }
    if ($script:AudioOn) { $script:lblAutoBadge.Text = 'Modo juego: ACTIVO'; $script:lblAutoBadge.DotColor = $Good }
    else { $script:lblAutoBadge.Text = 'Modo juego: apagado'; $script:lblAutoBadge.DotColor = $Muted }
    $script:lblStatus.Invalidate(); $script:lblAutoBadge.Invalidate()
}

$script:tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(10, 112)
$tabs.Size = New-Object System.Drawing.Size(954, 424)
$tabs.DrawMode = 'OwnerDrawFixed'
$tabs.SizeMode = 'Fixed'
$tabs.ItemSize = New-Object System.Drawing.Size(0, 1)
$tabs.Add_DrawItem({
    param($s, $e)
    $sel = ($e.Index -eq $s.SelectedIndex)
    $bgc = $Panel2; $fgc = $Text
    if ($sel) { $bgc = $Accent; $fgc = [System.Drawing.Color]::Black }
    $e.Graphics.FillRectangle((New-Object System.Drawing.SolidBrush $bgc), $e.Bounds)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $rect = New-Object System.Drawing.RectangleF($e.Bounds.X, $e.Bounds.Y, $e.Bounds.Width, $e.Bounds.Height)
    $e.Graphics.DrawString($s.TabPages[$e.Index].Text, $FontBold, (New-Object System.Drawing.SolidBrush $fgc), $rect, $sf)
})
# Contenedor que recorta el borde blanco del control de pestañas
$tabHost = New-Object System.Windows.Forms.Panel
$tabHost.Location = New-Object System.Drawing.Point(10, 112); $tabHost.Size = New-Object System.Drawing.Size(954, 424)
$tabHost.BackColor = $Panel
$tabHost.Controls.Add($tabs)
$form.Controls.Add($tabHost)
function Fit-Tabs {
    # Los bordes del control de pestañas quedan fuera del contenedor; solo se ve el contenido
    $dr = $tabs.DisplayRectangle
    $l = $dr.X; $t = $dr.Y; $r = $tabs.Width - $dr.Right; $b = $tabs.Height - $dr.Bottom
    $tabs.Location = New-Object System.Drawing.Point(-$l, -$t)
    $tabs.Size = New-Object System.Drawing.Size(($tabHost.Width + $l + $r), ($tabHost.Height + $t + $b))
}

# ---------- Registro ----------
$logCard = New-Object R6PBUI.Card
$logCard.Location = New-Object System.Drawing.Point(10, 540); $logCard.Size = New-Object System.Drawing.Size(954, 150)
$logCard.BackColor = $LogBg
$form.Controls.Add($logCard)
$logCard.Controls.Add((New-Lbl 'REGISTRO DE ACTIVIDAD' 14 9 300 18 $FontBold $Muted))
$btnLogClear = New-Btn 'Limpiar' 750 6 82 24
$btnLogClear.Font = $FontSm
$btnLogFolder = New-Btn 'Abrir carpeta' 838 6 108 24
$btnLogFolder.Font = $FontSm
$logCard.Controls.AddRange(@($btnLogClear, $btnLogFolder))
$btnLogClear.Add_Click({ $script:LogBox.Clear() })
$btnLogFolder.Add_Click({ Start-Process explorer.exe $AppDir })
$script:LogBox = New-Object System.Windows.Forms.RichTextBox
$LogBox.ReadOnly = $true; $LogBox.ScrollBars = 'Vertical'; $LogBox.DetectUrls = $false
$LogBox.Location = New-Object System.Drawing.Point(14, 34)
$LogBox.Size = New-Object System.Drawing.Size(930, 108)
$LogBox.BackColor = $LogBg
$LogBox.ForeColor = $Text; $LogBox.BorderStyle = 'None'
$LogBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$logCard.Controls.Add($LogBox)

# ==========================================================
#  PESTAÑA 1: DIAGNÓSTICO
# ==========================================================
$tpDiag = New-Page '1. Diagnóstico'
$tabs.TabPages.Add($tpDiag)

$btnTest = New-Btn 'Probar mi conexión' 14 14 200 38 -Primary
$btnDns  = New-Btn 'Medir velocidad de DNS' 224 14 180 38
$btnBloat = New-Btn 'Ping con carga' 412 14 162 38
$tpDiag.Controls.AddRange(@($btnTest, $btnDns, $btnBloat))

$lv = New-Object System.Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $false
$lv.Location = New-Object System.Drawing.Point(14, 62)
$lv.Size = New-Object System.Drawing.Size(560, 170)
$lv.BackColor = $Bg; $lv.ForeColor = $Text; $lv.BorderStyle = 'None'
foreach ($c in @(@('Destino',170), @('Promedio',78), @('Mín',60), @('Máx',60), @('Jitter',70), @('Pérdida',70))) {
    [void]$lv.Columns.Add($c[0], $c[1])
}
$tpDiag.Controls.Add($lv)

$lblVerdict = New-Lbl 'Presiona "Probar mi conexión" para analizar tu red (tarda unos 20 segundos).' 14 242 560 150 $Font $Text
$tpDiag.Controls.Add($lblVerdict)

# Monitor en vivo
$tpDiag.Controls.Add((New-Lbl 'MONITOR DE PING EN VIVO' 595 14 320 20 $FontBold $Accent))
$tpDiag.Controls.Add((New-Lbl 'Servidor a medir:' 595 40 110 20 $FontSm $Muted))
$txtHost = New-Object System.Windows.Forms.TextBox
$txtHost.Text = '1.1.1.1'; $txtHost.Location = New-Object System.Drawing.Point(705, 37)
$txtHost.Size = New-Object System.Drawing.Size(120, 24)
$txtHost.BackColor = $Panel2; $txtHost.ForeColor = $Text; $txtHost.BorderStyle = 'FixedSingle'
$tpDiag.Controls.Add($txtHost)
$btnLive = New-Btn 'Iniciar' 835 34 90 30 -Primary
$tpDiag.Controls.Add($btnLive)
$lblLive = New-Lbl '-- ms' 595 70 330 50 $FontBig $Muted
$lblLive.TextAlign = 'MiddleCenter'
$tpDiag.Controls.Add($lblLive)
$lblLiveStats = New-Lbl '' 595 122 330 20 $FontSm $Muted
$lblLiveStats.TextAlign = 'MiddleCenter'
$tpDiag.Controls.Add($lblLiveStats)

$graph = New-Object System.Windows.Forms.Panel
$graph.Location = New-Object System.Drawing.Point(595, 148)
$graph.Size = New-Object System.Drawing.Size(330, 160)
$graph.BackColor = $Bg
$graph.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($graph, $true, $null)
$tpDiag.Controls.Add($graph)
$tpDiag.Controls.Add((New-Lbl 'Déjalo corriendo mientras juegas para ver picos y pérdidas (últimos 60 s).' 595 314 330 40 $FontSm $Muted))

$script:LiveHist = New-Object 'System.Collections.Generic.List[double]'
$graph.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $w = $s.Width; $h = $s.Height
    $gridPen = New-Object System.Drawing.Pen($Panel2, 1)
    for ($k = 1; $k -lt 4; $k++) { $g.DrawLine($gridPen, 0, [int]($h * $k / 4), $w, [int]($h * $k / 4)) }
    $vals = $script:LiveHist
    if ($vals.Count -lt 2) { return }
    $ok = @($vals | Where-Object { $_ -ge 0 })
    $max = 50
    if ($ok.Count -gt 0) { $max = [math]::Max(50, ($ok | Measure-Object -Maximum).Maximum * 1.25) }
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    $step = $w / 59.0
    for ($i = 0; $i -lt $vals.Count; $i++) {
        $x = $w - ($vals.Count - 1 - $i) * $step
        $v = $vals[$i]
        if ($v -lt 0) {
            $g.FillRectangle((New-Object System.Drawing.SolidBrush $Bad), [float]($x - 2), 0, 4, $h)
            $y = 2
        } else { $y = $h - ($v / $max) * ($h - 4) - 2 }
        $pts.Add((New-Object System.Drawing.PointF([float]$x, [float]$y)))
    }
    $g.DrawLines((New-Object System.Drawing.Pen($Accent, 2)), $pts.ToArray())
    $g.DrawString(("{0:N0} ms" -f $max), $FontSm, (New-Object System.Drawing.SolidBrush $Muted), 4, 2)
})

$script:LivePinger = New-Object System.Net.NetworkInformation.Ping
$script:LiveTask = $null
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({
    if ($null -ne $script:LiveTask) {
        if (-not $script:LiveTask.IsCompleted) { return }
        $v = -1
        if (-not $script:LiveTask.IsFaulted) {
            $r = $script:LiveTask.Result
            if ($r.Status -eq 'Success') { $v = [double]$r.RoundtripTime }
        }
        $script:LiveHist.Add($v)
        if ($script:LiveHist.Count -gt 60) { $script:LiveHist.RemoveAt(0) }
        if ($v -lt 0) { $lblLive.Text = 'PERDIDO'; $lblLive.ForeColor = $Bad }
        else {
            $lblLive.Text = "$v ms"
            if ($v -lt 50) { $lblLive.ForeColor = $Good } elseif ($v -lt 100) { $lblLive.ForeColor = $Warn } else { $lblLive.ForeColor = $Bad }
        }
        $ok = @($script:LiveHist | Where-Object { $_ -ge 0 })
        $lost = $script:LiveHist.Count - $ok.Count
        if ($ok.Count -gt 0) {
            $st = $ok | Measure-Object -Average -Maximum
            $lblLiveStats.Text = ('Promedio {0:N0} ms  ·  Máx {1:N0} ms  ·  Perdidos {2}' -f $st.Average, $st.Maximum, $lost)
        }
        $graph.Invalidate()
    }
    try { $script:LiveTask = $script:LivePinger.SendPingAsync($txtHost.Text.Trim(), 1000) } catch { $script:LiveTask = $null }
})
$btnLive.Add_Click({
    if ($timer.Enabled) {
        $timer.Stop(); $btnLive.Text = 'Iniciar'
    } else {
        $script:LiveHist.Clear(); $script:LiveTask = $null
        $timer.Start(); $btnLive.Text = 'Detener'
    }
})

$btnTest.Add_Click({
    Set-Busy $true
    $lv.Items.Clear()
    $lblVerdict.Text = 'Midiendo... no uses internet mientras tanto.'
    Log '=== Diagnóstico de conexión ==='
    $adapters = @(Get-ActiveAdapters)
    $wifi = $false
    foreach ($a in $adapters) { if (Test-IsWifi $a) { $wifi = $true }; Log "  Adaptador activo: $($a.Name) ($($a.LinkSpeed))" }

    $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop
    $targets = @()
    if ($gw) { $targets += @{ Label = "Tu router ($gw)"; Host = $gw } }
    $targets += @{ Label = 'Cloudflare (1.1.1.1)'; Host = '1.1.1.1' }
    $targets += @{ Label = 'Google (8.8.8.8)';     Host = '8.8.8.8' }
    $targets += @{ Label = 'Quad9 (9.9.9.9)';      Host = '9.9.9.9' }

    $res = @{}
    foreach ($t in $targets) {
        Log "  Midiendo $($t.Label)..."
        $m = Measure-Ping $t.Host 20
        $res[$t.Label] = $m
        $it = New-Object System.Windows.Forms.ListViewItem($t.Label)
        if ($null -eq $m.Avg) {
            [void]$it.SubItems.AddRange(@('sin resp.', '-', '-', '-', "$($m.Loss)%"))
        } else {
            [void]$it.SubItems.AddRange(@("$($m.Avg) ms", "$($m.Min)", "$($m.Max)", "$($m.Jitter) ms", "$($m.Loss)%"))
        }
        [void]$lv.Items.Add($it)
        [System.Windows.Forms.Application]::DoEvents()
    }

    # Veredicto
    $msgs = @()
    $gwRes = $null; if ($gw) { $gwRes = $res["Tu router ($gw)"] }
    $net = @($res.Values | Where-Object { $_.Target -ne $gw -and $null -ne $_.Avg })
    $bestNet = $net | Sort-Object Avg | Select-Object -First 1
    $maxLoss = ($res.Values | Measure-Object -Property Loss -Maximum).Maximum
    if ($wifi) { $msgs += '• Estás por Wi-Fi. Conectarte por cable Ethernet es el cambio que más baja el ping y los picos.' }
    if ($gwRes -and $null -ne $gwRes.Avg -and ($gwRes.Avg -gt 5 -or $gwRes.Jitter -gt 3)) {
        $msgs += "• Tu red local agrega $($gwRes.Avg) ms (jitter $($gwRes.Jitter) ms). Lo normal por cable es 1-2 ms: revisa Wi-Fi, cable o router."
    }
    if ($maxLoss -gt 0) { $msgs += "• Hay pérdida de paquetes (hasta $maxLoss%). Reinicia el router y revisa el cable; si sigue, llama a tu proveedor." }
    if ($bestNet -and $bestNet.Jitter -gt 8) { $msgs += '• Jitter alto: algo está usando tu internet (descargas, streaming u otra persona en tu red).' }
    if ($bestNet -and $bestNet.Avg -gt 60) { $msgs += '• Latencia a internet alta: puede ser tu proveedor o la distancia. Elige el servidor más cercano en la sección Servidor.' }
    if ($msgs.Count -eq 0) {
        $lblVerdict.ForeColor = $Good
        $lblVerdict.Text = '✔ Tu conexión se ve bien: baja latencia, sin pérdidas y jitter estable. Aplica las optimizaciones de la sección Optimizar para exprimirla.'
    } else {
        $lblVerdict.ForeColor = $Warn
        $lblVerdict.Text = ($msgs -join "`n")
    }
    Log '=== Diagnóstico terminado ==='
    Set-Busy $false
})

$btnBloat.Add_Click({
    Set-Busy $true
    $lblVerdict.ForeColor = $Text
    $lblVerdict.Text = "Midiendo tu ping en reposo y con la conexión llena de descargas (unos 15 s)...`nAsí se ve si tu router deja que el ping suba cuando alguien descarga o ve videos (bufferbloat)."
    Log '=== Prueba de ping con carga (bufferbloat) ==='
    $r = $null
    try { $r = Test-Bufferbloat } catch { Log "  Error: $($_.Exception.Message)" }
    Set-Busy $false
    if (-not $r) { $lblVerdict.ForeColor = $Bad; $lblVerdict.Text = 'No se pudo completar la prueba (sin internet o el servidor de prueba no respondió).'; return }
    foreach ($pair in @(@('Reposo (1.1.1.1)', $r.Idle), @('Con descarga llena', $r.Loaded))) {
        $m = $pair[1]
        $it = New-Object System.Windows.Forms.ListViewItem($pair[0])
        [void]$it.SubItems.AddRange(@("$($m.Avg) ms", "$($m.Min)", "$($m.Max)", "$($m.Jitter) ms", "$($m.Loss)%"))
        [void]$lv.Items.Add($it)
    }
    Log "  Reposo $($r.Idle.Avg) ms  ->  con carga $($r.Loaded.Avg) ms  (+$($r.Added) ms). Calificación: $($r.Grade)"
    if ($r.Grade -in 'A+', 'A') {
        $lblVerdict.ForeColor = $Good
        $lblVerdict.Text = "Calificación $($r.Grade): con la conexión llena tu ping solo sube $($r.Added) ms. Tu router maneja bien el tráfico."
    } elseif ($r.Grade -eq 'B') {
        $lblVerdict.ForeColor = $Warn
        $lblVerdict.Text = "Calificación B: con descargas tu ping sube $($r.Added) ms. Se nota poco, pero evita descargas grandes mientras juegas."
    } else {
        $lblVerdict.ForeColor = $Bad
        $lblVerdict.Text = "Calificación $($r.Grade): cuando algo descarga, tu ping sube $($r.Added) ms. Eso causa los picos de lag.`nSolución: activa QoS / SQM ('Smart Queue') en tu router, o limita la velocidad de descargas (Steam, Windows Update, streaming) mientras juegas."
    }
})

$btnDns.Add_Click({
    Set-Busy $true
    Log '=== Midiendo velocidad de DNS ==='
    $r = Test-DnsSpeed
    foreach ($x in $r) { Log ("  {0,-24} {1,7} ms" -f $x.Name, $x.Ms) }
    $best = $r | Select-Object -First 1
    $script:BestDns = $best.Name
    Log "  El más rápido: $($best.Name). Se usará al aplicar 'Usar el DNS más rápido'."
    Set-Busy $false
    Show-Msg "DNS más rápido para ti: $($best.Name) ($($best.Ms) ms).`n`nSe usará cuando apliques la optimización 'Usar el DNS más rápido' en la sección Optimizar."
})

# ==========================================================
#  PESTAÑA 2: OPTIMIZAR
# ==========================================================
$tpOpt = New-Page '2. Optimizar'
$tabs.TabPages.Add($tpOpt)

$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Location = New-Object System.Drawing.Point(10, 10)
$flow.Size = New-Object System.Drawing.Size(610, 395)
$flow.FlowDirection = 'TopDown'; $flow.WrapContents = $false; $flow.AutoScroll = $true
$flow.BackColor = $Panel
$tpOpt.Controls.Add($flow)

$script:OptChecks = @()
foreach ($o in $script:Opts) {
    $cb = New-Object R6PBUI.Chk
    $cb.Text = $o.Title; $cb.Font = $FontBold; $cb.ForeColor = $Text
    $cb.AutoSize = $false; $cb.Size = New-Object System.Drawing.Size(570, 22)
    $cb.Checked = $o.Rec; $cb.Tag = $o
    $cb.Margin = New-Object System.Windows.Forms.Padding(4, 6, 0, 0)
    $d = New-Lbl $o.Desc 0 0 560 18 $FontSm $Muted
    $d.Margin = New-Object System.Windows.Forms.Padding(24, 0, 0, 4)
    $flow.Controls.Add($cb); $flow.Controls.Add($d)
    $script:OptChecks += $cb
}

$btnRec     = New-Btn 'Marcar recomendadas' 640 12 280 36
$btnApply   = New-Btn 'APLICAR SELECCIONADAS' 640 56 280 46 -Primary
$btnRestore = New-Btn 'Restaurar todo como estaba' 640 110 280 36
$tpOpt.Controls.AddRange(@($btnRec, $btnApply, $btnRestore))
$tpOpt.Controls.Add((New-Lbl 'HERRAMIENTAS RÁPIDAS' 640 166 280 20 $FontBold $Accent))
$btnKill  = New-Btn 'Cerrar apps que usan internet' 640 190 280 36
$btnGame  = New-Btn 'Subir prioridad de R6 (abierto)' 640 232 280 36
$btnReset = New-Btn 'Flush DNS + Winsock reset (reinicia)' 640 274 280 36
$tpOpt.Controls.AddRange(@($btnKill, $btnGame, $btnReset))
$tpOpt.Controls.Add((New-Lbl 'Tip: ejecuta primero el diagnóstico y la medición de DNS en la sección Diagnóstico. Reinicia la PC después de aplicar.' 640 320 280 60 $FontSm $Muted))

$btnRec.Add_Click({ foreach ($cb in $script:OptChecks) { $cb.Checked = [bool]$cb.Tag.Rec } })

$btnApply.Add_Click({
    $sel = @($script:OptChecks | Where-Object { $_.Checked })
    if ($sel.Count -eq 0) { Show-Msg 'Selecciona al menos una optimización.'; return }
    Set-Busy $true
    Log '=== Aplicando optimizaciones ==='
    foreach ($cb in $sel) {
        $o = $cb.Tag
        Log "> $($o.Title)"
        try { & $o.Run } catch { Log "  Error: $($_.Exception.Message)" }
    }
    Log "=== Listo. Respaldo guardado en $BackupFile ==="
    Set-Busy $false
    Show-Msg "Optimizaciones aplicadas.`n`nReinicia tu PC para que todos los cambios tengan efecto.`nSi algo no te gusta, usa 'Restaurar todo como estaba'."
})

$btnRestore.Add_Click({
    if (-not (Ask '¿Revertir todos los cambios que hizo esta app a como estaban originalmente?')) { return }
    Set-Busy $true; Restore-All; Set-Busy $false
    Show-Msg 'Configuración original restaurada. Reinicia tu PC.'
})

$BgApps = 'OneDrive', 'Dropbox', 'GoogleDriveFS', 'MEGAsync', 'iCloudDrive', 'qbittorrent', 'uTorrent', 'BitTorrent', 'Deluge', 'transmission-qt', 'Free Download Manager', 'IDMan'
$btnKill.Add_Click({
    $procs = @(Get-Process -Name $BgApps -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) {
        Show-Msg "No hay apps de descargas/sincronización abiertas.`n`nRecuerda pausar descargas en Steam, Ubisoft Connect, Epic o Battle.net antes de jugar."
        return
    }
    $names = ($procs | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
    if (Ask "Se cerrarán estas apps que consumen internet:`n`n$names`n`n¿Continuar?") {
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Log "  Apps cerradas: $names"
    }
})

$btnGame.Add_Click({
    $procs = @(Get-Process -Name 'RainbowSix', 'RainbowSix_Vulkan', 'RainbowSix_BE' -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { Show-Msg 'Abre Rainbow Six Siege primero y vuelve a presionar este botón.'; return }
    foreach ($p in $procs) {
        try { $p.PriorityClass = 'High'; Log "  $($p.ProcessName): prioridad alta." }
        catch { Log "  $($p.ProcessName): el anticheat no permite cambiarla en vivo. Usa la opción 'Prioridad alta permanente para R6'." }
    }
})

$btnReset.Add_Click({
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) {
        Show-Msg 'Cierra Rainbow Six Siege por completo antes de reparar la red.' 'Warning'; return
    }
    if (-not (Ask "Se ejecutará:`n`n  ipconfig /flushdns`n  netsh winsock reset`n`nSoluciona pérdida de paquetes y picos causados por una red dañada (programas, VPNs). Tendrás que reiniciar la PC. ¿Continuar?")) { return }
    Set-Busy $true
    Log '=== Reparando red (flushdns + winsock reset) ==='
    ipconfig /flushdns | Out-Null;  Log '  Caché DNS limpiada.'
    netsh winsock reset | Out-Null; Log '  Winsock restablecido.'
    Set-Busy $false
    if (Ask '¿Reiniciar la PC ahora?') { Restart-Computer -Force }
})

# ==========================================================
#  PESTAÑA 3: SERVIDOR DE R6
# ==========================================================
$tpSrv = New-Page '3. Servidor'
$tabs.TabPages.Add($tpSrv)

$tpSrv.Controls.Add((New-Lbl 'Paso 1: revisa que los servidores de Ubisoft estén bien. Paso 2: mide el ping a cada región y guarda la más baja.' 14 10 910 20 $Font $Text))

$btnStatus = New-Btn 'Ver estado de servidores' 14 36 200 32
$tpSrv.Controls.Add($btnStatus)
$tpSrv.Controls.Add((New-Lbl 'Si aparece "Degradado" o "Mantenimiento", espera a que vuelva a la normalidad: el lag es de Ubisoft, no tuyo.' 222 42 700 20 $FontSm $Muted))

$tpSrv.Controls.Add((New-Lbl 'Perfil:' 14 82 50 22 $FontBold $Muted))
$cbProfile = New-Object System.Windows.Forms.ComboBox
$cbProfile.DropDownStyle = 'DropDownList'
$cbProfile.Location = New-Object System.Drawing.Point(66, 79); $cbProfile.Size = New-Object System.Drawing.Size(340, 24)
$cbProfile.BackColor = $Panel2; $cbProfile.ForeColor = $Text; $cbProfile.FlatStyle = 'Flat'
$tpSrv.Controls.Add($cbProfile)
$btnFind = New-Btn 'Buscar' 412 76 80 30
$tpSrv.Controls.Add($btnFind)
$tpSrv.Controls.Add((New-Lbl 'Actual:' 506 82 55 22 $FontBold $Muted))
$lblCur = New-Lbl '-' 562 82 360 22 $FontBold $Accent
$tpSrv.Controls.Add($lblCur)

$lvSrv = New-Object System.Windows.Forms.ListView
$lvSrv.View = 'Details'; $lvSrv.FullRowSelect = $true; $lvSrv.MultiSelect = $false; $lvSrv.HideSelection = $false
$lvSrv.Location = New-Object System.Drawing.Point(14, 116)
$lvSrv.Size = New-Object System.Drawing.Size(600, 280)
$lvSrv.BackColor = $Bg; $lvSrv.ForeColor = $Text; $lvSrv.BorderStyle = 'None'
[void]$lvSrv.Columns.Add('Región', 270); [void]$lvSrv.Columns.Add('Valor en el archivo', 220); [void]$lvSrv.Columns.Add('Ping', 90)
$tpSrv.Controls.Add($lvSrv)

$btnPingSrv = New-Btn 'MEDIR PING A CADA REGIÓN' 630 116 290 42 -Primary
$btnSave    = New-Btn 'Guardar región seleccionada' 630 166 290 36
$btnDefault = New-Btn 'Volver a automático (default)' 630 208 290 36
$btnFolder  = New-Btn 'Abrir carpeta del archivo' 630 250 290 36
$tpSrv.Controls.AddRange(@($btnPingSrv, $btnSave, $btnDefault, $btnFolder))
$tpSrv.Controls.Add((New-Lbl "La lista sale de tu GameSettings.ini. El ping se mide a las regiones GameLift (AWS). Cierra el juego antes de guardar; después revisa tu ping en el marcador de la partida. Si empeora, vuelve a automático." 630 294 290 100 $FontSm $Muted))

$script:IniList = @()
function Refresh-Profiles {
    $cbProfile.Items.Clear(); $lvSrv.Items.Clear()
    $script:IniList = @(Find-R6Profiles)
    if ($script:IniList.Count -eq 0) {
        $lblCur.Text = 'No se encontró GameSettings.ini (abre R6 una vez)'
        return
    }
    foreach ($ini in $script:IniList) { [void]$cbProfile.Items.Add((Split-Path (Split-Path $ini -Parent) -Leaf)) }
    $cbProfile.SelectedIndex = 0
}
function Load-Regions {
    $lvSrv.Items.Clear()
    $i = $cbProfile.SelectedIndex
    if ($i -lt 0) { return }
    $ini = $script:IniList[$i]
    $cur = Get-DataCenter $ini
    if ($cur) { $lblCur.Text = "$cur" } else { $lblCur.Text = '(no definido = automático)' }
    foreach ($v in (Get-DataCenterOptions $ini)) {
        $it = New-Object System.Windows.Forms.ListViewItem((Get-DataCenterLabel $v))
        [void]$it.SubItems.Add($v); [void]$it.SubItems.Add('')
        $it.Tag = $v
        if ($v -eq $cur) { $it.ForeColor = $Accent; $it.Selected = $true }
        [void]$lvSrv.Items.Add($it)
    }
}
function Save-Region([string]$value) {
    $i = $cbProfile.SelectedIndex
    if ($i -lt 0) { Show-Msg 'No hay perfil de R6 seleccionado.'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) {
        Show-Msg 'Cierra Rainbow Six Siege por completo primero; si no, el juego sobrescribe el cambio al salir.' 'Warning'; return
    }
    try {
        $v = Set-DataCenter $script:IniList[$i] $value
        Log "  Servidor de R6 cambiado a: DataCenterHint=$v"
        Load-Regions
        Show-Msg "Guardado: DataCenterHint=$v`n`nAbre Siege, entra a una partida y revisa tu ping en el marcador."
    } catch {
        Log "  Error al guardar servidor: $($_.Exception.Message)"
        Show-Msg "No se pudo guardar: $($_.Exception.Message)" 'Error'
    }
}

$cbProfile.Add_SelectedIndexChanged({ Load-Regions })
$btnFind.Add_Click({ Refresh-Profiles })
$btnStatus.Add_Click({ Start-Process 'https://www.ubisoft.com/en-us/game/rainbow-six/siege/status' })
$btnFolder.Add_Click({
    $i = $cbProfile.SelectedIndex
    if ($i -ge 0) { Start-Process explorer.exe (Split-Path $script:IniList[$i] -Parent) }
})
$btnSave.Add_Click({
    if ($lvSrv.SelectedItems.Count -eq 0) { Show-Msg 'Selecciona una región de la lista.'; return }
    Save-Region ([string]$lvSrv.SelectedItems[0].Tag)
})
$btnDefault.Add_Click({ Save-Region 'default' })

$btnPingSrv.Add_Click({
    if ($lvSrv.Items.Count -eq 0) { Show-Msg 'No hay regiones cargadas. Presiona "Buscar".'; return }
    Set-Busy $true
    Log '=== Midiendo ping a regiones de R6 ==='
    $bestItem = $null; $bestMs = $null
    foreach ($it in $lvSrv.Items) {
        $aws = Get-AwsRegion ([string]$it.Tag)
        if (-not $aws) { $it.SubItems[2].Text = '—'; continue }
        $it.SubItems[2].Text = '...'
        [System.Windows.Forms.Application]::DoEvents()
        $ms = Measure-RegionPing $aws
        if ($null -eq $ms) { $it.SubItems[2].Text = 'sin resp.'; continue }
        $it.SubItems[2].Text = "$ms ms"
        $it.UseItemStyleForSubItems = $false
        if ($ms -lt 60) { $it.SubItems[2].ForeColor = $Good } elseif ($ms -lt 120) { $it.SubItems[2].ForeColor = $Warn } else { $it.SubItems[2].ForeColor = $Bad }
        Log ("  {0,-28} {1} ms" -f $it.Tag, $ms)
        if ($null -eq $bestMs -or $ms -lt $bestMs) { $bestMs = $ms; $bestItem = $it }
    }
    Set-Busy $false
    if ($bestItem) {
        foreach ($it in $lvSrv.Items) { $it.Selected = $false }
        $bestItem.Selected = $true; $bestItem.EnsureVisible()
        Log "  Mejor región: $($bestItem.Tag) ($bestMs ms)"
        if (Ask "La región con menor ping es:`n`n$($bestItem.Text)`n$($bestItem.Tag)  ($bestMs ms)`n`n¿Guardarla como tu servidor?") {
            Save-Region ([string]$bestItem.Tag)
        }
    } else {
        Show-Msg "No se pudo medir ninguna región GameLift de tu lista (tu archivo usa regiones PlayFab o no hubo respuesta).`n`nPrueba un par de regiones cercanas y compara el ping en el marcador del juego."
    }
})

# ==========================================================
#  PESTAÑA 4: CONSEJOS
# ==========================================================
$tpTips = New-Page '4. Consejos'
$tabs.TabPages.Add($tpTips)
$tpTips.Controls.Add((New-Lbl 'LO QUE MÁS BAJA EL PING' 14 9 210 20 $FontBold $Accent))
$tpTips.Controls.Add((New-Lbl 'en orden de impacto' 222 11 200 18 $FontSm $Muted))
$tipItems = @(
    @('Cable Ethernet, no Wi-Fi', 'Elimina picos y pérdidas. Si no puedes, usa la banda de 5 GHz y acércate al router.'),
    @('El servidor correcto', 'Un data center lejano suma 50-150 ms sin importar tu internet. Elígelo en la sección Servidor.'),
    @('Que nadie más descargue', 'Streaming 4K, descargas de juegos, actualizaciones o subidas a la nube en tu casa disparan el ping.'),
    @('QoS / SQM en tu router', 'Si tu router lo tiene, actívalo y prioriza tu PC: evita el ping que sube cuando la red se llena (bufferbloat).'),
    @('Reinicia router y módem', 'Una vez por semana: desconéctalos 30 segundos y vuelve a conectarlos.'),
    @('Sin VPN ni proxy', 'Desactívalos mientras juegas. Un VPN "para juegos" casi nunca te da una mejor ruta.'),
    @('Si con cable el ping sigue alto', 'Es tu proveedor o la distancia: ningún programa lo arregla. Pide que revisen tu línea o cambia de plan.'),
    @('Nota honesta', 'Ningún programa acorta la distancia al servidor. Esta app quita los retrasos de tu PC y de tu red local, que es donde suelen estar los picos y el lag.')
)
for ($i = 0; $i -lt $tipItems.Count; $i++) {
    $col = $i % 2; $row = [math]::Floor($i / 2)
    $tc = New-Object R6PBUI.Card
    $tc.Location = New-Object System.Drawing.Point((6 + $col * 466), (36 + $row * 95)); $tc.Size = New-Object System.Drawing.Size(460, 88)
    $tc.BackColor = $CardBg
    $num = New-Object R6PBUI.Card
    $num.Radius = 15; $num.Location = New-Object System.Drawing.Point(14, 14); $num.Size = New-Object System.Drawing.Size(30, 30)
    $numTxt = [string]($i + 1); $num.BackColor = $Accent; $numFg = [System.Drawing.Color]::Black
    if ($i -eq $tipItems.Count - 1) { $numTxt = 'i'; $num.BackColor = [System.Drawing.Color]::FromArgb(90, 150, 240); $numFg = [System.Drawing.Color]::White }
    $nl = New-Lbl $numTxt 0 0 30 30 $FontBold $numFg
    $nl.TextAlign = 'MiddleCenter'
    $num.Controls.Add($nl)
    $tc.Controls.Add($num)
    $tc.Controls.Add((New-Lbl $tipItems[$i][0] 56 12 260 22 (New-Object System.Drawing.Font('Segoe UI', 10.5, [System.Drawing.FontStyle]::Bold)) $Text))
    $tc.Controls.Add((New-Lbl $tipItems[$i][1] 57 36 392 48 $FontSm $Muted))
    if ($i -eq 3) {
        $lnkBloat = New-Object System.Windows.Forms.LinkLabel
        $lnkBloat.Text = 'Medir mi bufferbloat'; $lnkBloat.Font = $FontSm
        $lnkBloat.LinkColor = $Accent; $lnkBloat.ActiveLinkColor = $Text; $lnkBloat.BackColor = [System.Drawing.Color]::Transparent
        $lnkBloat.Location = New-Object System.Drawing.Point(318, 15); $lnkBloat.Size = New-Object System.Drawing.Size(130, 18); $lnkBloat.TextAlign = 'TopRight'
        $lnkBloat.Add_LinkClicked({ Start-Process 'https://www.waveform.com/tools/bufferbloat' })
        $tc.Controls.Add($lnkBloat); $lnkBloat.BringToFront()
    }
    $tpTips.Controls.Add($tc)
}

# ==========================================================
#  PESTAÑA 5: CONFIGURACIÓN DE PROS
# ==========================================================
$tpPro = New-Page '5. Pros'
$tabs.TabPages.Add($tpPro)

$tpPro.Controls.Add((New-Lbl 'Jugador:' 14 10 160 20 $FontBold $Muted))
$lbPros = New-Object System.Windows.Forms.ListBox
$lbPros.Location = New-Object System.Drawing.Point(14, 32)
$lbPros.Size = New-Object System.Drawing.Size(170, 200)
$lbPros.BackColor = $Panel2; $lbPros.ForeColor = $Text; $lbPros.BorderStyle = 'None'
$lbPros.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
foreach ($p in $Pros) { [void]$lbPros.Items.Add($p.Name) }
$tpPro.Controls.Add($lbPros)
$tpPro.Controls.Add((New-Lbl 'Se aplica al perfil de R6 elegido en la sección Servidor. Los pros cambian su config seguido: revisa la fecha.' 14 240 170 120 $FontSm $Muted))

$txtPro = New-Object System.Windows.Forms.RichTextBox
$txtPro.ReadOnly = $true; $txtPro.ScrollBars = 'Vertical'; $txtPro.DetectUrls = $false
$txtPro.Location = New-Object System.Drawing.Point(196, 10)
$txtPro.Size = New-Object System.Drawing.Size(440, 388)
$txtPro.BackColor = $CardBg; $txtPro.ForeColor = $Text; $txtPro.BorderStyle = 'None'
$txtPro.Font = New-Object System.Drawing.Font('Consolas', 9)
$tpPro.Controls.Add($txtPro)

$tpPro.Controls.Add((New-Lbl 'DPI de TU mouse:' 662 12 120 22 $FontBold $Muted))
$txtDpi = New-Object System.Windows.Forms.TextBox
$txtDpi.Text = '800'; $txtDpi.Location = New-Object System.Drawing.Point(787, 9)
$txtDpi.Size = New-Object System.Drawing.Size(70, 24)
$txtDpi.BackColor = $Panel2; $txtDpi.ForeColor = $Text; $txtDpi.BorderStyle = 'FixedSingle'
$tpPro.Controls.Add($txtDpi)

function New-Chk($caption, $y, $checked) {
    $c = New-Object R6PBUI.Chk
    $c.Text = $caption; $c.Checked = $checked; $c.ForeColor = $Text; $c.Font = $Font
    $c.Location = New-Object System.Drawing.Point(662, $y); $c.Size = New-Object System.Drawing.Size(262, 22)
    return $c
}
$chkAdapt = New-Chk 'Adaptar sensibilidad a mi DPI' 40 $true
$chkSens  = New-Chk 'Sensibilidad y ADS' 76 $true
$chkFov   = New-Chk 'Campo de visión (FOV)' 100 $true
$chkGfx   = New-Chk 'Gráficos' 124 $true
$chkDisp  = New-Chk 'Pantalla completa, sin VSync, Reflex' 148 $true
$chkWin   = New-Chk 'Mouse de Windows 6/11 sin acelerar' 172 $true
$chkRes   = New-Chk 'Resolución nativa (el juego estira)' 196 $true
$tpPro.Controls.AddRange(@($chkAdapt, $chkSens, $chkFov, $chkGfx, $chkDisp, $chkWin, $chkRes))

$btnApplyPro   = New-Btn 'APLICAR CONFIG' 662 226 262 44 -Primary
$btnRestorePro = New-Btn 'Volver a MI config del juego' 662 276 262 34
$tpPro.Controls.AddRange(@($btnApplyPro, $btnRestorePro))
$tpPro.Controls.Add((New-Lbl 'Antes del primer cambio se guarda tu config como GameSettings.ini.mi-config. Cierra el juego antes de aplicar y revisa los gráficos en el menú al entrar.' 662 316 262 82 $FontSm $Muted))

function Get-MyDpi { $d = 0; [void][int]::TryParse($txtDpi.Text.Trim(), [ref]$d); return $d }
function Update-ProView {
    $i = $lbPros.SelectedIndex
    if ($i -lt 0) { return }
    $pro = $Pros[$i]
    Set-RichText $txtPro (Get-ProText $pro (Get-MyDpi) $chkAdapt.Checked) -FirstIsTitle
    $btnApplyPro.Text = "APLICAR CONFIG DE $($pro.Name.ToUpper())"
    if (Get-Command Update-MouseView -ErrorAction SilentlyContinue) { Update-MouseView }
}
$lbPros.Add_SelectedIndexChanged({ Update-ProView })
$txtDpi.Add_TextChanged({ Update-ProView })
$chkAdapt.Add_CheckedChanged({ Update-ProView })

$btnApplyPro.Add_Click({
    $i = $lbPros.SelectedIndex
    if ($i -lt 0) { Show-Msg 'Elige un jugador.'; return }
    $pro = $Pros[$i]
    $p = $cbProfile.SelectedIndex
    if ($p -lt 0) { Show-Msg 'No se encontró tu GameSettings.ini. Ve a la sección Servidor y presiona "Buscar".'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) {
        Show-Msg 'Cierra Rainbow Six Siege por completo primero; si no, el juego sobrescribe los cambios al salir.' 'Warning'; return
    }
    $myDpi = Get-MyDpi
    if ($chkAdapt.Checked -and $myDpi -le 0) { Show-Msg 'Escribe el DPI de tu mouse (por ejemplo 400, 800 o 1600).'; return }
    if (-not (Ask "¿Aplicar la configuración de $($pro.Name) a tu perfil de R6?`n`nTu configuración actual se guarda y puedes volver a ella con 'Volver a MI config del juego'.")) { return }

    $ini = $script:IniList[$p]
    $mine = "$ini.mi-config"
    if (-not (Test-Path $mine)) { Copy-Item $ini $mine; Log "  Tu config original se guardó en $mine" }

    Set-Busy $true
    Log "=== Aplicando config de $($pro.Name) ==="
    try {
        $ch = Get-ProChanges $pro $myDpi $chkAdapt.Checked $chkSens.Checked $chkFov.Checked $chkGfx.Checked $chkDisp.Checked $chkRes.Checked
        $r = Set-IniKeys $ini $ch
        foreach ($c in $r.Applied) { Log "  ✔ $($c.Label)" }
        foreach ($c in $r.Skipped) { Log "  – No existe '$($c.Key)' en tu archivo (hazlo en el juego): $($c.Label)" }
        if ($chkWin.Checked) { Set-WindowsMouse6 }
        Log "=== Config de $($pro.Name) aplicada ($($r.Applied.Count) cambios) ==="
        $msg = "Listo: $($r.Applied.Count) ajustes de $($pro.Name) aplicados."
        if ($r.Skipped.Count -gt 0) { $msg += "`n$($r.Skipped.Count) ajustes no existen en tu versión del juego (están en el registro de abajo)." }
        $msg += "`n`nFalta hacer a mano:`n• DPI y Hz en el software de tu mouse"
        if ($chkAdapt.Checked) { $msg += " (deja tus $myDpi DPI, pon $($pro.Hz) Hz)" } else { $msg += " ($($pro.DPI) DPI, $($pro.Hz) Hz)" }
        $msg += " - la sección Mouse/Res. lo abre"
        $pend = @()
        if (-not $script:Learned["aspect|$($pro.Aspect)"]) { $pend += "relación de aspecto $($pro.Aspect)" }
        if ($pro.Brightness -and -not $script:Learned['brightness']) { $pend += "brillo $($pro.Brightness)" }
        if ($pro.RenderScaling -and -not $script:Learned['render']) { $pend += "render scaling $($pro.RenderScaling)" }
        if ($pend.Count -gt 0) { $msg += "`n• En el juego: " + ($pend -join ', ') + " (o enséñaselos a la app en la sección Mouse/Res.)" }
        $msg += "`n`nAl entrar al juego revisa el menú de gráficos por si alguno quedó en un nivel distinto."
        Set-Busy $false
        Show-Msg $msg
    } catch {
        Set-Busy $false
        Log "  Error: $($_.Exception.Message)"
        Show-Msg "No se pudo aplicar: $($_.Exception.Message)" 'Error'
    }
})

$btnRestorePro.Add_Click({
    $p = $cbProfile.SelectedIndex
    if ($p -lt 0) { Show-Msg 'No hay perfil de R6 seleccionado (sección Servidor).'; return }
    $ini = $script:IniList[$p]; $mine = "$ini.mi-config"
    if (-not (Test-Path $mine)) { Show-Msg 'Todavía no has aplicado ninguna config de pro en este perfil.'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) { Show-Msg 'Cierra el juego primero.' 'Warning'; return }
    if (-not (Ask '¿Regresar tu GameSettings.ini a como estaba antes de copiar configs de pros?')) { return }
    Copy-Item $mine $ini -Force
    Log '  GameSettings.ini restaurado a tu configuración original.'
    Load-Regions
    Show-Msg "Tu configuración del juego fue restaurada.`n(El mouse de Windows se revierte con 'Restaurar todo como estaba' en la sección Optimizar.)"
})

# ==========================================================
#  PESTAÑA 6: MOUSE Y PANTALLA
# ==========================================================
$tpMp = New-Page '6. Mouse/Res.'
$tabs.TabPages.Add($tpMp)

# ---- Columna izquierda: mouse + resolución estirada ----
$tpMp.Controls.Add((New-Lbl 'TU MOUSE' 14 10 300 20 $FontBold $Accent))
$lblMice = New-Lbl 'Buscando...' 14 32 440 20 $Font $Text
$tpMp.Controls.Add($lblMice)
$lblMouseTarget = New-Lbl '' 14 54 440 40 $FontSm $Muted
$tpMp.Controls.Add($lblMouseTarget)
$btnMouseSoft = New-Btn 'Abrir el software de mi mouse' 14 96 250 34 -Primary
$tpMp.Controls.Add($btnMouseSoft)
$tpMp.Controls.Add((New-Lbl 'El DPI y los Hz viven dentro del mouse: solo el software de tu marca los cambia.' 272 94 190 48 $FontSm $Muted))

$tpMp.Controls.Add((New-Lbl 'RESOLUCIÓN Y RELACIÓN DE ASPECTO' 14 150 400 20 $FontBold $Accent))
$lblNative = New-Lbl '' 14 172 440 20 $FontBold $Text
$tpMp.Controls.Add($lblNative)
$tpMp.Controls.Add((New-Lbl "En R6 NO necesitas crear una resolución en NVIDIA/AMD: deja tu resolución nativa y elige la relación de aspecto (3:2, 4:3...) en el juego; R6 estira la imagen solo. Así juega Spoit: 1920x1080 con 3:2." 14 194 445 48 $FontSm $Muted))
$btnUseRes = New-Btn 'Poner mi resolución nativa en el juego' 14 246 300 34 -Primary
$tpMp.Controls.Add($btnUseRes)
$lblResHelp = New-Lbl '' 14 288 445 110 $FontSm $Text
$tpMp.Controls.Add($lblResHelp)

# ---- Columna derecha: aprender ----
$tpMp.Controls.Add((New-Lbl 'APRENDER DE MI JUEGO' 480 10 300 20 $FontBold $Accent))
$tpMp.Controls.Add((New-Lbl 'Ubisoft no publica cómo guarda estas opciones. Cambias una vez la opción en el juego y la app aprende qué número escribe; luego la pone sola al copiar configs de pros.' 480 32 440 48 $FontSm $Muted))
$tpMp.Controls.Add((New-Lbl 'Opción:' 480 88 60 22 $FontBold $Muted))
$cbLearn = New-Object System.Windows.Forms.ComboBox
$cbLearn.DropDownStyle = 'DropDownList'
$cbLearn.Location = New-Object System.Drawing.Point(545, 85); $cbLearn.Size = New-Object System.Drawing.Size(230, 24)
$cbLearn.BackColor = $Panel2; $cbLearn.ForeColor = $Text; $cbLearn.FlatStyle = 'Flat'
foreach ($it in $LearnItems) { [void]$cbLearn.Items.Add($it.Label) }
$cbLearn.SelectedIndex = 0
$tpMp.Controls.Add($cbLearn)
$lblLearnVal = New-Lbl 'Valor:' 785 88 45 22 $FontBold $Muted
$numLearn = New-Object System.Windows.Forms.NumericUpDown
$numLearn.Minimum = 1; $numLearn.Maximum = 200; $numLearn.Value = 50
$numLearn.Location = New-Object System.Drawing.Point(832, 85); $numLearn.Size = New-Object System.Drawing.Size(70, 24)
$numLearn.BackColor = $Panel2; $numLearn.ForeColor = $Text
$tpMp.Controls.AddRange(@($lblLearnVal, $numLearn))

$btnLearnStart = New-Btn '1. Empezar' 480 120 140 36 -Primary
$btnLearnDone  = New-Btn '2. Ya lo cambié' 628 120 150 36
$btnLearnClear = New-Btn 'Borrar aprendido' 786 120 135 36
$btnLearnDone.Enabled = $false
$tpMp.Controls.AddRange(@($btnLearnStart, $btnLearnDone, $btnLearnClear))
$lblLearnStatus = New-Lbl 'Elige una opción y pulsa "1. Empezar".' 480 164 440 70 $Font $Text
$tpMp.Controls.Add($lblLearnStatus)
$tpMp.Controls.Add((New-Lbl 'Ya aprendido:' 480 240 200 20 $FontBold $Muted))
$lbLearned = New-Object System.Windows.Forms.ListBox
$lbLearned.Location = New-Object System.Drawing.Point(480, 262); $lbLearned.Size = New-Object System.Drawing.Size(440, 130)
$lbLearned.BackColor = $Bg; $lbLearned.ForeColor = $Good; $lbLearned.BorderStyle = 'None'
$tpMp.Controls.Add($lbLearned)

$script:Mice = @()
$script:LearnBefore = $null

function Get-SelectedPro { $i = $lbPros.SelectedIndex; if ($i -lt 0) { $i = 0 }; return $Pros[$i] }
function Update-MouseView {
    $pro = Get-SelectedPro
    if ($script:Mice.Count -gt 0) { $lblMice.Text = 'Detectado: ' + (($script:Mice | ForEach-Object { $_.Name }) -join ', ') }
    else { $lblMice.Text = 'No pude identificar la marca de tu mouse.' }
    $lblMouseTarget.Text = "Para copiar a $($pro.Name): $($pro.DPI) DPI y $($pro.Hz) Hz. Si dejas tu DPI, usa 'Adaptar' en la sección Pros y solo cambia los Hz (1000 Hz o más)."
    $asp = $script:Learned["aspect|$($pro.Aspect)"]
    if ($pro.Aspect -eq '16:9') { $lblResHelp.Text = "$($pro.Name) juega en 16:9 (sin estirar)." ; $lblResHelp.ForeColor = $Text }
    elseif ($asp) { $lblResHelp.ForeColor = $Good; $lblResHelp.Text = "✔ La app ya sabe poner $($pro.Aspect): se aplica sola al copiar a $($pro.Name) o con el botón de arriba." }
    else { $lblResHelp.ForeColor = $Warn; $lblResHelp.Text = "$($pro.Name) usa $($pro.Aspect). Para que la app lo ponga sola, enséñaselo una vez: a la derecha elige 'Relación de aspecto $($pro.Aspect)' > 1. Empezar > cámbialo en el juego (Opciones > Pantalla) > cierra el juego > 2. Ya lo cambié." }
}
function Update-ResList {
    $m = Get-BestNative
    if ($m) { $lblNative.Text = "Tu resolución nativa: $($m.W)x$($m.H) a $($m.Hz) Hz" } else { $lblNative.Text = 'No pude leer tu resolución.' }
}
function Update-LearnedList {
    $lbLearned.Items.Clear()
    foreach ($it in $LearnItems) {
        $l = $script:Learned[$it.Id]
        if (-not $l) { continue }
        if ($it.Kind -eq 'enum') { [void]$lbLearned.Items.Add("✔ $($it.Label)  ->  " + (($l.Changes | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')) }
        else { [void]$lbLearned.Items.Add("✔ $($it.Label)  ->  $($l.Key) (x" + (Format-Inv '{0:0.####}' ([double]$l.Factor)) + ")") }
    }
    if ($lbLearned.Items.Count -eq 0) { [void]$lbLearned.Items.Add('(nada todavía)') }
}
$cbLearn.Add_SelectedIndexChanged({
    $num = ($LearnItems[$cbLearn.SelectedIndex].Kind -eq 'num')
    $numLearn.Visible = $num; $lblLearnVal.Visible = $num
})
$numLearn.Visible = $false; $lblLearnVal.Visible = $false

$tpMp.Add_Enter({
    if ($script:Mice.Count -eq 0) { $script:Mice = @(Get-MyMice) }
    Update-ResList; Update-MouseView; Update-LearnedList
})

$btnMouseSoft.Add_Click({
    if ($script:Mice.Count -eq 0) { $script:Mice = @(Get-MyMice) }
    $known = @($script:Mice | Where-Object { $_.Soft })
    if ($known.Count -eq 0) {
        if ($script:Mice | Where-Object { $_.Name -eq 'ZOWIE' }) { Show-Msg 'Los mouse ZOWIE no usan software: cambia el DPI con el botón de abajo del mouse y los Hz con el botón/selector de la base.'; return }
        Show-Msg "No reconocí la marca de tu mouse. Busca en internet '<marca y modelo de tu mouse> software' para cambiar DPI y Hz."; return
    }
    foreach ($b in $known) { Open-MouseSoftware $b }
})

$btnUseRes.Add_Click({
    $p = $cbProfile.SelectedIndex
    if ($p -lt 0) { Show-Msg 'No se encontró tu GameSettings.ini (sección Servidor > Buscar).'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) { Show-Msg 'Cierra el juego primero.' 'Warning'; return }
    $m = Get-BestNative
    if (-not $m) { Show-Msg 'No pude leer la resolución de tu monitor.' 'Error'; return }
    $pro = Get-SelectedPro
    $ini = $script:IniList[$p]; $mine = "$ini.mi-config"
    if (-not (Test-Path $mine)) { Copy-Item $ini $mine }
    $ch = @(
        [pscustomobject]@{ Section='DISPLAY_SETTINGS'; Key='ResolutionWidth';  Value=$m.W; Label="Resolución $($m.W)x$($m.H)" },
        [pscustomobject]@{ Section='DISPLAY_SETTINGS'; Key='ResolutionHeight'; Value=$m.H; Label='' },
        [pscustomobject]@{ Section='DISPLAY_SETTINGS'; Key='RefreshRate'; Value=(Format-Inv '{0:F6}' ([double]$m.Hz)); Label="$($m.Hz) Hz" },
        [pscustomobject]@{ Section='DISPLAY_SETTINGS'; Key='WindowMode'; Value=0; Label='Pantalla completa' },
        [pscustomobject]@{ Section='DISPLAY_SETTINGS'; Key='UseLetterbox'; Value=0; Label='Sin letterbox' }
    )
    $asp = $script:Learned["aspect|$($pro.Aspect)"]
    if ($asp) { foreach ($c in $asp.Changes) { $ch += [pscustomobject]@{ Section=$c.Section; Key=$c.Key; Value=$c.Value; Label="Aspecto $($pro.Aspect)" } } }
    $r = Set-IniKeys $ini $ch
    Log "  Resolución del juego: $($m.W)x$($m.H) a $($m.Hz) Hz, pantalla completa ($($r.Applied.Count) claves)."
    $extra = "`n`nRelación de aspecto: ponla en $($pro.Aspect) en el juego (Opciones > Pantalla), o enséñasela a la app para que lo haga sola."
    if ($asp) { $extra = "`nRelación de aspecto $($pro.Aspect) aplicada." }
    Show-Msg ("Listo: R6 abrirá en $($m.W)x$($m.H) a $($m.Hz) Hz en pantalla completa." + $extra)
})

$btnLearnStart.Add_Click({
    $p = $cbProfile.SelectedIndex
    if ($p -lt 0) { Show-Msg 'No se encontró tu GameSettings.ini (sección Servidor > Buscar).'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) { Show-Msg 'Cierra el juego primero; vuelve a pulsar "1. Empezar" con el juego cerrado.' 'Warning'; return }
    $item = $LearnItems[$cbLearn.SelectedIndex]
    $script:LearnBefore = Get-IniMap $script:IniList[$p]
    $script:LearnItem = $item; $script:LearnValue = [double]$numLearn.Value
    $btnLearnDone.Enabled = $true
    if ($item.Kind -eq 'enum') { $what = "'$($item.Option)' a $($item.Target)" } else { $what = "'$($item.Option)' a $($numLearn.Value)" }
    $lblLearnStatus.ForeColor = $Warn
    $lblLearnStatus.Text = "Ahora: abre R6, ve a Opciones y cambia SOLO $what. Guarda/aplica, cierra el juego por completo y pulsa '2. Ya lo cambié'."
    Log "  Aprendiendo: $($item.Label). Esperando a que cambies $what en el juego."
})
$btnLearnDone.Add_Click({
    if (-not $script:LearnBefore) { return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) { Show-Msg 'Cierra el juego por completo (el juego guarda el archivo al salir) y vuelve a pulsar.' 'Warning'; return }
    $after = Get-IniMap $script:IniList[$cbProfile.SelectedIndex]
    $r = Complete-Learn $script:LearnItem $script:LearnBefore $after $script:LearnValue
    $script:LearnBefore = $null; $btnLearnDone.Enabled = $false
    if ($r.Ok) { $lblLearnStatus.ForeColor = $Good } else { $lblLearnStatus.ForeColor = $Bad }
    $lblLearnStatus.Text = $r.Msg
    Log "  $($r.Msg)"
    Update-LearnedList
})
$btnLearnClear.Add_Click({
    if (-not (Ask '¿Borrar todo lo que la app aprendió de tu juego?')) { return }
    $script:Learned = @{}; Save-Learned; Update-LearnedList
})

$lbPros.SelectedIndex = 0

# ==========================================================
#  PESTAÑA 7: AUDIO
# ==========================================================
$tpAud = New-Page '7. Audio/Auto'
$tabs.TabPages.Add($tpAud)

# ---- Izquierda: salida + modo juego ----
$tpAud.Controls.Add((New-Lbl 'SALIDA DE AUDIO PARA R6' 14 8 300 20 $FontBold $Accent))
$cbOut = New-Object System.Windows.Forms.ComboBox
$cbOut.DropDownStyle = 'DropDownList'
$cbOut.Location = New-Object System.Drawing.Point(14, 30); $cbOut.Size = New-Object System.Drawing.Size(300, 24)
$cbOut.BackColor = $Panel2; $cbOut.ForeColor = $Text; $cbOut.FlatStyle = 'Flat'
$tpAud.Controls.Add($cbOut)
$btnOutNow = New-Btn 'Usarla ya' 322 28 137 28
$tpAud.Controls.Add($btnOutNow)
$lblHs = New-Lbl '' 14 60 445 34 $FontSm $Text
$tpAud.Controls.Add($lblHs)

$tpAud.Controls.Add((New-Lbl 'MODO JUEGO AUTOMÁTICO (al abrir R6 se activa, al cerrarlo se quita)' 14 98 445 20 $FontBold $Accent))
$tpAud.Controls.Add((New-Lbl 'Volumen de Windows en partida:' 14 122 210 20 $Font $Text))
$lblVol = New-Lbl '70%' 226 122 45 20 $FontBold $Accent
$tpAud.Controls.Add($lblVol)
$tbVol = New-Object R6PBUI.Slider
$tbVol.Minimum = 5; $tbVol.Maximum = 100; $tbVol.TickFrequency = 10; $tbVol.Value = 70
$tbVol.Location = New-Object System.Drawing.Point(10, 142); $tbVol.Size = New-Object System.Drawing.Size(300, 40)
$tbVol.BackColor = $Panel
$tpAud.Controls.Add($tbVol)
$btnVolNow = New-Btn 'Usar el actual' 318 142 141 28
$tpAud.Controls.Add($btnVolNow)

$tpAud.Controls.Add((New-Lbl 'Bajar música/navegador durante la partida al:' 14 184 300 20 $Font $Text))
$numOthers = New-Object System.Windows.Forms.NumericUpDown
$numOthers.Minimum = 0; $numOthers.Maximum = 100; $numOthers.Increment = 10; $numOthers.Value = 30
$numOthers.Location = New-Object System.Drawing.Point(318, 182); $numOthers.Size = New-Object System.Drawing.Size(60, 24)
$numOthers.BackColor = $Panel2; $numOthers.ForeColor = $Text
$tpAud.Controls.Add($numOthers)
$tipAud = New-Object System.Windows.Forms.ToolTip
$tipAud.SetToolTip($numOthers, '100 = no tocarlas. Discord, TeamSpeak y el juego nunca se bajan.')
$lblOthersPct = New-Lbl '%' 382 184 20 20 $Font $Text
$tpAud.Controls.Add($lblOthersPct)

function New-AudChk($caption, $y, $checked) {
    $c = New-Object R6PBUI.Chk
    $c.Text = $caption; $c.Checked = $checked; $c.ForeColor = $Text; $c.Font = $Font
    $c.Location = New-Object System.Drawing.Point(14, $y); $c.Size = New-Object System.Drawing.Size(300, 22)
    return $c
}
$chkEq = New-AudChk 'Ecualizador para pasos:' 212 $true
$chkEq.Size = New-Object System.Drawing.Size(172, 22)
$cbEq = New-Object System.Windows.Forms.ComboBox
$cbEq.DropDownStyle = 'DropDownList'
$cbEq.Location = New-Object System.Drawing.Point(190, 212); $cbEq.Size = New-Object System.Drawing.Size(150, 24)
$cbEq.BackColor = $Panel2; $cbEq.ForeColor = $Text; $cbEq.FlatStyle = 'Flat'
foreach ($k in $EqPresets.Keys) { [void]$cbEq.Items.Add($k) }
$cbEq.SelectedIndex = 0
$btnEqTest = New-Btn 'Probar' 346 210 113 26
$tipAud.SetToolTip($btnEqTest, 'Prueba el ecualizador y el Spatial Audio ahora mismo (sin abrir R6).')
$chkNoDuck = New-AudChk 'Que Windows NO baje el juego en llamadas' 238 $true
$chkNoDuck.Size = New-Object System.Drawing.Size(445, 22)
$chkAutoPrio = New-AudChk 'Subir la prioridad de R6 al abrirlo' 260 $true
$chkAutoKill = New-AudChk 'Cerrar apps de descargas/nube al abrir R6' 282 $false
$chkAutoKill.Size = New-Object System.Drawing.Size(445, 22)
$tpAud.Controls.AddRange(@($chkEq, $cbEq, $btnEqTest, $chkNoDuck, $chkAutoPrio, $chkAutoKill))

$btnAudOn  = New-Btn 'ACTIVAR AUTOMÁTICO' 14 310 220 40 -Primary
$btnAudOff = New-Btn 'Desactivar' 242 310 120 40
$tpAud.Controls.AddRange(@($btnAudOn, $btnAudOff))
$lblAudState = New-Lbl '' 14 354 445 46 $FontSm $Text
$tpAud.Controls.Add($lblAudState)

# ---- Derecha: consejos del juego y de Windows (se abren en una ventana) ----
$gameTips = @"
EN EL JUEGO (una sola vez, R6 los guarda)
•  Rango dinámico: BAJO (si ves "Modo noche", ese). Comprime el sonido: pasos más fuertes, disparos más suaves.
•  Música: 0  ·  Efectos: 100  ·  General: 80-100 (el volumen real lo pone la app con Windows).
•  Chat de voz: pulsar para hablar.

EN WINDOWS (una sola vez)
•  Sonido espacial de Windows (Windows Sonic / Dolby): DESACTIVADO. Si quieres envolvente usa el Spatial Audio de la app: se quita solo al cerrar R6. Nunca los dos.
•  Si tus HyperX tienen control USB con botón 7.1: déjalo APAGADO (sin luz) para jugar R6.
•  Mejoras de audio de Windows / "Ecualización de sonoridad": apagadas si usas el ecualizador de la app.
•  Equalizer APO debe estar instalado en tu salida: ábrelo con "Elegir salida en APO", marca tus audífonos y reinicia la PC.

CÓMO AFINARLO
•  Pulsa "Probar" y después "Pasos de prueba": oirás pasos de izquierda a derecha con todo lo que elegiste. Pulsa "Probar" otra vez para quitarlo.
•  Spatial Audio para rankeds: "Competitivo" o apagado. Para jugar relajado o ver videos: "Inmersivo".
•  Potencia de volumen: súbela solo si tus audífonos suenan bajos aun al 100 %. Con el ecualizador "Pasos" puedes subir hasta +6 dB sin distorsión; más arriba las explosiones pueden saturar.
•  Si un oído oye menos, usa "Balance" hasta que los pasos del frente suenen al centro.
"@

# ---- Spatial Audio ----
$cardSp = New-Object R6PBUI.Card
$cardSp.Location = New-Object System.Drawing.Point(472, 4); $cardSp.Size = New-Object System.Drawing.Size(460, 238)
$cardSp.BackColor = $CardBg
$tpAud.Controls.Add($cardSp)
$tipSp = New-Object System.Windows.Forms.ToolTip
$tipSp.AutoPopDelay = 20000
function New-HelpMark($x, $y, $tip) {
    $h = New-Lbl '?' $x $y 16 18 $FontBold $Muted
    $h.Cursor = [System.Windows.Forms.Cursors]::Help
    $tipSp.SetToolTip($h, $tip)
    return $h
}
$chkSp = New-Object R6PBUI.Toggle
$chkSp.Text = 'SPATIAL AUDIO'; $chkSp.Font = $FontBold; $chkSp.ForeColor = $Text
$chkSp.Location = New-Object System.Drawing.Point(12, 10); $chkSp.Size = New-Object System.Drawing.Size(158, 26)
$cardSp.Controls.Add((New-HelpMark 172 14 'Haz que el sonido venga de todo tu alrededor y no de dentro de la cabeza. Se activa solo al abrir R6 (con Equalizer APO) y se quita al cerrarlo.'))
$btnSpHp = New-Btn 'Audífonos' 262 10 92 26
$btnSpSpk = New-Btn 'Bocinas' 356 10 92 26
$btnSpHp.Font = $FontSm; $btnSpSpk.Font = $FontSm
$tipSp.SetToolTip($btnSpHp, 'Para audífonos como tus HyperX: crossfeed + cuarto virtual.')
$tipSp.SetToolTip($btnSpSpk, 'Para bocinas: ensancha el sonido a los lados sin mover el centro.')
$cardSp.Controls.AddRange(@($chkSp, $btnSpHp, $btnSpSpk))
$script:SpMode = 'Audifonos'

# Dibujo: tú al centro y las bocinas virtuales alrededor
$spVis = New-Object System.Windows.Forms.Panel
$spVis.Location = New-Object System.Drawing.Point(12, 48); $spVis.Size = New-Object System.Drawing.Size(156, 156)
$spVis.BackColor = $CardBg
$spVis.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($spVis, $true, $null)
$cardSp.Controls.Add($spVis)
$spVis.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $g.Clear($CardBg)
    $w = [double]$s.ClientSize.Width; $c = $w / 2; $k = $w / 152.0
    foreach ($ring in @(@(74, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(25, 27, 34)))), @(54, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(30, 33, 41)))), @(34, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(36, 39, 48)))))) {
        $r = $ring[0] * $k; $g.FillEllipse($ring[1], [float]($c - $r), [float]($c - $r), [float](2 * $r), [float](2 * $r)); $ring[1].Dispose()
    }
    $on = $chkSp.Checked
    $col = $Muted; if ($on) { $col = $Accent }
    $t = $tbSpImm.Value / 100.0; $d = $tbSpDist.Value
    $rr = (22 + $d * 4.6) * $k
    # Ondas: más amplias con más inmersión
    if ($on) {
        for ($i = 1; $i -le 2; $i++) {
            $wr = (14 + $i * (6 + 10 * $t)) * $k
            $wp = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb((70 - 25 * $i), $col), 1.2)
            $g.DrawEllipse($wp, [float]($c - $wr), [float]($c - $wr), [float](2 * $wr), [float](2 * $wr)); $wp.Dispose()
        }
    }
    if ($script:SpMode -eq 'Bocinas') { $angs = @(-(30 + 25 * $t), (30 + 25 * $t)) }
    else { $angs = @(0, -(28 + 22 * $t), (28 + 22 * $t), -90, 90, -(145 - 15 * $t), (145 - 15 * $t)) }
    $lp = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(45, $col), 1)
    $fill = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(30, 33, 41))
    $pen = New-Object System.Drawing.Pen($col, 1.6)
    $dot = New-Object System.Drawing.SolidBrush $col
    foreach ($a in $angs) {
        $rad = $a * [math]::PI / 180
        $x = $c + $rr * [math]::Sin($rad); $y = $c - $rr * [math]::Cos($rad)
        if ($on) { $g.DrawLine($lp, [float]$c, [float]$c, [float]$x, [float]$y) }
        $sr = 8 * $k
        $g.FillEllipse($fill, [float]($x - $sr), [float]($y - $sr), [float](2 * $sr), [float](2 * $sr))
        $g.DrawEllipse($pen, [float]($x - $sr), [float]($y - $sr), [float](2 * $sr), [float](2 * $sr))
        $g.FillEllipse($dot, [float]($x - 2.5 * $k), [float]($y - 2.5 * $k), [float](5 * $k), [float](5 * $k))
    }
    $lp.Dispose(); $fill.Dispose(); $pen.Dispose(); $dot.Dispose()
    # Cabeza (vista desde arriba) con la nariz hacia el frente
    $hb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(205, 209, 220))
    $g.FillEllipse($hb, [float]($c - 7 * $k), [float]($c - 12 * $k), [float](3 * $k), [float](7 * $k))
    $g.FillEllipse($hb, [float]($c + 4 * $k), [float]($c - 12 * $k), [float](3 * $k), [float](7 * $k))
    $g.FillEllipse($hb, [float]($c - 6 * $k), [float]($c - 9 * $k), [float](12 * $k), [float](15 * $k))
    $g.FillEllipse($hb, [float]($c - 1.8 * $k), [float]($c - 11.5 * $k), [float](3.6 * $k), [float](4 * $k))
    $hb.Dispose()
    $tf = New-Object System.Drawing.Font('Segoe UI', 7)
    $tb2 = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(110, 116, 132))
    $g.DrawString('FRENTE', $tf, $tb2, [float]($c - 17 * $k), [float](1 * $k)); $tf.Dispose(); $tb2.Dispose()
})

$cardSp.Controls.Add((New-Lbl 'Sintonización' 176 44 200 20 $FontBold $Text))
$script:SpPresets = [ordered]@{ 'Competitivo' = @(10, 2); 'Equilibrado' = @(40, 4); 'Inmersivo' = @(80, 7) }
$script:SpPresetBtns = @()
$px = 176
foreach ($pn in $script:SpPresets.Keys) {
    $pb = New-Btn $pn $px 66 88 24
    $pb.Font = $FontSm; $pb.Tag = $pn
    $pb.Add_Click({ $v = $script:SpPresets[$this.Tag]; $tbSpImm.Value = $v[0]; $tbSpDist.Value = $v[1]; if (-not $chkSp.Checked) { $chkSp.Checked = $true } })
    $cardSp.Controls.Add($pb); $script:SpPresetBtns += $pb
    $px += 92
}
$tipSp.SetToolTip($script:SpPresetBtns[0], 'Para rankeds: casi sin efecto, la dirección de los pasos queda nítida.')
$tipSp.SetToolTip($script:SpPresetBtns[1], 'Un poco más abierto, sin perder mucha precisión.')
$tipSp.SetToolTip($script:SpPresetBtns[2], 'Envolvente, para jugar relajado o ver videos.')
$cardSp.Controls.Add((New-Lbl 'Rendimiento' 176 98 120 16 $FontSm $Muted))
$lblSpImm = New-Lbl 'Inmersión' 328 98 120 16 $FontSm $Muted
$lblSpImm.TextAlign = 'TopRight'
$cardSp.Controls.Add($lblSpImm)
$tbSpImm = New-Object R6PBUI.Slider
$tbSpImm.Minimum = 0; $tbSpImm.Maximum = 100; $tbSpImm.SmallChange = 5; $tbSpImm.Value = 25
$tbSpImm.Location = New-Object System.Drawing.Point(170, 113); $tbSpImm.Size = New-Object System.Drawing.Size(284, 24)
$cardSp.Controls.Add($tbSpImm)
$cardSp.Controls.Add((New-Lbl 'Distancia' 176 140 100 16 $FontSm $Muted))
$lblSpDist = New-Lbl '3' 398 140 50 16 $FontBold $Accent
$lblSpDist.TextAlign = 'TopRight'
$cardSp.Controls.Add($lblSpDist)
$tbSpDist = New-Object R6PBUI.Slider
$tbSpDist.Minimum = 1; $tbSpDist.Maximum = 10; $tbSpDist.Value = 3
$tbSpDist.Location = New-Object System.Drawing.Point(170, 155); $tbSpDist.Size = New-Object System.Drawing.Size(284, 24)
$cardSp.Controls.Add($tbSpDist)
$btnSpSteps = New-Btn '▶  Pasos de prueba' 176 184 136 26
$btnSpSteps.Font = $FontSm
$btnSpTest = New-Btn 'Probar' 318 184 130 26
$btnSpTest.Font = $FontSm
$tipSp.SetToolTip($btnSpSteps, 'Suenan pasos de izquierda a derecha por tu salida actual. Con "Probar" activo los oyes con ecualizador, Spatial Audio y potencia.')
$tipSp.SetToolTip($btnSpTest, 'Activa ahora mismo (sin abrir R6) el ecualizador, el Spatial Audio y la potencia que elegiste.')
$cardSp.Controls.AddRange(@($btnSpSteps, $btnSpTest))
$lblSp = New-Lbl '' 12 214 436 18 $FontSm $Muted
$cardSp.Controls.Add($lblSp)

# ---- Potencia de volumen ----
$cardGain = New-Object R6PBUI.Card
$cardGain.Location = New-Object System.Drawing.Point(472, 248); $cardGain.Size = New-Object System.Drawing.Size(460, 166)
$cardGain.BackColor = $CardBg
$tpAud.Controls.Add($cardGain)
$cardGain.Controls.Add((New-Lbl 'POTENCIA DE VOLUMEN' 12 10 180 20 $FontBold $Text))
$cardGain.Controls.Add((New-HelpMark 190 10 'Aumentar este valor potenciará el volumen antes del procesamiento (ecualizador y Spatial Audio). Solo funciona con Equalizer APO y se quita al cerrar R6.'))
function New-ValueBox($x, $y) {
    $vb = New-Object R6PBUI.Card
    $vb.Radius = 6; $vb.BackColor = $Panel2
    $vb.Location = New-Object System.Drawing.Point($x, $y); $vb.Size = New-Object System.Drawing.Size(76, 26)
    $vl = New-Lbl '' 0 0 76 26 $FontSm $Text
    $vl.TextAlign = 'MiddleCenter'
    $vb.Controls.Add($vl)
    return @($vb, $vl)
}
$cardGain.Controls.Add((New-Lbl 'Ganancia' 12 42 70 18 $FontSm $Muted))
$tbGain = New-Object R6PBUI.Slider
$tbGain.Minimum = -12; $tbGain.Maximum = 24; $tbGain.Value = 0
$tbGain.Location = New-Object System.Drawing.Point(84, 38); $tbGain.Size = New-Object System.Drawing.Size(282, 24)
$vbGain = New-ValueBox 372 37
$lblGain = $vbGain[1]
$cardGain.Controls.Add((New-Lbl 'Balance' 12 76 70 18 $FontSm $Muted))
$tbBal = New-Object R6PBUI.Slider
$tbBal.Minimum = -12; $tbBal.Maximum = 12; $tbBal.Value = 0
$tbBal.Location = New-Object System.Drawing.Point(84, 72); $tbBal.Size = New-Object System.Drawing.Size(282, 24)
$vbBal = New-ValueBox 372 71
$lblBal = $vbBal[1]
$cardGain.Controls.AddRange(@($tbGain, $vbGain[0], $tbBal, $vbBal[0]))
$tipSp.SetToolTip($tbGain, 'De -6 a +12 dB, en pasos de 0.5. Doble clic: 0 dB.')
$tipSp.SetToolTip($tbBal, 'Si un oído oye menos, mueve hacia ese lado. Doble clic: centro.')
$tbGain.Add_DoubleClick({ $tbGain.Value = 0 })
$tbBal.Add_DoubleClick({ $tbBal.Value = 0 })
$lblEq = New-Lbl '' 12 102 436 30 $FontSm $Muted
$cardGain.Controls.Add($lblEq)
$btnAudTips = New-Btn 'Ajustes de R6 y Windows' 12 132 146 26
$btnEapo = New-Btn 'Elegir salida en APO' 162 132 140 26
$btnSoundSet = New-Btn 'Sonido de Windows' 306 132 142 26
foreach ($b in @($btnAudTips, $btnEapo, $btnSoundSet)) { $b.Font = $FontSm }
$cardGain.Controls.AddRange(@($btnAudTips, $btnEapo, $btnSoundSet))
$tipSp.SetToolTip($btnAudTips, 'Qué poner en el menú de audio de R6 y en Windows, y cómo afinar todo.')

$script:Outputs = @()
$script:EqTesting = $false

function Update-OutputList {
    $cbOut.Items.Clear()
    $script:Outputs = @(Get-AudioOutputs)
    $c = Get-AudioCfg
    $sel = -1
    for ($i = 0; $i -lt $script:Outputs.Count; $i++) {
        $o = $script:Outputs[$i]
        $label = $o.Name; if ($o.IsDefault) { $label += '  (actual)' }
        [void]$cbOut.Items.Add($label)
        if ($c.OutputId -and $o.Id -eq $c.OutputId) { $sel = $i }
    }
    if ($sel -lt 0) { for ($i = 0; $i -lt $script:Outputs.Count; $i++) { if ($script:Outputs[$i].Name -match 'HyperX|Cloud|Headset|Aud[ií]fono|Auricular') { $sel = $i; break } } }
    if ($sel -lt 0) { for ($i = 0; $i -lt $script:Outputs.Count; $i++) { if ($script:Outputs[$i].IsDefault) { $sel = $i } } }
    if ($sel -ge 0) { $cbOut.SelectedIndex = $sel }
    if ($script:Outputs.Count -eq 0) { [void]$cbOut.Items.Add('(no encontré salidas de audio)'); $cbOut.SelectedIndex = 0 }
}
function Get-SelectedOutput { $i = $cbOut.SelectedIndex; if ($i -ge 0 -and $i -lt $script:Outputs.Count) { return $script:Outputs[$i] }; return $null }

function Update-AudioView {
    $o = Get-SelectedOutput
    $def = @($script:Outputs | Where-Object { $_.IsDefault }) | Select-Object -First 1
    $hs = @(Get-Headsets)
    if ($o -and $def -and $o.Id -ne $def.Id) {
        $lblHs.ForeColor = $Warn
        $lblHs.Text = "Ahora suena por '$($def.Name)'. Al abrir R6 la app cambiará a '$($o.Name)' (mejor: pulsa 'Usarla ya' para dejarla siempre)."
    } elseif ($hs.Count -gt 0) {
        $lblHs.ForeColor = $Good
        $lblHs.Text = "Tus HyperX están conectados por USB. Recuerda: botón 7.1 del control APAGADO para R6."
    } else {
        $lblHs.ForeColor = $Text
        $lblHs.Text = "Elige tus audífonos. Si van por cable de 3.5 mm aparecen como la tarjeta de sonido (Realtek u otra)."
    }
    $eapo = Test-Eapo
    if (-not $eapo) {
        $lblEq.Text = 'Instala Equalizer APO (gratis) y en su instalador marca tus audífonos. Sin él no hay ecualizador, Spatial Audio ni potencia.'; $lblEq.ForeColor = $Warn
        $btnEapo.Text = 'Descargar Equalizer APO'
    } else {
        $btnEapo.Text = 'Elegir salida en APO'
        $chkOut = $o; if (-not $chkOut) { $chkOut = $def }
        $on = $null; if ($chkOut) { $on = Test-EapoOnDevice $chkOut.Id }
        if ($on -eq $false) { $lblEq.Text = "Equalizer APO está instalado, pero no lo veo en '$($chkOut.Name)'. Pulsa 'Elegir salida en APO', márcala y reinicia la PC."; $lblEq.ForeColor = $Warn }
        elseif ($on -eq $true) { $lblEq.Text = "Equalizer APO activo en '$($chkOut.Name)' ✔  Todo esto se activa al abrir R6 y se quita al cerrarlo."; $lblEq.ForeColor = $Good }
        else { $lblEq.Text = 'Equalizer APO instalado ✔  Ecualizador, Spatial Audio y potencia se activan al abrir R6 y se quitan al cerrarlo.'; $lblEq.ForeColor = $Good }
    }
    foreach ($b in @($btnEqTest, $btnSpTest)) {
        $b.Enabled = $eapo
        if ($script:EqTesting) { $b.Text = 'Quitar prueba'; $b.BackColor = $Good; $b.ForeColor = [System.Drawing.Color]::Black }
        else { $b.Text = 'Probar'; $b.BackColor = $Panel2; $b.ForeColor = $Text }
        $b.Invalidate()
    }
    Update-SpatialView
    $st = Get-AudioTaskState
    if ($st -eq 'off') { $lblAudState.Text = 'Estado: desactivado.'; $lblAudState.ForeColor = $Muted }
    else { $lblAudState.Text = "Estado: ACTIVO. Arranca solo al iniciar Windows; al abrir R6 aplica todo y al cerrarlo lo regresa. Registro: audio.log"; $lblAudState.ForeColor = $Good }
}
function Get-AudioCfgFromUi {
    $o = Get-SelectedOutput
    return [pscustomobject]@{
        GameVolume = $tbVol.Value; UseEQ = [bool]$chkEq.Checked; EqPreset = [string]$cbEq.Text
        UseSpatial = [bool]$chkSp.Checked; SpatialMode = [string]$script:SpMode; SpatialImm = [int]$tbSpImm.Value; SpatialDist = [int]$tbSpDist.Value
        Gain = [double]($tbGain.Value / 2.0); Balance = [double]($tbBal.Value / 2.0)
        Priority = [bool]$chkAutoPrio.Checked; CloseApps = [bool]$chkAutoKill.Checked
        OutputId = $(if ($o) { $o.Id } else { '' }); OutputName = $(if ($o) { $o.Name } else { '' })
        OthersPct = [int]$numOthers.Value; NoDucking = [bool]$chkNoDuck.Checked
    }
}

$tbVol.Add_ValueChanged({ $lblVol.Text = "$($tbVol.Value)%" })
$cbOut.Add_SelectedIndexChanged({ Update-AudioView })
$cbEq.Add_SelectedIndexChanged({ if ($script:EqTesting) { [void](Start-EqTest (Get-AudioCfgFromUi)) }; Update-AudioView })
$chkEq.Add_CheckedChanged({ if ($script:EqTesting) { [void](Start-EqTest (Get-AudioCfgFromUi)) } })

# Spatial Audio: cada cambio se oye al instante si estás probando, y se guarda si el modo juego está activo
function Update-SpatialView {
    $hp = ($script:SpMode -ne 'Bocinas')
    foreach ($pair in @(@($btnSpHp, $hp), @($btnSpSpk, (-not $hp)))) {
        $b = $pair[0]
        if ($pair[1]) { $b.BackColor = $Accent; $b.ForeColor = [System.Drawing.Color]::Black; $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(255, 186, 74) }
        else { $b.BackColor = $Panel2; $b.ForeColor = $Text; $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(66, 72, 88) }
        $b.Invalidate()
    }
    $lblSpDist.Text = [string]$tbSpDist.Value
    foreach ($ctl in @($tbSpImm, $tbSpDist)) { $ctl.Enabled = $chkSp.Checked }
    foreach ($pb in $script:SpPresetBtns) {
        $v = $script:SpPresets[$pb.Tag]
        $match = $chkSp.Checked -and $tbSpImm.Value -eq $v[0] -and $tbSpDist.Value -eq $v[1]
        if ($match) { $pb.BackColor = $Accent; $pb.ForeColor = [System.Drawing.Color]::Black } else { $pb.BackColor = $Panel2; $pb.ForeColor = $Text }
        $pb.Invalidate()
    }
    $gv = $tbGain.Value / 2.0
    $lblGain.Text = $(if ($gv -gt 0) { '+' } else { '' }) + (Format-Inv '{0:0.0}' $gv) + ' dB'
    $lblGain.ForeColor = $(if ($gv -gt 6) { $Warn } elseif ($gv -ne 0) { $Accent } else { $Text })
    $bv = $tbBal.Value / 2.0
    $lblBal.Text = $(if ($bv -eq 0) { 'Centro' } elseif ($bv -lt 0) { 'Izq ' + (Format-Inv '{0:0.0}' (-$bv)) } else { 'Der ' + (Format-Inv '{0:0.0}' $bv) })
    $lblBal.ForeColor = $(if ($bv -ne 0) { $Accent } else { $Text })
    if (-not (Test-Eapo)) { $lblSp.Text = 'Necesita Equalizer APO (botón de abajo).'; $lblSp.ForeColor = $Warn }
    elseif ($gv -gt 6) { $lblSp.Text = "Potencia +$(Format-Inv '{0:0.0}' $gv) dB: si oyes que truena en explosiones, bájala."; $lblSp.ForeColor = $Warn }
    elseif ($script:EqTesting) { $lblSp.Text = 'Probando: mueve los controles y pulsa "Pasos de prueba".'; $lblSp.ForeColor = $Good }
    elseif (-not $chkSp.Checked) { $lblSp.Text = 'Spatial Audio apagado: lo más preciso para competir.'; $lblSp.ForeColor = $Muted }
    else { $lblSp.Text = 'Pulsa "Probar" y luego "Pasos de prueba" para escucharlo.'; $lblSp.ForeColor = $Muted }
    $spVis.Invalidate()
}
$script:SpTimer = New-Object System.Windows.Forms.Timer
$script:SpTimer.Interval = 350
$script:SpTimer.Add_Tick({
    $script:SpTimer.Stop()
    if (-not (Test-Eapo)) { return }
    if ($script:EqTesting) { [void](Start-EqTest (Get-AudioCfgFromUi)); return }
    if ((Get-AudioTaskState) -ne 'off') {
        $ui = Get-AudioCfgFromUi; $c = Get-AudioCfg
        foreach ($k in 'UseSpatial', 'SpatialMode', 'SpatialImm', 'SpatialDist', 'Gain', 'Balance') { $c | Add-Member -NotePropertyName $k -NotePropertyValue $ui.$k -Force }
        Save-AudioCfg $c
        try { [IO.File]::WriteAllText((Join-Path $EapoDir 'r6-pasos.txt'), (Get-R6AudioText $c), [System.Text.Encoding]::ASCII) } catch {}
    }
})
function Request-SpatialSave { Update-SpatialView; $script:SpTimer.Stop(); $script:SpTimer.Start() }
$chkSp.Add_CheckedChanged({ Request-SpatialSave; if (-not $script:SpLoading) { if ($chkSp.Checked) { Log "  Spatial Audio encendido ($($script:SpMode))." } else { Log '  Spatial Audio apagado.' } } })
$tbSpImm.Add_ValueChanged({ Request-SpatialSave })
$tbSpDist.Add_ValueChanged({ Request-SpatialSave })
$btnSpHp.Add_Click({ $script:SpMode = 'Audifonos'; Request-SpatialSave })
$btnSpSpk.Add_Click({ $script:SpMode = 'Bocinas'; Request-SpatialSave })
$tbGain.Add_ValueChanged({ Request-SpatialSave })
$tbBal.Add_ValueChanged({ Request-SpatialSave })
$btnSpTest.Add_Click({ $btnEqTest.PerformClick() })
$btnAudTips.Add_Click({ Show-InfoWindow 'Ajustes de audio para R6' $gameTips })
$btnSpSteps.Add_Click({
    try {
        $wav = Join-Path $env:TEMP "r6pb-pasos-$AppVersion.wav"
        if (-not (Test-Path $wav)) { [R6PBUI.Snd]::Steps($wav) }
        if ($script:StepsPlayer) { $script:StepsPlayer.Stop() }
        $script:StepsPlayer = New-Object System.Media.SoundPlayer $wav
        $script:StepsPlayer.Play()
        if ($script:EqTesting) { Log '  Pasos de prueba: izquierda → centro → derecha (con tu ecualizador, Spatial Audio y potencia).' }
        else { Log '  Pasos de prueba: izquierda → centro → derecha (sonido normal; pulsa "Probar" para oírlos con tus ajustes).' }
    } catch { Log "  No pude reproducir los pasos de prueba: $($_.Exception.Message)" }
})
$btnVolNow.Add_Click({ $v = Get-SysVolume; if ($null -ne $v) { $tbVol.Value = [math]::Max(5, $v) } else { Show-Msg 'No pude leer el volumen de Windows.' } })
$btnOutNow.Add_Click({
    $o = Get-SelectedOutput
    if (-not $o) { return }
    if (Set-AudioOutput $o.Id) { Log "  Salida de audio predeterminada: $($o.Name)"; Update-OutputList; Update-AudioView }
    else { Show-Msg "No pude cambiar la salida. Hazlo en Configuración > Sistema > Sonido > Salida." 'Warning' }
})
$btnEqTest.Add_Click({
    if ($script:EqTesting) { Stop-EqTest; $script:EqTesting = $false; Log '  Prueba del ecualizador quitada.' }
    elseif (Start-EqTest (Get-AudioCfgFromUi)) {
        $script:EqTesting = $true
        $what = @(); if ($chkEq.Checked) { $what += "ecualizador '$($cbEq.Text)'" }; if ($chkSp.Checked) { $what += 'Spatial Audio' }
        if (-not $what) { $what = @('sonido normal (no marcaste ecualizador ni Spatial Audio)') }
        Log "  Probando $($what -join ' + ') (pulsa 'Quitar prueba' para volver)."
    }
    Update-AudioView
})
$btnEapo.Add_Click({
    $ds = Join-Path $env:ProgramFiles 'EqualizerAPO\DeviceSelector.exe'
    if ((Test-Eapo) -and (Test-Path $ds)) { Start-Process $ds } else { Start-Process 'https://sourceforge.net/projects/equalizerapo/' }
})
$btnSoundSet.Add_Click({ Start-Process 'ms-settings:sound' })
$form.Add_FormClosing({ if ($script:StepsPlayer) { $script:StepsPlayer.Stop() } })
$btnAudOn.Add_Click({
    if ($script:EqTesting) { Stop-EqTest; $script:EqTesting = $false }
    $c = Get-AudioCfgFromUi
    Save-AudioCfg $c
    try {
        Enable-AudioAuto; Update-AudioView
        $extra = @()
        if ($c.OutputName) { $extra += "salida: $($c.OutputName)" }
        if ($c.UseEQ -and (Test-Eapo)) { $extra += "ecualizador '$($c.EqPreset)'" }
        if ([double]$c.Gain -ne 0 -and (Test-Eapo)) { $extra += "potencia $(Format-Inv '{0:+0.0;-0.0}' ([double]$c.Gain)) dB" }
        if ($c.UseSpatial -and (Test-Eapo)) { $extra += "Spatial Audio ($($c.SpatialMode.Replace('Audifonos', 'audífonos').Replace('Bocinas', 'bocinas')))" }
        if ($c.OthersPct -lt 100) { $extra += "otras apps al $($c.OthersPct)%" }
        Show-Msg ("Modo juego automático activado.`n`nAl abrir R6: volumen $($c.GameVolume)%, " + ($extra -join ', ') + ".`nAl cerrarlo: todo regresa como estaba.`n`nSe activa solo cada vez que inicias Windows.")
    } catch { Log "  Error activando el modo juego: $($_.Exception.Message)"; Show-Msg "No se pudo activar: $($_.Exception.Message)" 'Error' }
})
$btnAudOff.Add_Click({ Disable-AudioAuto; Update-AudioView })
$tpAud.Add_Enter({
    $c = Get-AudioCfg
    $tbVol.Value = [math]::Min(100, [math]::Max(5, [int]$c.GameVolume)); $chkEq.Checked = [bool]$c.UseEQ
    $chkAutoPrio.Checked = [bool]$c.Priority; $chkAutoKill.Checked = [bool]$c.CloseApps
    $chkNoDuck.Checked = [bool]$c.NoDucking; $numOthers.Value = [math]::Min(100, [math]::Max(0, [int]$c.OthersPct))
    $ix = $cbEq.Items.IndexOf([string]$c.EqPreset); if ($ix -ge 0) { $cbEq.SelectedIndex = $ix }
    $script:SpLoading = $true
    $script:SpMode = $(if ($c.SpatialMode -eq 'Bocinas') { 'Bocinas' } else { 'Audifonos' })
    $chkSp.Checked = [bool]$c.UseSpatial
    $tbSpImm.Value = [math]::Min(100, [math]::Max(0, [int]$c.SpatialImm)); $tbSpDist.Value = [math]::Min(10, [math]::Max(1, [int]$c.SpatialDist))
    $tbGain.Value = [int][math]::Round([double]$c.Gain * 2); $tbBal.Value = [int][math]::Round([double]$c.Balance * 2)
    $script:SpLoading = $false; $script:SpTimer.Stop()
    Update-OutputList
    Update-AudioView
})
$form.Add_FormClosing({ if ($script:EqTesting) { Stop-EqTest } })

# ==========================================================
#  PESTAÑA 8: MONITOR
# ==========================================================
$tpMon = New-Page '8. Monitor'
$tabs.TabPages.Add($tpMon)
$tipMon = New-Object System.Windows.Forms.ToolTip
$tipMon.AutoPopDelay = 15000; $tipMon.InitialDelay = 300

function New-Card([int]$x, [int]$y, [int]$w, [int]$h, [string]$title) {
    $p = New-Object R6PBUI.Card
    $p.Location = New-Object System.Drawing.Point($x, $y); $p.Size = New-Object System.Drawing.Size($w, $h)
    $p.BackColor = $CardBg
    if ($title) { $p.Controls.Add((New-Lbl $title 10 6 ($w - 20) 20 $FontBold $Accent)) }
    $tpMon.Controls.Add($p)
    return $p
}
function New-Combo($parent, [int]$x, [int]$y, [int]$w) {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'; $c.FlatStyle = 'Flat'
    $c.Location = New-Object System.Drawing.Point($x, $y); $c.Size = New-Object System.Drawing.Size($w, 24)
    $c.BackColor = $Panel2; $c.ForeColor = $Text
    $parent.Controls.Add($c)
    return $c
}
function New-SmallBtn($parent, [string]$caption, [int]$x, [int]$y, [int]$w, [int]$h = 26, [switch]$Primary) {
    $b = New-Btn $caption $x $y $w $h -Primary:$Primary
    if (-not $Primary) { $b.BackColor = $Panel2 }
    $parent.Controls.Add($b)
    return $b
}

# ---- Barra superior: monitor y estado ----
$cardTop = New-Card 8 6 924 62 ''
$cardTop.Controls.Add((New-Lbl 'Monitor:' 10 9 60 20 $FontBold $Muted))
$cbMon = New-Combo $cardTop 72 6 250
$btnMonScan = New-SmallBtn $cardTop 'Volver a leer' 328 5 104
$btnMonDiag = New-SmallBtn $cardTop 'Diagnóstico' 438 5 100
$lblHz = New-Lbl '' 548 9 230 20 $FontBold $Text
$cardTop.Controls.Add($lblHz)
$btnHzMax = New-SmallBtn $cardTop 'Dejar al máximo' 782 5 132
$lblMonInfo = New-Lbl 'Abriendo...' 10 36 904 22 $FontSm $Muted
$cardTop.Controls.Add($lblMonInfo)
$tipMon.SetToolTip($btnMonDiag, 'Copia un reporte de lo que responde tu monitor para pegarlo si algo falla.')

# ---- Perfiles ----
$cardProf = New-Card 8 74 924 40 ''
$cardProf.Controls.Add((New-Lbl 'Perfil:' 10 10 50 20 $FontBold $Muted))
$cbProf = New-Combo $cardProf 62 7 210
$txtProfName = New-Object System.Windows.Forms.TextBox
$txtProfName.Location = New-Object System.Drawing.Point(278, 8); $txtProfName.Size = New-Object System.Drawing.Size(170, 24)
$txtProfName.BackColor = $Panel2; $txtProfName.ForeColor = $Text; $txtProfName.BorderStyle = 'FixedSingle'
$cardProf.Controls.Add($txtProfName)
$tipMon.SetToolTip($txtProfName, 'Escribe aquí para cambiarle el nombre al perfil.')
$btnProfNew  = New-SmallBtn $cardProf 'Nuevo' 456 6 66
$btnProfCopy = New-SmallBtn $cardProf 'Copiar' 526 6 66
$btnProfDel  = New-SmallBtn $cardProf 'Borrar' 596 6 66
$btnProfFromCur = New-SmallBtn $cardProf 'Crear con lo que tengo ahora' 668 6 246

# ---- Tarjeta Imagen ----
$cardImg = New-Card 8 120 458 214 'IMAGEN'
$script:MonRows = @{}
function New-MonRow($parent, [string]$key, [string]$caption, [int]$y, [int]$min, [int]$max, [string]$hint) {
    $c = New-Object R6PBUI.Chk
    $c.Text = $caption; $c.ForeColor = $Text; $c.Font = $Font
    $c.Location = New-Object System.Drawing.Point(10, $y); $c.Size = New-Object System.Drawing.Size(132, 24)
    $t = New-Object R6PBUI.Slider
    $t.Minimum = $min; $t.Maximum = $max; $t.TickStyle = 'None'; $t.AutoSize = $false
    $t.Location = New-Object System.Drawing.Point(142, ($y + 1)); $t.Size = New-Object System.Drawing.Size(240, 26)
    $t.BackColor = $parent.BackColor
    $v = New-Lbl '' 386 $y 62 24 $FontBold $Accent
    $v.TextAlign = 'MiddleRight'
    $tipMon.SetToolTip($c, $hint); $tipMon.SetToolTip($t, $hint)
    $parent.Controls.AddRange(@($c, $t, $v))
    $script:MonRows[$key] = @{ Chk = $c; Bar = $t; Val = $v }
}
New-MonRow $cardImg 'Brightness' 'Brillo' 32 0 100 'Alto ayuda a ver en cuartos oscuros. Ajústalo a la luz de tu cuarto.'
New-MonRow $cardImg 'Contrast' 'Contraste' 66 0 100 'Normalmente 50-80. Al máximo se pierden detalles oscuros.'
New-MonRow $cardImg 'Sharpness' 'Nitidez' 100 0 100 'Un poco ayuda a ver bordes; demasiada crea halos.'
New-MonRow $cardImg 'Gamma' 'Aclarar sombras' 134 80 160 'Como el Black eQualizer: aclara lo oscuro sin quemar lo claro. 1.00 = normal.'
$chkHz = New-Object R6PBUI.Chk
$chkHz.Text = 'Frecuencia máxima del monitor mientras juegas'; $chkHz.ForeColor = $Text; $chkHz.Font = $Font
$chkHz.Location = New-Object System.Drawing.Point(10, 172); $chkHz.Size = New-Object System.Drawing.Size(438, 24)
$cardImg.Controls.Add($chkHz)

# ---- Tarjeta Color ----
$cardCol = New-Card 474 120 458 214 'COLOR Y MODO DE IMAGEN'
$chkRGB = New-Object R6PBUI.Chk
$chkRGB.Text = 'Ajustar colores'; $chkRGB.ForeColor = $Text; $chkRGB.Font = $Font
$chkRGB.Location = New-Object System.Drawing.Point(10, 30); $chkRGB.Size = New-Object System.Drawing.Size(200, 22)
$cardCol.Controls.Add($chkRGB)
$tipMon.SetToolTip($chkRGB, 'Bajar un poco el azul descansa la vista; subir el rojo hace resaltar a los operadores en algunos mapas.')
$rgbY = 54
foreach ($row in @(@('Red', 'Rojo', [System.Drawing.Color]::FromArgb(235, 90, 90)), @('Green', 'Verde', [System.Drawing.Color]::FromArgb(90, 200, 120)), @('Blue', 'Azul', [System.Drawing.Color]::FromArgb(90, 150, 240)))) {
    $l = New-Lbl $row[1] 30 $rgbY 90 24 $FontBold $row[2]
    $t = New-Object R6PBUI.Slider
    $t.Minimum = 0; $t.Maximum = 100; $t.TickStyle = 'None'; $t.AutoSize = $false
    $t.Location = New-Object System.Drawing.Point(142, ($rgbY + 1)); $t.Size = New-Object System.Drawing.Size(240, 26); $t.BackColor = $cardCol.BackColor
    $v = New-Lbl '' 386 $rgbY 62 24 $FontBold $Accent
    $v.TextAlign = 'MiddleRight'
    $cardCol.Controls.AddRange(@($l, $t, $v))
    $script:MonRows[$row[0]] = @{ Chk = $chkRGB; Bar = $t; Val = $v }
    $rgbY += 30
}
$chkMode = New-Object R6PBUI.Chk
$chkMode.Text = 'Modo de imagen'; $chkMode.ForeColor = $Text; $chkMode.Font = $Font
$chkMode.Location = New-Object System.Drawing.Point(10, 148); $chkMode.Size = New-Object System.Drawing.Size(132, 24)
$cbMode = New-Combo $cardCol 142 148 306
$chkPreset = New-Object R6PBUI.Chk
$chkPreset.Text = 'Temperatura'; $chkPreset.ForeColor = $Text; $chkPreset.Font = $Font
$chkPreset.Location = New-Object System.Drawing.Point(10, 178); $chkPreset.Size = New-Object System.Drawing.Size(132, 24)
$cbPreset = New-Combo $cardCol 142 178 306
$cardCol.Controls.AddRange(@($chkMode, $chkPreset))
$tipMon.SetToolTip($chkMode, 'Los nombres son los del estándar; tu monitor puede llamarlos distinto. Actívalo con "Ver en vivo" para comprobarlo.')

# ---- Tarjeta Acciones ----
$cardAct = New-Card 8 340 924 64 ''
$chkLive = New-Object R6PBUI.Chk
$chkLive.Text = 'Ver en vivo'; $chkLive.ForeColor = $Text; $chkLive.Font = $FontBold
$chkLive.Appearance = 'Button'; $chkLive.FlatStyle = 'Flat'; $chkLive.TextAlign = 'MiddleCenter'
$chkLive.BackColor = $Panel2; $chkLive.FlatAppearance.BorderSize = 0; $chkLive.FlatAppearance.CheckedBackColor = $Good
$chkLive.Location = New-Object System.Drawing.Point(10, 8); $chkLive.Size = New-Object System.Drawing.Size(120, 30)
$cardAct.Controls.Add($chkLive)
$tipMon.SetToolTip($chkLive, 'Mientras está activo, cada cambio se ve al instante en tu monitor. Al apagarlo regresa como estaba.')
$btnMonApply  = New-SmallBtn $cardAct 'Aplicar perfil' 136 8 118 30
$btnMonRevert = New-SmallBtn $cardAct '↺ Regresar a como estaba ▾' 260 8 200 30
$btnMonRevert.BackColor = [System.Drawing.Color]::FromArgb(70, 75, 92)
$btnMonSave   = New-SmallBtn $cardAct 'GUARDAR MONITOR' 466 8 160 30 -Primary
$cardAct.Controls.Add((New-Lbl 'Al abrir R6:' 636 4 80 18 $FontSm $Muted))
$cbGameProf = New-Combo $cardAct 636 22 140
$cardAct.Controls.Add((New-Lbl 'Al cerrarlo:' 782 4 80 18 $FontSm $Muted))
$cbAfterProf = New-Combo $cardAct 782 22 132
$lblMonState = New-Lbl '' 10 42 520 20 $FontSm $Muted
$cardAct.Controls.Add($lblMonState)
$lnkTips = New-Object System.Windows.Forms.LinkLabel
$lnkTips.Text = 'Qué poner en el menú del monitor'; $lnkTips.LinkColor = $Accent; $lnkTips.ActiveLinkColor = $Text; $lnkTips.Font = $FontSm
$lnkTips.Location = New-Object System.Drawing.Point(540, 44); $lnkTips.Size = New-Object System.Drawing.Size(190, 18)
$lnkFactory = New-Object System.Windows.Forms.LinkLabel
$lnkFactory.Text = 'Valores de fábrica'; $lnkFactory.LinkColor = $Bad; $lnkFactory.ActiveLinkColor = $Text; $lnkFactory.Font = $FontSm
$lnkFactory.Location = New-Object System.Drawing.Point(736, 44); $lnkFactory.Size = New-Object System.Drawing.Size(178, 18); $lnkFactory.TextAlign = 'TopRight'
$cardAct.Controls.AddRange(@($lnkTips, $lnkFactory))
$tipMon.SetToolTip($btnMonRevert, 'Deshacer el último cambio, regresar a como estaba la primera vez, o valores de fábrica.')
$tipMon.SetToolTip($lnkFactory, 'Pide al monitor regresar TODO su menú a como vino de fábrica (DDC/CI).')
$tipMon.SetToolTip($btnMonApply, 'Deja puesto el perfil elegido (por ejemplo "Escritorio").')
$tipMon.SetToolTip($btnMonSave, 'Guarda solo los perfiles del monitor y qué poner al abrir/cerrar R6. No toca audio, red ni nada más.')

$monTips = @"
Estas opciones son de cada marca y Windows no las puede cambiar.
Búscalas en el menú (botones) de tu monitor:

• Modo de imagen: FPS / Juego / Usuario (sin Cine ni Eco).
• Black eQualizer / Shadow Boost / Estabilizador de negro: medio (BenQ 6-12 de 20).
• Overdrive / Tiempo de respuesta / AMA: Rápido o Alto, NO el máximo (crea estelas).
• Baja latencia / Low Input Lag: ACTIVADO.
• Contraste dinámico, sensor de luz, Eco, luz azul baja: APAGADOS.
• Color Vibrance / Saturación: un poco arriba (BenQ 10-15).
• HDR: APAGADO para competitivo.
• FreeSync / G-Sync: activado con FPS limitados un poco debajo de tu frecuencia
  (ej. 237 en 240 Hz), o apagado con FPS libres para la latencia mínima.
• DDC/CI: ACTIVADO (para que esta app pueda cambiar brillo, contraste y colores).
• Luz nocturna de Windows: apagada mientras juegas (choca con "Aclarar sombras").
"@

$script:MonCfg = $null
$script:MonSup = $null
$script:MonLoading = $false
$script:MonProfIdx = -1
$script:MonPseudo = $null      # perfil "Como estaba" (solo para ver/aplicar)
$script:MonProfOffset = 0      # 1 si el desplegable empieza con "Como estaba"
$script:MonLive = $null
$script:MonDirty = @{}

function Set-MonStatus([string]$msg, $color = $null) {
    if ($null -eq $color) { $color = $Muted }
    $lblMonState.Text = $msg; $lblMonState.ForeColor = $color
}
function Get-MonFilter { $i = $cbMon.SelectedIndex; if ($i -le 0) { return '*' }; return [string]$cbMon.Items[$i] }
function Get-MonProfileAt([int]$i) { $all = @($script:MonCfg.Profiles); if ($i -ge 0 -and $i -lt $all.Count) { return $all[$i] }; return $null }
function Get-CurrentMonProfile { if ($script:MonPseudo) { return $script:MonPseudo }; return (Get-MonProfileAt $script:MonProfIdx) }
function Update-MonLabels {
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Red', 'Green', 'Blue') { $script:MonRows[$k].Val.Text = "$($script:MonRows[$k].Bar.Value)%" }
    $script:MonRows['Gamma'].Val.Text = (Format-Inv '{0:0.00}' ($script:MonRows['Gamma'].Bar.Value / 100.0))
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Gamma') {
        $on = $script:MonRows[$k].Chk.Checked -and $script:MonRows[$k].Chk.AutoCheck
        if ($on) { $script:MonRows[$k].Val.ForeColor = $Accent } else { $script:MonRows[$k].Val.ForeColor = $Muted }
    }
    foreach ($k in 'Red', 'Green', 'Blue') { if ($chkRGB.Checked -and $chkRGB.AutoCheck) { $script:MonRows[$k].Val.ForeColor = $Accent } else { $script:MonRows[$k].Val.ForeColor = $Muted } }
}
function Fill-ValueCombo($cb, $values, $names, $selected) {
    $cb.Items.Clear(); $cb.Tag = @($values)
    foreach ($v in @($values)) { $n = $names[[int]$v]; if (-not $n) { $n = 'Opción del fabricante' }; [void]$cb.Items.Add(("{0}  [{1:X2}]" -f $n, [int]$v)) }
    $ix = [array]::IndexOf(@($values | ForEach-Object { [int]$_ }), [int]$selected); if ($ix -lt 0 -and $cb.Items.Count -gt 0) { $ix = 0 }
    if ($ix -ge 0) { $cb.SelectedIndex = $ix }
}
function Show-MonProfile($p) {
    if (-not $p) { return }
    $script:MonLoading = $true
    $txtProfName.Text = $p.Name
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness') { $script:MonRows[$k].Chk.Checked = [bool]$p."Use$k"; $script:MonRows[$k].Bar.Value = [math]::Min(100, [math]::Max(0, [int]$p.$k)) }
    $script:MonRows['Gamma'].Chk.Checked = [bool]$p.UseGamma; $script:MonRows['Gamma'].Bar.Value = [math]::Min(160, [math]::Max(80, [int][math]::Round([double]$p.Gamma * 100)))
    $chkRGB.Checked = [bool]$p.UseRGB
    foreach ($k in 'Red', 'Green', 'Blue') { $script:MonRows[$k].Bar.Value = [math]::Min(100, [math]::Max(0, [int]$p.$k)) }
    $chkHz.Checked = [bool]$p.ForceMaxHz
    $modes = @(0x00, 0x03, 0x04, 0x05, 0x06); if ($script:MonSup -and @($script:MonSup.Modes).Count -gt 0) { $modes = @($script:MonSup.Modes) }
    $presets = @(0x01, 0x05, 0x06, 0x08, 0x0B); if ($script:MonSup -and @($script:MonSup.Presets).Count -gt 0) { $presets = @($script:MonSup.Presets) }
    Fill-ValueCombo $cbMode $modes $MonModeNames $p.Mode; $chkMode.Checked = [bool]$p.UseMode
    Fill-ValueCombo $cbPreset $presets $MonPresetNames $p.Preset; $chkPreset.Checked = [bool]$p.UsePreset
    Update-MonLabels
    $script:MonLoading = $false
}
# Copia lo que hay en pantalla al perfil que se está editando
function Read-MonProfileUi {
    $p = Get-CurrentMonProfile
    if (-not $p -or $script:MonLoading -or $script:MonPseudo) { return $p }
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness') { $p."Use$k" = [bool]$script:MonRows[$k].Chk.Checked; $p.$k = $script:MonRows[$k].Bar.Value }
    $p.UseGamma = [bool]$script:MonRows['Gamma'].Chk.Checked; $p.Gamma = [math]::Round($script:MonRows['Gamma'].Bar.Value / 100.0, 2)
    $p.UseRGB = [bool]$chkRGB.Checked
    foreach ($k in 'Red', 'Green', 'Blue') { $p.$k = $script:MonRows[$k].Bar.Value }
    $p.UseMode = [bool]$chkMode.Checked; if ($cbMode.SelectedIndex -ge 0) { $p.Mode = [int]@($cbMode.Tag)[$cbMode.SelectedIndex] }
    $p.UsePreset = [bool]$chkPreset.Checked; if ($cbPreset.SelectedIndex -ge 0) { $p.Preset = [int]@($cbPreset.Tag)[$cbPreset.SelectedIndex] }
    $p.ForceMaxHz = [bool]$chkHz.Checked
    return $p
}
# $i es la posición en el desplegable (0 puede ser "Como estaba")
function Select-MonProfile([int]$i) {
    $script:MonLoading = $true; if ($cbProf.SelectedIndex -ne $i) { $cbProf.SelectedIndex = $i }; $script:MonLoading = $false
    if ($script:MonProfOffset -eq 1 -and $i -eq 0) {
        $script:MonPseudo = ConvertTo-MonProfileFromSnapshot (Get-MonOriginal)
        $script:MonProfIdx = -1
    } else {
        $script:MonPseudo = $null
        $script:MonProfIdx = $i - $script:MonProfOffset
    }
    $ro = [bool]$script:MonPseudo
    $cardImg.Enabled = -not $ro; $cardCol.Enabled = -not $ro
    $txtProfName.ReadOnly = $ro; $btnProfDel.Enabled = -not $ro
    Show-MonProfile (Get-CurrentMonProfile)
    if ($ro) {
        $o = Get-MonOriginal
        $txtProfName.Text = "Foto del $($o.Taken)"
        Set-MonStatus "'Como estaba' es la foto de tu monitor del $($o.Taken). Aplicar = regresar a ella; Copiar = hacer un perfil editable." $Text
    }
    if ($script:MonLive) { foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Gamma', 'RGB', 'Mode', 'Preset', 'Hz') { $script:MonDirty[$k] = $true } }
}
function Update-ProfileLists([string]$select) {
    $script:MonLoading = $true
    $cbProf.Items.Clear(); $cbGameProf.Items.Clear(); $cbAfterProf.Items.Clear()
    [void]$cbGameProf.Items.Add('No cambiar el monitor')
    [void]$cbAfterProf.Items.Add('Como estaba')
    $o = Get-MonOriginal
    $script:MonProfOffset = 0
    if ($o) { [void]$cbProf.Items.Add("↺ Como estaba ($($o.Taken))"); $script:MonProfOffset = 1 }
    foreach ($p in @($script:MonCfg.Profiles)) { [void]$cbProf.Items.Add($p.Name); [void]$cbGameProf.Items.Add($p.Name); [void]$cbAfterProf.Items.Add($p.Name) }
    $g = 0; if ($script:MonCfg.Enabled) { $g = $cbGameProf.Items.IndexOf([string]$script:MonCfg.GameProfile); if ($g -lt 1) { $g = 1 } }
    if ($g -ge $cbGameProf.Items.Count) { $g = 0 }
    $cbGameProf.SelectedIndex = $g
    $a = 0; if ($script:MonCfg.AfterGame -ne 'restore') { $a = [math]::Max(0, $cbAfterProf.Items.IndexOf([string]$script:MonCfg.AfterGame)) }; $cbAfterProf.SelectedIndex = $a
    $script:MonLoading = $false
    $ix = $cbProf.Items.IndexOf($select); if ($ix -lt 0) { $ix = $script:MonProfOffset }
    if ($ix -ge $cbProf.Items.Count) { $ix = 0 }
    if ($cbProf.Items.Count -gt 0) { Select-MonProfile $ix }
}
function Update-MonSupportView {
    $s = $script:MonSup
    $name = $s.Model; if (-not $name) { $name = 'Tu monitor' }
    $have = @(); $not = @()
    foreach ($pair in @(@('Brightness', 'brillo'), @('Contrast', 'contraste'), @('Sharpness', 'nitidez'), @('Red', 'colores'))) { if ($s.Pct[$pair[0]]) { $have += $pair[1] } else { $not += $pair[1] } }
    if (@($s.Modes).Count -gt 0) { $have += 'modo de imagen' } else { $not += 'modo de imagen' }
    if (@($s.Presets).Count -gt 0) { $have += 'temperatura' } else { $not += 'temperatura' }
    if ($s.Wmi) { $lblMonInfo.Text = 'Pantalla de laptop: la app controla el brillo (por Windows). Contraste, colores y modo no aplican.'; $lblMonInfo.ForeColor = $Text }
    elseif ($s.Ddc) { $lblMonInfo.Text = "✔ $name permite: $($have -join ', ')." + $(if ($not.Count) { "   ✖ No permite: $($not -join ', ')." } else { '' }); $lblMonInfo.ForeColor = $Good }
    else { $lblMonInfo.Text = "✖ $name no respondió por DDC/CI. Actívalo en el menú del monitor y pulsa 'Volver a leer'. Aclarar sombras y Hz sí funcionan."; $lblMonInfo.ForeColor = $Warn }
    # Lo que el monitor no permite se ve en gris limpio (no con el relieve de Windows) y explica por qué
    function Set-MonAvail($chk, [bool]$ok) {
        $chk.AutoCheck = $ok
        if ($ok) { $chk.ForeColor = $Text; $tipMon.SetToolTip($chk, '') }
        else { $chk.ForeColor = [System.Drawing.Color]::FromArgb(95, 100, 115); $tipMon.SetToolTip($chk, 'Tu monitor no permite cambiar esto por DDC/CI.') }
    }
    foreach ($k in 'Brightness', 'Contrast', 'Sharpness') { $ok = [bool]$s.Pct[$k]; Set-MonAvail $script:MonRows[$k].Chk $ok; $script:MonRows[$k].Bar.Enabled = $ok }
    $okRgb = [bool]($s.Pct['Red'] -and $s.Pct['Green'] -and $s.Pct['Blue'])
    Set-MonAvail $chkRGB $okRgb; foreach ($k in 'Red', 'Green', 'Blue') { $script:MonRows[$k].Bar.Enabled = $okRgb }
    Set-MonAvail $chkMode (@($s.Modes).Count -gt 0); $cbMode.Enabled = (@($s.Modes).Count -gt 0)
    Set-MonAvail $chkPreset (@($s.Presets).Count -gt 0); $cbPreset.Enabled = (@($s.Presets).Count -gt 0)
    $ri = Get-RefreshInfo
    if ($ri) {
        $lblHz.Text = "$($ri.Hz) Hz  (máximo $($ri.Max) Hz)"
        if ($ri.Hz -lt $ri.Max) { $lblHz.ForeColor = $Bad; $btnHzMax.Enabled = $true } else { $lblHz.ForeColor = $Good; $btnHzMax.Enabled = $false }
    } else { $lblHz.Text = 'Hz: no se pudo leer'; $btnHzMax.Enabled = $false }
    Update-MonLabels
}
function Update-MonAutoText {
    if ($script:MonLive) { return }
    if ((Get-AudioTaskState) -eq 'off') { Set-MonStatus "Para que cambie solo al jugar, activa el 'Modo juego automático' en la sección Audio/Auto." $Warn }
    elseif ($cbGameProf.SelectedIndex -le 0) { Set-MonStatus 'El modo juego no tocará el monitor.' }
    else { Set-MonStatus "Automático: al abrir R6 pone '$($cbGameProf.Text)'; al cerrarlo: $($cbAfterProf.Text.ToLower())." $Good }
}
function Initialize-MonitorTab([bool]$rescan, [bool]$reload = $true) {
    if ($reload -or -not $script:MonCfg) { $script:MonCfg = Get-MonitorCfg }
    if ($rescan -or -not $script:MonSup) {
        $lblMonInfo.Text = 'Leyendo tu monitor (tarda unos segundos)...'; $lblMonInfo.ForeColor = $Text
        [System.Windows.Forms.Application]::DoEvents()
        $script:MonLoading = $true
        $cbMon.Items.Clear(); [void]$cbMon.Items.Add('Todos los monitores')
        foreach ($m in @(Get-Monitors)) { if ($cbMon.Items.IndexOf($m.Name) -lt 0) { [void]$cbMon.Items.Add($m.Name) } }
        $ix = 0; if ($script:MonCfg.Monitor -and $script:MonCfg.Monitor -ne '*') { $ix = [math]::Max(0, $cbMon.Items.IndexOf([string]$script:MonCfg.Monitor)) }
        $cbMon.SelectedIndex = $ix
        $script:MonLoading = $false
        $script:MonSup = Get-MonSupport (Get-MonFilter)
        # Primera vez: guarda cómo estaba el monitor antes de que la app lo toque
        $o = Get-MonOriginal
        if (-not $o) { Save-MonOriginal (Get-MonSnapshot '*'); Log '  Se guardó cómo está tu monitor ahora (para "Regresar a como estaba").' }
        elseif ($script:MonSup.Ddc -and @($o.Values | Where-Object { $_.Code -ne 'WMI' }).Count -eq 0) {
            Log "  La foto de 'como estaba' no tiene valores del monitor. Ajústalo a tu gusto y usa 'Regresar ▾ > Guardar cómo está AHORA'."
        }
    }
    Update-MonSupportView
    $sel = ''; $cur = Get-CurrentMonProfile; if ($cur) { $sel = $cur.Name } else { $sel = [string]$script:MonCfg.GameProfile }
    Update-ProfileLists $sel
    Update-MonAutoText
}
function Save-MonitorUi {
    [void](Read-MonProfileUi)
    $script:MonCfg.Monitor = (Get-MonFilter)
    $script:MonCfg.Enabled = ($cbGameProf.SelectedIndex -gt 0)
    if ($cbGameProf.SelectedIndex -gt 0) { $script:MonCfg.GameProfile = [string]$cbGameProf.Text }
    if ($cbAfterProf.SelectedIndex -le 0) { $script:MonCfg.AfterGame = 'restore' } else { $script:MonCfg.AfterGame = [string]$cbAfterProf.Text }
    Save-MonitorCfg $script:MonCfg
}

# ---- Vista en vivo ----
$monLiveTimer = New-Object System.Windows.Forms.Timer
$monLiveTimer.Interval = 250
$monLiveTimer.Add_Tick({
    if (-not $script:MonLive -or $script:MonDirty.Count -eq 0) { return }
    $keys = @($script:MonDirty.Keys); $script:MonDirty = @{}
    $p = Read-MonProfileUi
    $order = @('Mode', 'Preset', 'Brightness', 'Contrast', 'Sharpness', 'RGB', 'Gamma', 'Hz')
    $fails = @()
    foreach ($k in $order) {
        if ($keys -notcontains $k) { continue }
        $ok = $false; try { $ok = Set-MonOne $k $p (Get-MonFilter) $script:MonLive } catch {}
        if (-not $ok) { $fails += $k }
    }
    if ($fails.Count -gt 0) { Set-MonStatus "Ver en vivo: el monitor no aceptó $($fails -join ', ')." $Warn } else { Set-MonStatus 'Ver en vivo: los cambios se ven al momento. Apágalo para regresar como estaba.' $Good }
})
function Mark-MonDirty([string]$key) {
    if ($script:MonLoading) { return }
    Update-MonLabels
    if ($script:MonLive) { $script:MonDirty[$key] = $true }
}
function Stop-MonLive([bool]$restore) {
    if (-not $script:MonLive) { return }
    $snap = $script:MonLive; $script:MonLive = $null; $monLiveTimer.Stop(); $script:MonDirty = @{}
    $script:MonLoading = $true; $chkLive.Checked = $false; $script:MonLoading = $false
    if ($restore) {
        $tpMon.Cursor = 'WaitCursor'
        Set-MonStatus 'Regresando tu monitor a como estaba...' $Text
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 400
        [void](Restore-MonSnapshot $snap $false)
        $tpMon.Cursor = 'Default'
        $failed = @($script:MonUndoFailed)
        if ($failed.Count -gt 0) {
            $names = ($failed | ForEach-Object { Get-MonCodeName $_.Code } | Select-Object -Unique) -join ', '
            Log "  Tu monitor no quiso regresar: $names."
            Set-MonStatus "Tu monitor no quiso regresar: $names. Usa 'Regresar a como estaba' o 'Valores de fábrica'." $Bad
            return
        }
        Set-MonStatus 'Listo: tu monitor regresó a como estaba ✔' $Good
        return
    }
    Update-MonAutoText
}
$chkLive.Add_CheckedChanged({
    if ($script:MonLoading) { return }
    if ($chkLive.Checked) {
        $tpMon.Cursor = 'WaitCursor'
        $script:MonLive = Save-MonLast (Get-MonFilter)
        $tpMon.Cursor = 'Default'
        foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Gamma', 'RGB', 'Mode', 'Preset', 'Hz') { $script:MonDirty[$k] = $true }
        $monLiveTimer.Start()
        Log "  Ver en vivo activado para '$((Get-CurrentMonProfile).Name)'."
    } else {
        Stop-MonLive $true
        Log '  Ver en vivo apagado: monitor regresado a como estaba.'
    }
})

# ---- Eventos ----
foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Gamma') {
    $script:MonRows[$k].Bar.Tag = $k
    $script:MonRows[$k].Chk.Tag = $k
    $script:MonRows[$k].Bar.Add_ValueChanged({ Mark-MonDirty $this.Tag })
    $script:MonRows[$k].Chk.Add_CheckedChanged({ Mark-MonDirty $this.Tag })
}
foreach ($k in 'Red', 'Green', 'Blue') { $script:MonRows[$k].Bar.Add_ValueChanged({ Mark-MonDirty 'RGB' }) }
$chkRGB.Add_CheckedChanged({ Mark-MonDirty 'RGB' })
$chkMode.Add_CheckedChanged({ Mark-MonDirty 'Mode' }); $cbMode.Add_SelectedIndexChanged({ Mark-MonDirty 'Mode' })
$chkPreset.Add_CheckedChanged({ Mark-MonDirty 'Preset' }); $cbPreset.Add_SelectedIndexChanged({ Mark-MonDirty 'Preset' })
$chkHz.Add_CheckedChanged({ Mark-MonDirty 'Hz' })

$cbProf.Add_SelectedIndexChanged({
    if ($script:MonLoading) { return }
    [void](Read-MonProfileUi)          # guarda lo que estabas editando en el perfil anterior
    Select-MonProfile $cbProf.SelectedIndex
})
$cbMon.Add_SelectedIndexChanged({
    if ($script:MonLoading) { return }
    Stop-MonLive $true
    $tpMon.Cursor = 'WaitCursor'
    $lblMonInfo.Text = 'Leyendo el monitor...'; [System.Windows.Forms.Application]::DoEvents()
    $script:MonSup = Get-MonSupport (Get-MonFilter); Update-MonSupportView; Show-MonProfile (Get-CurrentMonProfile)
    $tpMon.Cursor = 'Default'
})
$cbGameProf.Add_SelectedIndexChanged({ if (-not $script:MonLoading) { Update-MonAutoText } })
$cbAfterProf.Add_SelectedIndexChanged({ if (-not $script:MonLoading) { Update-MonAutoText } })
$btnMonScan.Add_Click({ Stop-MonLive $true; $tpMon.Cursor = 'WaitCursor'; [void](Read-MonProfileUi); Initialize-MonitorTab $true $false; $tpMon.Cursor = 'Default' })
$btnMonDiag.Add_Click({
    $tpMon.Cursor = 'WaitCursor'
    $d = Get-MonDiagnostic
    $tpMon.Cursor = 'Default'
    try { [System.Windows.Forms.Clipboard]::SetText($d) } catch {}
    Add-Content -Path $LogFile -Value $d -ErrorAction SilentlyContinue
    Show-Msg ($d + "`n(Copiado al portapapeles: pégalo en el chat si algo no funciona.)")
})
$lnkTips.Add_LinkClicked({ Show-InfoWindow 'Qué poner en el menú del monitor' ("MENÚ DEL MONITOR`n" + $monTips) })

function Add-MonProfile($p) {
    [void](Read-MonProfileUi)
    $names = @($script:MonCfg.Profiles | ForEach-Object { $_.Name })
    $base = $p.Name; $n = 2
    while ($names -contains $p.Name) { $p.Name = "$base $n"; $n++ }
    $script:MonCfg.Profiles = @($script:MonCfg.Profiles) + @($p)
    Update-ProfileLists $p.Name
    Set-MonStatus "Perfil '$($p.Name)' creado. Acuérdate de GUARDAR." $Text
}
$btnProfNew.Add_Click({ Add-MonProfile (New-MonProfile 'Perfil nuevo') })
$btnProfCopy.Add_Click({
    $c = Read-MonProfileUi
    if (-not $c) { return }
    $p = Complete-MonProfile ($c | ConvertTo-Json | ConvertFrom-Json)
    if ($script:MonPseudo) { $p.Name = 'Como estaba (editable)' } else { $p.Name = "$($c.Name) (copia)" }
    Add-MonProfile $p
})
$btnProfFromCur.Add_Click({
    $tpMon.Cursor = 'WaitCursor'
    $script:MonSup = Get-MonSupport (Get-MonFilter)
    $tpMon.Cursor = 'Default'
    Add-MonProfile (New-MonProfileFromCurrent "Mis valores $(Get-Date -Format 'dd-MM HH.mm')" $script:MonSup)
})
$btnProfDel.Add_Click({
    if ($script:MonPseudo) { return }
    $p = Get-CurrentMonProfile
    if (-not $p) { return }
    if (@($script:MonCfg.Profiles).Count -le 1) { Show-Msg 'Debe quedar al menos un perfil.'; return }
    if (-not (Ask "¿Borrar el perfil '$($p.Name)'?")) { return }
    $script:MonCfg.Profiles = @($script:MonCfg.Profiles | Where-Object { -not [object]::ReferenceEquals($_, $p) })
    if ($script:MonCfg.GameProfile -eq $p.Name) { $script:MonCfg.GameProfile = @($script:MonCfg.Profiles)[0].Name }
    if ($script:MonCfg.AfterGame -eq $p.Name) { $script:MonCfg.AfterGame = 'restore' }
    $script:MonProfIdx = -1
    Update-ProfileLists ''
})
function Rename-MonProfile {
    if ($script:MonPseudo) { return }
    $p = Get-CurrentMonProfile; $new = $txtProfName.Text.Trim()
    if (-not $p -or -not $new -or $new -eq $p.Name) { return }
    if (@($script:MonCfg.Profiles | Where-Object { $_.Name -eq $new }).Count -gt 0) { Show-Msg 'Ya hay un perfil con ese nombre.'; $txtProfName.Text = $p.Name; return }
    if ($script:MonCfg.GameProfile -eq $p.Name) { $script:MonCfg.GameProfile = $new }
    if ($script:MonCfg.AfterGame -eq $p.Name) { $script:MonCfg.AfterGame = $new }
    [void](Read-MonProfileUi)
    $p.Name = $new
    Update-ProfileLists $new
}
$txtProfName.Add_Leave({ Rename-MonProfile })
$txtProfName.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Enter') { Rename-MonProfile; $e.SuppressKeyPress = $true } })

$btnHzMax.Add_Click({
    $ri = Get-RefreshInfo
    if (-not $ri) { return }
    $r = -1; try { $r = [R6PBM.Mon]::SetRefresh($ri.Max, $true) } catch {}
    if ($r -eq 0) { Log "  Monitor en $($ri.Max) Hz (guardado en Windows)."; Set-MonStatus "Tu monitor quedó en $($ri.Max) Hz." $Good }
    else { Show-Msg "Windows no aceptó $($ri.Max) Hz. Cámbialo en Configuración > Pantalla > Pantalla avanzada > Frecuencia de actualización." 'Warning' }
    Update-MonSupportView
})
$btnMonApply.Add_Click({
    if ($script:MonPseudo) { [void](Save-MonLast (Get-MonFilter)); Invoke-MonRestore (Get-MonOriginal) 'como estaba'; return }
    $p = Read-MonProfileUi
    if (-not $p) { return }
    Stop-MonLive $false
    $tpMon.Cursor = 'WaitCursor'; [void](Save-MonLast (Get-MonFilter)); Invoke-MonProfileNow $p (Get-MonFilter); $tpMon.Cursor = 'Default'
    Log "  Perfil '$($p.Name)' aplicado al monitor."
    Set-MonStatus "Perfil '$($p.Name)' aplicado. Para deshacerlo: Regresar a como estaba." $Good
})
function Invoke-MonRestore($snap, [string]$label) {
    Stop-MonLive $false
    if (-not $snap) { Show-Msg "Todavía no hay una foto de '$label'."; return }
    $tpMon.Cursor = 'WaitCursor'
    Set-MonStatus "Regresando tu monitor ($label)..." $Text; [System.Windows.Forms.Application]::DoEvents()
    [void](Restore-MonSnapshot $snap $true)
    Start-Sleep -Milliseconds 300
    $cmp = Compare-MonSnapshot $snap
    $tpMon.Cursor = 'Default'
    $nVals = @($snap.Values | Where-Object { $_.Code -ne 'WMI' }).Count
    if ($nVals -eq 0) {
        Set-MonStatus "Gamma y Hz regresados. La foto '$label' no tiene valores del monitor (no respondía por DDC/CI cuando se tomó)." $Warn
        Log "  Regresado ($label): solo gamma y Hz; la foto no tenía valores del monitor."
    } elseif ($cmp.Bad.Count -gt 0) {
        $onlyRgb = @($cmp.Bad | Where-Object { $_ -notmatch '^(rojo|verde|azul) ' }).Count -eq 0
        if ($onlyRgb) { Set-MonStatus "Todo regresó menos los colores: tu monitor no deja cambiarlos por DDC/CI. Si se ven bien, 'Guardar cómo está AHORA'; si no, 'Colores de fábrica'." $Warn }
        else { Set-MonStatus "No regresó todo: $($cmp.Bad -join ', '). Prueba 'Restablecer de fábrica'." $Bad }
        Log "  Regresado ($label) con fallas. Bien: $($cmp.Ok -join ', '). Mal: $($cmp.Bad -join ', ')."
    } else {
        Set-MonStatus "Listo ($label) ✔  $($cmp.Ok -join ', '), gamma normal." $Good
        Log "  Monitor regresado ($label): $($cmp.Ok -join ', ')."
    }
    $script:MonSup = Get-MonSupport (Get-MonFilter); Update-MonSupportView
}
function Invoke-MonFactory([int]$code, [string]$what) {
    if (-not (Ask "Se le pedirá a tu monitor regresar $what a como vino de fábrica (por DDC/CI).`n`n¿Continuar?")) { return }
    Stop-MonLive $false
    $tpMon.Cursor = 'WaitCursor'
    [void](Save-MonLast (Get-MonFilter))
    $n = Reset-MonFactory (Get-MonFilter) $code
    Start-Sleep -Milliseconds 800
    $tpMon.Cursor = 'Default'
    if ($n -gt 0) { Log "  Fábrica ($what) en $n monitor(es)."; Set-MonStatus "Listo: $what de fábrica ✔ (se puede deshacer con 'Deshacer el último cambio')." $Good }
    else { Show-Msg 'Tu monitor no aceptó el comando. Usa la opción "Restablecer / Reset" en el menú del propio monitor.' 'Warning' }
    $script:MonSup = Get-MonSupport (Get-MonFilter); Update-MonSupportView
}
$menuRevert = New-Object System.Windows.Forms.ContextMenuStrip
$menuRevert.BackColor = $Panel2; $menuRevert.ForeColor = $Text; $menuRevert.ShowImageMargin = $false; $menuRevert.Font = $Font
function Add-MenuItem([string]$caption, [scriptblock]$action, [bool]$enabled = $true) {
    $it = New-Object System.Windows.Forms.ToolStripMenuItem($caption)
    $it.ForeColor = $Text; $it.BackColor = $Panel2; $it.Enabled = $enabled
    $it.Add_Click($action)
    [void]$menuRevert.Items.Add($it)
}
$btnMonRevert.Add_Click({
    $menuRevert.Items.Clear()
    $last = Get-MonLast; $orig = Get-MonOriginal
    $lastTxt = 'no hay'; if ($last) { $lastTxt = $last.Taken }
    $origTxt = 'no hay'; if ($orig) { $origTxt = "$($orig.Taken), $(@($orig.Values | Where-Object { $_.Code -ne 'WMI' }).Count) valores" }
    Add-MenuItem "↺  Deshacer el último cambio  ($lastTxt)" { Invoke-MonRestore (Get-MonLast) 'antes del último cambio' } ([bool]$last)
    Add-MenuItem "↺  Como estaba la primera vez  ($origTxt)" { Invoke-MonRestore (Get-MonOriginal) 'como estaba la primera vez' } ([bool]$orig)
    [void]$menuRevert.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    Add-MenuItem '★  Guardar cómo está AHORA como "como estaba"' {
        $tpMon.Cursor = 'WaitCursor'; $s2 = Get-MonSnapshot '*'; Save-MonOriginal $s2; $tpMon.Cursor = 'Default'
        Log "  Nueva foto de 'como estaba' guardada ($(@($s2.Values).Count) valores)."
        $cur = Get-CurrentMonProfile; $nm = ''; if ($cur -and -not $script:MonPseudo) { $nm = $cur.Name }
        Update-ProfileLists $nm
        Set-MonStatus "Guardado: así quedará tu monitor cuando pulses 'Como estaba la primera vez'." $Good
    }
    Add-MenuItem '☀  Quitar el aclarado de sombras (gamma normal)' { try { [void][R6PBM.Mon]::SetGamma(1.0); Set-MonStatus 'Gamma normal ✔' $Good; Log '  Gamma regresada a normal.' } catch {} }
    [void]$menuRevert.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    Add-MenuItem '⚙  Brillo y contraste de fábrica' { Invoke-MonFactory 0x05 'el brillo y el contraste' }
    Add-MenuItem '⚙  Colores de fábrica' { Invoke-MonFactory 0x08 'los colores' }
    Add-MenuItem '⚙  TODO el monitor de fábrica' { Invoke-MonFactory 0x04 'TODO su menú (brillo, colores, Black eQualizer, overdrive...)' }
    $menuRevert.Show($btnMonRevert, (New-Object System.Drawing.Point(0, $btnMonRevert.Height)))
})
$lnkFactory.Add_LinkClicked({ Invoke-MonFactory 0x04 'TODO su menú (brillo, colores, Black eQualizer, overdrive...)' })
$btnMonSave.Add_Click({
    Stop-MonLive $true
    Save-MonitorUi
    $p = Get-CurrentMonProfile
    if ($script:MonPseudo) { $p = [pscustomobject]@{ Name = 'Como estaba' } }
    Log "  Monitor guardado: perfil '$($p.Name)' ($(@($script:MonCfg.Profiles).Count) perfiles). Al abrir R6: $(if ($script:MonCfg.Enabled) { "'$($script:MonCfg.GameProfile)'" } else { 'no cambiar' })."
    # El modo juego lee este archivo cada vez que abres R6; solo se actualiza el vigilante si es de una versión vieja
    try { [void](Update-WatcherIfOld) } catch {}
    Set-MonStatus "Perfil del monitor '$($p.Name)' guardado ✔" $Good
})
$tpMon.Add_Enter({ if (-not $script:MonCfg) { $tpMon.Cursor = 'WaitCursor'; Initialize-MonitorTab $true; $tpMon.Cursor = 'Default' } else { Update-MonAutoText } })
$tpMon.Add_Leave({ if ($script:MonLive) { Stop-MonLive $true; Log '  Ver en vivo apagado al salir de la pestaña.' } })
$form.Add_FormClosing({ if ($script:MonLive) { Stop-MonLive $true } })

$btnPlay.Add_Click({
    if (Get-Process -Name 'RainbowSix', 'RainbowSix_Vulkan' -ErrorAction SilentlyContinue) { Show-Msg 'Rainbow Six Siege ya está abierto.'; return }
    $l = Get-R6Launcher
    if (-not $l) { Show-Msg "No encontré R6 instalado en Steam ni en Ubisoft Connect.`nÁbrelo como siempre: si activaste el modo juego automático (sección Audio/Auto), igual se aplica."; return }
    Log '=== Preparando partida ==='
    Opt-Flush
    $procs = @(Get-Process -Name $BgApps -ErrorAction SilentlyContinue)
    if ($procs.Count -gt 0) {
        $names = ($procs | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
        if (Ask "Antes de jugar, ¿cerrar estas apps que usan tu internet?`n`n$names") { $procs | Stop-Process -Force -ErrorAction SilentlyContinue; Log "  Apps cerradas: $names" }
    }
    $ac = Get-AudioCfg
    if ($ac.OutputId) {
        $cur = $null; try { $cur = [R6PBA.Vol]::DefaultId() } catch {}
        if ($cur -and $cur -ne $ac.OutputId -and (Set-AudioOutput $ac.OutputId)) { Log "  Salida de audio: $($ac.OutputName)" }
    }
    Log "  Abriendo R6 con $($l.Name)..."
    Start-Process $l.Uri
})

# ---------- Arranque ----------
function Restore-AppSettings {
    $st = Get-AppSettings
    if (-not $st) { return }
    if ($null -ne $st.Profile -and $st.Profile -ge 0 -and $st.Profile -lt $cbProfile.Items.Count) { $cbProfile.SelectedIndex = [int]$st.Profile }
    if ($st.Dpi) { $txtDpi.Text = [string]$st.Dpi }
    if ($null -ne $st.Adapt) { $chkAdapt.Checked = [bool]$st.Adapt }
    if ($null -ne $st.Pro -and $st.Pro -ge 0 -and $st.Pro -lt $lbPros.Items.Count) { $lbPros.SelectedIndex = [int]$st.Pro }
    if (-not $TestMode -and $null -ne $st.Tab -and $st.Tab -ge 0 -and $st.Tab -lt $tabs.TabPages.Count) { $tabs.SelectedIndex = [int]$st.Tab }
}
function Start-App {
    Log "R6 Ping Booster v$AppVersion listo. Empieza por la sección Diagnóstico o pulsa JUGAR R6."
    if ($script:Backup.Count -gt 0) { Log "Hay $($script:Backup.Count) cambios aplicados anteriormente (se pueden restaurar)." }
    Refresh-Profiles
    Restore-AppSettings
    $script:AudioOn = ((Get-AudioTaskState) -ne 'off')
    try { if (Update-WatcherIfOld) { Log '  Modo juego automático actualizado a esta versión.' } } catch {}
    Update-Status
    $latest = Get-LatestVersion
    if ($latest -and (Test-NewerVersion $latest $AppVersion)) {
        $lblUpdate.Text = "Nueva versión $latest disponible (clic para descargar)"
        Log "  Hay una versión nueva ($latest) en $RepoUrl"
    }
}
$form.Add_Shown({ [R6PBUI.Gfx]::DarkTitle($form); [R6PBUI.Gfx]::DarkTree($form); Start-App })
$form.Add_FormClosing({
    $timer.Stop()
    Save-AppSettings ([pscustomobject]@{ Pro = $lbPros.SelectedIndex; Dpi = $txtDpi.Text; Adapt = $chkAdapt.Checked; Profile = $cbProfile.SelectedIndex; Tab = $tabs.SelectedIndex })
})

# ---------- Tarjetas: agrupan cada sección en bloques con esquinas redondeadas ----------
function Add-PageCard($page, [int]$x, [int]$y, [int]$w, [int]$h, [int]$dx = 0, [int]$dy = 0) {
    $card = New-Object R6PBUI.Card
    $card.Location = New-Object System.Drawing.Point($x, $y); $card.Size = New-Object System.Drawing.Size($w, $h)
    $card.BackColor = $CardBg
    $inside = @($page.Controls | Where-Object { $_ -isnot [R6PBUI.Card] -and $_.Left -ge $x -and $_.Top -ge $y -and $_.Left -lt ($x + $w) -and $_.Top -lt ($y + $h) })
    foreach ($c in $inside) {
        $page.Controls.Remove($c)
        $c.Location = New-Object System.Drawing.Point(($c.Left - $x + $dx), ($c.Top - $y + $dy))
        if ($c.BackColor.ToArgb() -eq $Panel.ToArgb()) { $c.BackColor = $CardBg }
        $card.Controls.Add($c)
    }
    $page.Controls.Add($card); $card.SendToBack()
    return $card
}
[void](Add-PageCard $tpDiag 6 6 576 408)
[void](Add-PageCard $tpDiag 588 6 344 408)
[void](Add-PageCard $tpOpt 6 6 618 408 2 2)
[void](Add-PageCard $tpOpt 630 6 302 408)
[void](Add-PageCard $tpSrv 6 6 926 106 0 3)
[void](Add-PageCard $tpSrv 6 116 926 298 0 8)
[void](Add-PageCard $tpPro 6 6 184 408 0 2)
[void](Add-PageCard $tpPro 194 6 454 408 6 4)
[void](Add-PageCard $tpPro 652 6 280 408)
[void](Add-PageCard $tpMp 6 6 462 408 0 2)
[void](Add-PageCard $tpMp 474 6 458 408 2 2)
[void](Add-PageCard $tpAud 6 4 462 410 2 2)

# ---------- Barra de navegación (reemplaza los encabezados de pestañas, que Windows pinta en blanco) ----------
$navBar = New-Object System.Windows.Forms.Panel
$navBar.Location = New-Object System.Drawing.Point(10, 74); $navBar.Size = New-Object System.Drawing.Size(954, 38)
$navBar.BackColor = $Bg
$form.Controls.Add($navBar)
$script:NavBtns = @()
$navW = [int][math]::Floor((954 - 7 * 3) / 8)
$glyphName = @('Segoe Fluent Icons', 'Segoe MDL2 Assets') | Where-Object { [R6PBUI.Gfx]::HasFont($_) } | Select-Object -First 1
$navGlyphs = @(0xE9D9, 0xE945, 0xE774, 0xE82F, 0xE716, 0xE962, 0xE7F6, 0xE7F4)
$navFont = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
for ($i = 0; $i -lt $tabs.TabPages.Count; $i++) {
    $nb = New-Object R6PBUI.NavBtn
    $nb.Text = ($tabs.TabPages[$i].Text -replace '^\d+\.\s*', '')
    $nb.Location = New-Object System.Drawing.Point(($i * ($navW + 3)), 0); $nb.Size = New-Object System.Drawing.Size($navW, 38)
    $nb.Font = $navFont; $nb.BackColor = $Bg; $nb.Cursor = [System.Windows.Forms.Cursors]::Hand
    $nb.ActiveBack = $Panel; $nb.TextColor = $Text; $nb.MutedColor = $Muted
    if ($glyphName -and $i -lt $navGlyphs.Count) { $nb.GlyphFont = New-Object System.Drawing.Font($glyphName, 11); $nb.Glyph = [string][char]$navGlyphs[$i] }
    $nb.Tag = $i
    $nb.Add_Click({ $tabs.SelectedIndex = [int]$this.Tag })
    $navBar.Controls.Add($nb)
    $script:NavBtns += $nb
}
$navTip = New-Object System.Windows.Forms.ToolTip
for ($i = 0; $i -lt $script:NavBtns.Count; $i++) { $navTip.SetToolTip($script:NavBtns[$i], "Sección $($i + 1)  ·  Ctrl+$($i + 1)") }
function Update-Nav {
    foreach ($nb in $script:NavBtns) { $nb.Active = ([int]$nb.Tag -eq $tabs.SelectedIndex); $nb.Invalidate() }
}
$tabs.Add_SelectedIndexChanged({ Update-Nav })
Update-Nav

# Atajos: Ctrl+1 ... Ctrl+8 para cambiar de sección
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($s, $e)
    if ($e.Control -and $e.KeyCode -ge [System.Windows.Forms.Keys]::D1 -and $e.KeyCode -le [System.Windows.Forms.Keys]::D8) {
        $ix = [int]$e.KeyCode - [int][System.Windows.Forms.Keys]::D1
        if ($ix -lt $tabs.TabPages.Count) { $tabs.SelectedIndex = $ix; $e.Handled = $true; $e.SuppressKeyPress = $true }
    }
})

# Tablas oscuras (Windows pinta los encabezados en blanco)
function Set-DarkListViews($root) {
    foreach ($c in $root.Controls) {
        if ($c -is [System.Windows.Forms.ListView]) {
            $c.OwnerDraw = $true
            $c.Add_DrawColumnHeader({
                param($s, $e)
                $br = New-Object System.Drawing.SolidBrush $Panel2
                $e.Graphics.FillRectangle($br, $e.Bounds); $br.Dispose()
                $r = New-Object System.Drawing.Rectangle(($e.Bounds.X + 6), $e.Bounds.Y, ($e.Bounds.Width - 8), $e.Bounds.Height)
                $flags = [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
                [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Header.Text, $FontBold, $r, $Muted, $flags)
                $pen = New-Object System.Drawing.Pen $Bg
                $e.Graphics.DrawLine($pen, ($e.Bounds.Right - 1), ($e.Bounds.Y + 4), ($e.Bounds.Right - 1), ($e.Bounds.Bottom - 4)); $pen.Dispose()
            })
            $c.Add_DrawItem({ param($s, $e) if ($s.View -ne 'Details') { $e.DrawDefault = $true } })
            $c.Add_DrawSubItem({
                param($s, $e)
                $bgc = $s.BackColor
                if ($e.Item.Selected) { $bgc = $RowSel } elseif ($e.ItemIndex % 2 -eq 1) { $bgc = $RowAlt }
                $br = New-Object System.Drawing.SolidBrush $bgc
                $e.Graphics.FillRectangle($br, $e.Bounds); $br.Dispose()
                $fc = $e.SubItem.ForeColor
                if ($e.Item.UseItemStyleForSubItems) { $fc = $e.Item.ForeColor }
                $r = New-Object System.Drawing.Rectangle(($e.Bounds.X + 6), $e.Bounds.Y, ($e.Bounds.Width - 8), $e.Bounds.Height)
                $flags = [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis -bor [System.Windows.Forms.TextFormatFlags]::SingleLine
                [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.SubItem.Text, $s.Font, $r, $fc, $flags)
            })
            $c.Add_SelectedIndexChanged({ $this.Invalidate() })
            if ($c.Columns.Count -gt 0) { $c.Columns[$c.Columns.Count - 1].Width = -2 }
        }
        if ($c.HasChildren) { Set-DarkListViews $c }
    }
}
Set-DarkListViews $form

# Listas con el elemento elegido resaltado en naranja
function Set-NiceList($lb, [int]$itemH) {
    $lb.DrawMode = 'OwnerDrawFixed'; $lb.ItemHeight = $itemH
    $lb.Add_DrawItem({
        param($s, $e)
        $br = New-Object System.Drawing.SolidBrush $s.BackColor
        $e.Graphics.FillRectangle($br, $e.Bounds); $br.Dispose()
        if ($e.Index -lt 0) { return }
        $sel = (($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0)
        $fc = $s.ForeColor
        if ($sel) {
            $e.Graphics.SmoothingMode = 'AntiAlias'
            $path = [R6PBUI.Gfx]::Round((New-Object System.Drawing.RectangleF(($e.Bounds.X + 2), ($e.Bounds.Y + 2), ($e.Bounds.Width - 4), ($e.Bounds.Height - 4))), 6)
            $sb = New-Object System.Drawing.SolidBrush $Accent
            $e.Graphics.FillPath($sb, $path); $sb.Dispose(); $path.Dispose()
            $fc = [System.Drawing.Color]::Black
        }
        $r = New-Object System.Drawing.Rectangle(($e.Bounds.X + 10), $e.Bounds.Y, ($e.Bounds.Width - 14), $e.Bounds.Height)
        $flags = [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.Items[$e.Index], $s.Font, $r, $fc, $flags)
    })
}
$lbPros.BackColor = $CardBg
Set-NiceList $lbPros 32
Set-NiceList $lbLearned 22

# Ícono propio de la app
try {
    $ib = New-Object System.Drawing.Bitmap(64, 64)
    $ig = [System.Drawing.Graphics]::FromImage($ib)
    $ig.SmoothingMode = 'AntiAlias'; $ig.TextRenderingHint = 'AntiAliasGridFit'
    $ig.FillEllipse((New-Object System.Drawing.SolidBrush $Accent), 2, 2, 60, 60)
    $ig.DrawEllipse((New-Object System.Drawing.Pen($Bg, 3)), 8, 8, 48, 48)
    $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $ig.DrawString('R6', (New-Object System.Drawing.Font('Segoe UI', 20, [System.Drawing.FontStyle]::Bold)), (New-Object System.Drawing.SolidBrush $Bg), (New-Object System.Drawing.RectangleF(0, 1, 64, 64)), $sf)
    $ig.Dispose()
    $form.Icon = [System.Drawing.Icon]::FromHandle($ib.GetHicon())
    $script:LogoBmp = $ib
} catch {}

# Listas desplegables oscuras (Windows las pinta blancas aunque se les cambie el color)
function Set-DarkCombos($root) {
    foreach ($c in $root.Controls) {
        if ($c -is [System.Windows.Forms.ComboBox]) {
            $c.DrawMode = 'OwnerDrawFixed'
            $c.Add_DrawItem({
                param($s, $e)
                $sel = (($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0) -and (($e.State -band [System.Windows.Forms.DrawItemState]::ComboBoxEdit) -eq 0)
                $bgc = $Panel2; $fgc = $Text
                if ($sel) { $bgc = $Accent; $fgc = [System.Drawing.Color]::Black }
                if (-not $s.Enabled) { $fgc = $Muted }
                $br = New-Object System.Drawing.SolidBrush $bgc
                $e.Graphics.FillRectangle($br, $e.Bounds); $br.Dispose()
                if ($e.Index -ge 0) {
                    $flags = [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis
                    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.Items[$e.Index], $s.Font, $e.Bounds, $fgc, $flags)
                }
            })
        }
        if ($c.HasChildren) { Set-DarkCombos $c }
    }
}
Set-DarkCombos $form
foreach ($n in @($numOthers)) { $n.BackColor = $Panel2; $n.ForeColor = $Text; $n.BorderStyle = 'FixedSingle' }

# Escalado de Windows (125 %, 150 %...): agranda posiciones y tamaños igual que las letras para que nada se encime
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
$form.ResumeLayout($false)
$script:DpiScale = 1.0
try { $g = $form.CreateGraphics(); $script:DpiScale = $g.DpiX / 96.0; $g.Dispose() } catch {}
Fit-Tabs
$tabHost.Add_SizeChanged({ Fit-Tabs })
if ($script:DpiScale -gt 1.01) {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    if ($form.Height -gt $wa.Height -or $form.Width -gt $wa.Width) {
        $form.AutoScroll = $true
        $form.Size = New-Object System.Drawing.Size([math]::Min($form.Width, $wa.Width), [math]::Min($form.Height, $wa.Height))
    }
}

if ($TestMode) {
    # Prueba automática: construye toda la ventana y ejecuta cada pantalla sin mostrarla.
    $errs = @()
    $steps = [ordered]@{
        'Arranque'          = { Start-App }
        'Resolución'        = { Update-ResList }
        'Mouse'             = { $script:Mice = @(Get-MyMice); Update-MouseView }
        'Aprendido'         = { Update-LearnedList }
        'Salidas de audio'  = { Update-OutputList }
        'Audio'             = { Update-AudioView }
        'Spatial Audio'     = { $chkSp.Checked = $true; $btnSpSpk.PerformClick(); $tbSpImm.Value = 80; $btnSpHp.PerformClick(); $script:SpPresetBtns[0].PerformClick(); $tbGain.Value = 4; $tbBal.Value = -2; $txt = Get-R6AudioText (Get-AudioCfgFromUi); if ($txt -notmatch 'Preamp: 2.0 dB' -or $txt -notmatch 'Channel: R') { throw 'potencia o balance no salen en el archivo' }; $spVis.Refresh(); $w = Join-Path $env:TEMP 'r6pb-prueba.wav'; [R6PBUI.Snd]::Steps($w); if ((Get-Item $w).Length -lt 1000000) { throw 'el audio de pasos salió vacío' }; Remove-Item $w; $btnAudTips.PerformClick(); $tbGain.Value = 0; $tbBal.Value = 0 }
        'Monitor'           = { Initialize-MonitorTab $true; [void](Read-MonProfileUi); foreach ($i in 0..($cbProf.Items.Count - 1)) { $cbProf.SelectedIndex = $i }; $cbProf.SelectedIndex = 0; [void](Read-MonProfileUi); [void](ConvertTo-MonProfileFromSnapshot (Get-MonOriginal)); $cbProf.SelectedIndex = $cbProf.Items.Count - 1; [void](Get-RefreshInfo); [void](Get-MonSnapshot '*'); [void](Get-MonDiagnostic); Save-MonitorUi; [void](Save-MonLast '*'); [void](Compare-MonSnapshot (Get-MonLast)); $btnMonRevert.PerformClick(); $menuRevert.Close() }
        'Config. de audio'  = { [void](Get-AudioCfgFromUi); [void](Get-AudioCfg); [void](Get-DuckingOff) }
        'Pros'              = { foreach ($i in 0..($lbPros.Items.Count - 1)) { $lbPros.SelectedIndex = $i } }
        'Lanzador'          = { [void](Get-R6Launcher) }
        'Volumen'           = { [void](Get-SysVolume) }
        'Audífonos'         = { [void](Get-Headsets) }
        'Pestañas'          = { foreach ($i in 0..($tabs.TabPages.Count - 1)) { $tabs.SelectedIndex = $i } }
        'Guardar ajustes'   = { Save-AppSettings ([pscustomobject]@{ Pro = 0; Dpi = '800'; Adapt = $true; Profile = -1 }); [void](Get-AppSettings) }
    }
    foreach ($k in $steps.Keys) {
        try { & $steps[$k]; Write-Host "OK  $k" } catch { $errs += "$k -> $($_.Exception.Message)"; Write-Host "ERROR  $k -> $($_.Exception.Message)" }
    }
    Write-Host "Pestañas creadas: $($tabs.TabPages.Count) ($((@($tabs.TabPages | ForEach-Object { $_.Text })) -join ' | '))"
    if ($env:R6PB_SHOTS) {
        try {
            New-Item -ItemType Directory -Path $env:R6PB_SHOTS -Force | Out-Null
            $form.StartPosition = 'Manual'; $form.Location = New-Object System.Drawing.Point(0, 0)
            $form.TopMost = $true
            $form.Show()
            [R6PBUI.Gfx]::DarkTitle($form); [R6PBUI.Gfx]::DarkTree($form)
            for ($i = 0; $i -lt $tabs.TabPages.Count; $i++) {
                $tabs.SelectedIndex = $i
                for ($k = 0; $k -lt 15; $k++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 40 }
                $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
                $okShot = $false
                try {
                    $gs = [System.Drawing.Graphics]::FromImage($bmp)
                    $gs.CopyFromScreen($form.Location, [System.Drawing.Point]::Empty, $form.Size); $gs.Dispose()
                    $px = $bmp.GetPixel([int]($form.Width / 2), 20)
                    $okShot = ($px.R + $px.G + $px.B) -gt 0
                } catch {}
                if (-not $okShot) { $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height))) }
                $bmp.Save((Join-Path $env:R6PB_SHOTS ('pestana{0}.png' -f ($i + 1))), [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose()
            }
            $form.Hide()
            Write-Host "Capturas guardadas en $env:R6PB_SHOTS"
        } catch { $errs += "Capturas -> $($_.Exception.Message)"; Write-Host "ERROR  Capturas -> $($_.Exception.Message)" }
    }
    $form.Dispose()
    if ($errs.Count -gt 0) { exit 1 }
    Write-Host 'PRUEBA DE LA VENTANA: OK'
    exit 0
}
[void]$form.ShowDialog()
