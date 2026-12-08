# Save a picture of the Connect IQ simulator's watch (case and screen) as a PNG.
#   powershell -File capture-window.ps1 -OutFile C:\path\shot.png [-ProcessName simulator]
# Uses PrintWindow, so the window does not need to be in front. The title bar, menu
# and status bar are cut off and the white space around the watch is trimmed.
param(
    [Parameter(Mandatory = $true)][string]$OutFile,
    [string]$ProcessName = "simulator",
    [int]$Margin = 12
)

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);

    // Smallest rectangle inside 'area' that holds every pixel that is not near-white.
    public static Rectangle Content(Bitmap bmp, Rectangle area) {
        BitmapData d = bmp.LockBits(area, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        int[] px = new int[area.Width * area.Height];
        try {
            for (int y = 0; y < area.Height; y++)
                Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * area.Width, area.Width);
        } finally { bmp.UnlockBits(d); }
        int x0 = area.Width, y0 = area.Height, x1 = -1, y1 = -1;
        for (int y = 0; y < area.Height; y++)
            for (int x = 0; x < area.Width; x++) {
                int c = px[y * area.Width + x];
                if (((c >> 16) & 255) < 245 || ((c >> 8) & 255) < 245 || (c & 255) < 245) {
                    if (x < x0) x0 = x; if (x > x1) x1 = x;
                    if (y < y0) y0 = y; if (y > y1) y1 = y;
                }
            }
        if (x1 < 0) return area;
        return new Rectangle(area.X + x0, area.Y + y0, x1 - x0 + 1, y1 - y0 + 1);
    }
}
"@
[void][Win]::SetProcessDPIAware()

$proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $proc) { Write-Error "No window found for process '$ProcessName'"; exit 1 }
$h = $proc.MainWindowHandle

# 4 = show without taking the keyboard focus
if ([Win]::IsIconic($h)) { [void][Win]::ShowWindow($h, 4); Start-Sleep -Milliseconds 800 }

$win = New-Object Win+RECT
[void][Win]::GetWindowRect($h, [ref]$win)
$w = $win.Right - $win.Left; $ht = $win.Bottom - $win.Top
if ($w -le 0 -or $ht -le 0) { Write-Error "Window has no size"; exit 1 }

$bmp = New-Object System.Drawing.Bitmap $w, $ht
$g = [System.Drawing.Graphics]::FromImage($bmp)
$hdc = $g.GetHdc()
$ok = [Win]::PrintWindow($h, $hdc, 2)   # 2 = include content drawn by the graphics card
$g.ReleaseHdc($hdc); $g.Dispose()
if (-not $ok) { Write-Error "PrintWindow failed"; exit 1 }

# The drawing area: the client area (no title bar or menu) minus the status bar.
$client = New-Object Win+RECT
[void][Win]::GetClientRect($h, [ref]$client)
$origin = New-Object Win+POINT
[void][Win]::ClientToScreen($h, [ref]$origin)
$left = $origin.X - $win.Left; $top = $origin.Y - $win.Top
$bottom = $top + $client.Bottom
$status = [Win]::FindWindowEx($h, [IntPtr]::Zero, "msctls_statusbar32", $null)
if ($status -ne [IntPtr]::Zero) {
    $sr = New-Object Win+RECT
    [void][Win]::GetWindowRect($status, [ref]$sr)
    $bottom = [Math]::Min($bottom, $sr.Top - $win.Top)
}
$area = New-Object System.Drawing.Rectangle $left, $top, $client.Right, ($bottom - $top)
$area.Intersect((New-Object System.Drawing.Rectangle 0, 0, $w, $ht))

# Step inside the thin frame the simulator draws around its drawing area.
$area.Inflate(-4, -4)

$box = [Win]::Content($bmp, $area)
$box.Inflate($Margin, $Margin)
$box.Intersect($area)

$out = $bmp.Clone($box, $bmp.PixelFormat)
$out.Save($OutFile, [System.Drawing.Imaging.ImageFormat]::Png)
$out.Dispose(); $bmp.Dispose()
Write-Output ("{0} x {1}" -f $box.Width, $box.Height)
