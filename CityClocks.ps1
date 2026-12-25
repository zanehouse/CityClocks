# City Clocks: a small desktop panel. Right-click it for options. Drag it to move.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Device

# Small Windows calls used below
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Desk {
    [StructLayout(LayoutKind.Sequential)] struct POWER { public byte Line, Flag, Percent, Saver; public int Left, Full; }
    [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out POWER p);
    // Battery percent (-1 if unknown), plus 1000 when plugged in
    public static int Battery() {
        POWER p;
        if (!GetSystemPowerStatus(out p) || p.Percent > 100) return -1;
        return p.Percent + (p.Line == 1 ? 1000 : 0);
    }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int index);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int index, int value);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern IntPtr SetPtr64(IntPtr h, int index, IntPtr value);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);

    [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int command);
    // Make sure no PowerShell console is left on screen or on the taskbar
    public static void HideConsole() {
        IntPtr c = GetConsoleWindow();
        if (c != IntPtr.Zero) ShowWindow(c, 0);
    }
    // Ask an older copy of this panel to close
    public static void CloseOld() {
        IntPtr h = FindWindow(null, "City Clocks");
        if (h != IntPtr.Zero) PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero);
    }
    // Part of the desktop: not in Alt+Tab or Task View, owned by the desktop, behind other windows
    public static void Pin(IntPtr h) {
        SetWindowLong(h, -20, (GetWindowLong(h, -20) | 0x80) & ~0x40000);
        IntPtr desktop = FindWindow("Progman", null);
        if (IntPtr.Size == 8) SetPtr64(h, -8, desktop);
        else SetWindowLong(h, -8, desktop.ToInt32());
        Sink(h);
    }
    // Rewrite any attempt to raise the panel so it stays on the bottom layer
    public static void KeepLow(IntPtr windowPos) {
        Marshal.WriteIntPtr(windowPos, IntPtr.Size, new IntPtr(1));
        int flagsAt = IntPtr.Size * 2 + 16;
        Marshal.WriteInt32(windowPos, flagsAt, Marshal.ReadInt32(windowPos, flagsAt) & ~0x4);
    }
    public static void Sink(IntPtr h) { SetWindowPos(h, new IntPtr(1), 0, 0, 0, 0, 0x0013); }
    // True if any sample point of the panel is actually on screen and not covered
    public static bool IsSeen(IntPtr h) {
        RECT r;
        if (!GetWindowRect(h, out r)) return true;
        for (int i = 1; i <= 3; i++)
            for (int j = 1; j <= 5; j++) {
                POINT p;
                p.X = r.Left + (r.Right - r.Left) * i / 4;
                p.Y = r.Top + (r.Bottom - r.Top) * j / 6;
                if (WindowFromPoint(p) == h) return true;
            }
        return false;
    }
}
'@

[Desk]::HideConsole()

# Only one copy at a time. A new start replaces the old one.
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'CityClocksWidget', [ref]$created)
if (-not $created) {
    [Desk]::CloseOld()
    try { if (-not $mutex.WaitOne(4000)) { exit } } catch [System.Threading.AbandonedMutexException] { }
}

# Software rendering keeps memory low for something this simple
[Windows.Media.RenderOptions]::ProcessRenderMode = [Windows.Interop.RenderMode]::SoftwareOnly

# ---- EDIT THESE ----
$cities = @(
    @('LAX', 'Pacific Standard Time'),
    @('NYC', 'Eastern Standard Time'),
    @('LDN', 'GMT Standard Time'),
    @('DXB', 'Arabian Standard Time'),
    @('TYO', 'Tokyo Standard Time'),
    @('SYD', 'AUS Eastern Standard Time')
)
# Used only if Windows cannot tell us where the laptop is
$fallbackPlace = 'LOS ANGELES, CALIFORNIA'
$fallbackLatitude = 34.05
$fallbackLongitude = -118.24
# Shortcuts live in shortcuts.txt next to this script. These are written there on the first run.
$defaultShortcuts = @(
    '# One shortcut per line:  NAME = what to open',
    '# A target can be a website, a program, a file, a folder or a .lnk shortcut.',
    '# %DESKTOP% and Windows variables like %ProgramFiles% work.',
    '# Restart City Clocks after you save.',
    'BROWSER = https://www.google.com',
    'TERMINAL = cmd.exe',
    'CODE = %DESKTOP%\Visual Studio Code.lnk',
    'SPOTIFY = %DESKTOP%\Spotify.lnk',
    'DISCORD = %DESKTOP%\Discord.lnk'
)
$shortcutFile = Join-Path $PSScriptRoot 'shortcuts.txt'
if (-not (Test-Path -LiteralPath $shortcutFile)) {
    try { Set-Content -LiteralPath $shortcutFile -Value $defaultShortcuts -Encoding ASCII } catch { }
}
# --------------------

# Letter shapes from TeX Gyre Schola (a free Century Schoolbook style serif)
$glyphs = New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)
$glyphs['0'] = @(556, 'M514 -339C514 -542 424 -704 284 -704C144 -704 42 -551 42 -342C42 -136 141 15 276 15C416 15 514 -131 514 -339ZM402 -357C402 -217 395 -151 375 -107C352 -58 316 -28 278 -28C245 -28 213 -50 189 -90C161 -137 153 -200 153 -363C153 -479 160 -538 180 -581C203 -632 239 -661 277 -661C310 -661 342 -639 366 -599C393 -553 402 -494 402 -357Z')
$glyphs['1'] = @(556, 'M496 0V-47H441C388 -47 366 -51 358 -61C351 -68 351 -68 351 -123V-536C351 -585 353 -633 358 -704H322C288 -663 196 -630 104 -630V-587H192C250 -587 254 -583 254 -524V-94C254 -52 245 -47 165 -47H100V0Z')
$glyphs['2'] = @(556, 'M505 -216H461L451 -165C438 -101 430 -94 368 -94H144C213 -166 236 -187 300 -237C390 -307 431 -342 453 -372C485 -415 501 -461 501 -509C501 -622 406 -704 276 -704C149 -704 51 -622 51 -516C51 -453 83 -410 131 -410C168 -410 193 -435 193 -471C193 -496 179 -519 157 -528C120 -544 118 -545 118 -558C118 -609 181 -661 256 -661C338 -661 388 -610 388 -526C388 -452 353 -385 270 -297L133 -151C97 -109 79 -86 35 -28V0H486Z')
$glyphs['3'] = @(556, 'M498 -188C498 -282 449 -339 346 -368C430 -398 479 -450 479 -532C479 -636 399 -704 275 -704C158 -704 69 -635 69 -544C69 -503 97 -474 135 -474C170 -474 194 -498 194 -534C194 -555 186 -569 163 -585C153 -592 150 -597 150 -603C150 -631 209 -661 265 -661C337 -661 375 -616 375 -531C375 -438 337 -389 265 -389C251 -389 220 -392 203 -392C182 -392 171 -383 171 -365C171 -348 182 -340 202 -340C261 -340 265 -342 273 -342C347 -342 387 -289 387 -190C387 -87 336 -28 247 -28C184 -28 116 -62 116 -93C116 -102 118 -103 138 -115C166 -131 177 -149 177 -174C177 -210 150 -237 113 -237C71 -237 42 -201 42 -149C42 -52 131 15 259 15C403 15 498 -65 498 -188Z')
$glyphs['4'] = @(556, 'M527 -175V-231H406V-504C406 -629 406 -629 411 -704H368L28 -231V-175H309V-94C309 -52 310 -47 229 -47H208V0H500V-47H486C405 -47 406 -52 406 -94V-175ZM309 -231H89L309 -534Z')
$glyphs['5'] = @(556, 'M502 -224C502 -360 411 -451 276 -451C234 -451 202 -444 147 -421L164 -591C218 -578 246 -574 285 -574C370 -574 432 -604 465 -659C476 -678 480 -687 480 -695C480 -701 477 -704 472 -704C469 -704 464 -703 459 -700C410 -679 383 -674 326 -674C262 -674 225 -679 120 -704C116 -620 107 -513 93 -389C72 -367 65 -354 65 -338C65 -318 78 -304 97 -304C122 -304 138 -325 142 -365C177 -390 210 -401 250 -401C339 -401 393 -332 393 -218C393 -99 351 -28 244 -28C184 -28 122 -59 122 -90C122 -97 128 -105 140 -112C171 -131 180 -144 180 -171C180 -206 153 -233 117 -233C77 -233 45 -196 45 -149C45 -60 123 15 246 15C403 15 502 -77 502 -224Z')
$glyphs['6'] = @(556, 'M516 -224C516 -342 431 -430 318 -430C250 -430 200 -403 153 -340C163 -465 168 -497 190 -549C219 -620 271 -661 335 -661C370 -661 391 -650 391 -632C391 -628 390 -625 386 -618C376 -599 371 -585 371 -571C371 -537 397 -512 432 -512C470 -512 498 -542 498 -584C498 -653 428 -704 334 -704C147 -704 42 -513 42 -308C42 -113 138 15 286 15C419 15 516 -95 516 -224ZM407 -217C407 -102 361 -28 288 -28C217 -28 160 -104 160 -203C160 -306 210 -369 291 -369C363 -369 407 -312 407 -217Z')
$glyphs['7'] = @(556, 'M508 -671V-700C446 -695 413 -694 352 -694C267 -694 199 -697 90 -704L59 -462L103 -455L121 -534C136 -600 143 -610 172 -610C232 -610 319 -603 365 -603L427 -604L359 -467C285 -317 275 -301 251 -240C221 -165 204 -102 204 -60C204 -15 228 14 267 14C316 14 333 -19 333 -105C333 -118 332 -131 332 -143C332 -263 357 -341 453 -553L498 -647C499 -649 502 -658 508 -671Z')
$glyphs['8'] = @(556, 'M513 -201C513 -288 471 -346 374 -390C449 -431 484 -480 484 -545C484 -637 400 -704 285 -704C163 -704 74 -623 74 -513C74 -440 106 -387 187 -344C84 -304 41 -251 41 -168C41 -59 128 15 267 15C421 15 513 -75 513 -201ZM410 -539C410 -487 390 -453 333 -405L267 -429C186 -458 151 -497 151 -555C151 -618 203 -661 282 -661C359 -661 410 -612 410 -539ZM433 -159C433 -79 370 -28 272 -28C179 -28 124 -80 124 -168C124 -243 155 -288 233 -324L325 -291C401 -264 433 -225 433 -159Z')
$glyphs['9'] = @(556, 'M513 -374C513 -575 417 -704 268 -704C140 -704 39 -598 39 -463C39 -344 123 -256 237 -256C308 -256 350 -279 404 -347C391 -226 386 -196 368 -145C342 -71 287 -28 220 -28C187 -28 164 -38 164 -53C164 -57 166 -62 170 -70C182 -94 184 -100 184 -114C184 -147 158 -173 125 -173C87 -173 57 -141 57 -101C57 -35 127 15 219 15C409 15 513 -167 513 -374ZM395 -475C395 -370 340 -316 267 -316C191 -316 148 -375 148 -481C148 -591 196 -661 272 -661C346 -661 395 -587 395 -475Z')
$glyphs[':'] = @(278, 'M211 -49C211 -83 183 -111 149 -111C114 -111 86 -83 86 -49C86 -14 114 14 148 14C183 14 211 -14 211 -49ZM211 -411C211 -445 183 -473 149 -473C114 -473 86 -445 86 -411C86 -376 114 -348 148 -348C183 -348 211 -376 211 -411Z')
$glyphs['%'] = @(833, 'M650 -722H604C564 -668 506 -639 442 -639C417 -639 399 -644 369 -661C343 -695 318 -708 278 -708C162 -708 45 -563 45 -445C45 -373 99 -321 173 -321C285 -321 390 -455 390 -582C390 -591 389 -599 387 -614C412 -605 429 -602 450 -602C484 -602 509 -609 546 -631L186 0H236ZM353 -587C353 -477 268 -359 188 -359C155 -359 132 -383 132 -418C132 -455 147 -494 194 -576C232 -643 245 -655 286 -669C304 -648 319 -638 347 -628C352 -612 353 -602 353 -587ZM792 -282C792 -351 743 -401 675 -401C557 -401 445 -257 445 -136C445 -66 500 -15 575 -15C699 -15 792 -174 792 -282ZM754 -280C754 -171 666 -54 586 -54C555 -54 530 -79 530 -111C530 -151 551 -202 604 -288C635 -339 661 -361 692 -361C726 -361 754 -325 754 -280Z')
$glyphs['+'] = @(606, 'M566 -210V-290H343V-513H263V-290H40V-210H263V13H343V-210Z')
$glyphs['-'] = @(333, 'M291 -195V-278H42V-195Z')
$glyphs['.'] = @(278, 'M199 -49C199 -83 171 -111 137 -111C102 -111 74 -83 74 -49C74 -14 102 14 136 14C171 14 199 -14 199 -49Z')
$glyphs[','] = @(278, 'M218 -9C218 -69 185 -108 136 -108C99 -108 71 -82 71 -48C71 -12 98 11 139 11C143 11 153 11 155 10H158C163 10 165 13 165 19C165 61 131 108 64 155L87 183C176 122 218 61 218 -9Z')
$glyphs[''''] = @(204, 'M145 -693C145 -718 127 -736 102 -736C78 -736 59 -718 59 -694C59 -688 59 -683 60 -677L91 -498H113L144 -677C145 -682 145 -687 145 -693Z')
$glyphs[' '] = @(278, '')
$glyphs['A'] = @(722, 'M731 0V-47H712C662 -47 656 -55 633 -111L378 -736H336L106 -153C70 -62 56 -47 6 -47H-8V0H257V-47H237C183 -47 156 -66 156 -104C156 -116 159 -130 165 -146L198 -234H463L517 -100C523 -85 525 -78 525 -73C525 -57 500 -47 463 -47H421V0ZM442 -288H218L329 -572Z')
$glyphs['B'] = @(722, 'M670 -196C670 -295 606 -353 470 -377C580 -400 632 -464 632 -546C632 -662 540 -722 389 -722H30V-675H48C129 -675 138 -670 138 -628V-94C138 -52 129 -47 48 -47H30V0H393C566 0 670 -74 670 -196ZM516 -533C516 -435 467 -397 339 -397H250V-625C250 -664 264 -675 316 -675H356C474 -675 516 -627 516 -533ZM547 -199C547 -81 488 -47 350 -47H308C257 -47 250 -55 250 -110V-350H338C493 -350 547 -309 547 -199Z')
$glyphs['C'] = @(722, 'M668 -247 621 -255C592 -100 513 -32 395 -32C247 -32 177 -135 177 -350C177 -568 244 -690 383 -690C453 -690 515 -653 553 -589C572 -556 587 -517 610 -440H654V-729H601L561 -670C490 -722 451 -737 384 -737C200 -737 45 -563 45 -354C45 -139 186 15 383 15C543 15 645 -79 668 -247Z')
$glyphs['D'] = @(778, 'M732 -365C732 -500 682 -611 590 -671C535 -706 461 -722 347 -722H29V-675H48C128 -675 137 -670 137 -628V-94C137 -52 128 -47 48 -47H29V0H365C611 0 732 -131 732 -365ZM600 -361C600 -137 535 -47 374 -47H306C256 -47 249 -53 249 -102V-619C249 -668 256 -675 306 -675H358C529 -675 600 -582 600 -361Z')
$glyphs['E'] = @(722, 'M663 -267H619C588 -102 543 -47 387 -47H321C270 -47 249 -53 249 -95V-350H269C393 -350 410 -300 413 -206H460V-534H413C408 -436 368 -397 273 -397H249V-625C249 -668 258 -675 312 -675H364C530 -675 572 -641 601 -466H644V-722H29V-675H47C128 -675 137 -670 137 -628V-94C137 -52 128 -47 47 -47H29V0H643Z')
$glyphs['F'] = @(667, 'M638 -466V-722H29V-675H47C128 -675 137 -670 137 -628V-94C137 -52 128 -47 47 -47H29V0H372V-47H339C258 -47 249 -52 249 -94V-350H269C393 -350 410 -301 413 -206H460V-534H413C408 -436 368 -397 273 -397H249V-625C249 -668 258 -675 312 -675H358C523 -675 566 -637 594 -466Z')
$glyphs['G'] = @(778, 'M772 -282V-329H454V-282H473C557 -282 564 -277 564 -222C564 -100 500 -32 390 -32C250 -32 174 -141 174 -348C174 -571 248 -690 387 -690C501 -690 580 -608 621 -448H664V-729H612L573 -668C508 -720 464 -737 391 -737C182 -737 42 -548 42 -348C42 -133 191 15 380 15C464 15 523 -11 588 -76L625 14H667V-206C667 -260 667 -261 673 -268C682 -278 703 -282 757 -282Z')
$glyphs['H'] = @(833, 'M804 0V-47H786C705 -47 696 -52 696 -94V-628C696 -670 705 -675 786 -675H804V-722H480V-675H494C575 -675 584 -670 584 -628V-401H249V-628C249 -670 258 -675 339 -675H358V-722H29V-675H47C128 -675 137 -670 137 -628V-94C137 -52 128 -47 47 -47H29V0H358V-47H339C258 -47 249 -52 249 -94V-347H584V-94C584 -52 575 -47 494 -47H476V0Z')
$glyphs['I'] = @(407, 'M369 0V-47H349C269 -47 260 -52 260 -94V-628C260 -670 269 -675 349 -675H369V-722H38V-675H58C139 -675 148 -670 148 -628V-94C148 -52 139 -47 58 -47H38V0Z')
$glyphs['J'] = @(556, 'M537 -675V-722H209V-675H228C308 -675 317 -670 317 -628V-277C317 -189 314 -149 304 -119C285 -62 244 -32 186 -32C120 -32 65 -76 65 -122C65 -131 70 -138 77 -138H80C97 -134 106 -133 117 -133C153 -133 180 -164 180 -205C180 -247 149 -277 105 -277C47 -277 5 -226 5 -155C5 -59 75 15 204 15C355 15 428 -48 428 -268V-628C428 -670 437 -675 518 -675Z')
$glyphs['K'] = @(778, 'M803 0V-47H784C727 -47 715 -54 686 -97L444 -446L593 -595C641 -646 702 -675 762 -675V-722H454V-675H479C525 -675 544 -666 544 -645C544 -631 524 -602 495 -573L250 -327V-628C250 -670 259 -675 340 -675H359V-722H30V-675H48C129 -675 138 -670 138 -628V-94C138 -52 129 -47 48 -47H30V0H359V-47H340C259 -47 250 -52 250 -94V-250L366 -367L540 -112C556 -88 560 -80 560 -70C560 -54 541 -47 492 -47H461V0Z')
$glyphs['L'] = @(667, 'M646 -274H602C579 -119 536 -47 369 -47H327C276 -47 255 -53 255 -95V-628C255 -670 264 -675 345 -675H363V-722H35V-675H53C134 -675 143 -670 143 -628V-94C143 -52 134 -47 53 -47H35V0H625Z')
$glyphs['M'] = @(944, 'M913 0V-47H895C814 -47 805 -51 805 -94V-628C805 -670 814 -675 895 -675H913V-722H662L479 -189L287 -722H29V-675H48C129 -675 138 -670 138 -628V-216C138 -80 118 -51 22 -47V0H307V-47C212 -51 192 -80 192 -216V-658L430 0H470L693 -658V-94C693 -51 684 -47 603 -47H585V0Z')
$glyphs['N'] = @(815, 'M794 -675V-722H509V-675C604 -671 624 -642 624 -505V-191L225 -722H19V-675H44C95 -675 118 -667 136 -642V-217C136 -80 116 -51 20 -47V0H305V-47C210 -51 190 -80 190 -217V-588L636 14H678V-505C678 -642 698 -671 794 -675Z')
$glyphs['O'] = @(778, 'M733 -361C733 -573 585 -737 393 -737C185 -737 45 -564 45 -360C45 -147 194 15 389 15C585 15 733 -147 733 -361ZM601 -361C601 -133 527 -32 389 -32C250 -32 177 -133 177 -363C177 -589 250 -690 392 -690C524 -690 601 -591 601 -361Z')
$glyphs['P'] = @(667, 'M649 -524C649 -648 562 -722 378 -722H28V-675H46C127 -675 136 -670 136 -628V-94C136 -52 127 -47 46 -47H28V0H364V-47H338C257 -47 248 -52 248 -94V-321H361C451 -321 498 -328 538 -347C609 -381 649 -445 649 -524ZM526 -520C526 -417 475 -368 369 -368H248V-624C248 -670 254 -675 309 -675H373C477 -675 526 -626 526 -520Z')
$glyphs['Q'] = @(778, 'M748 20H703C698 84 688 108 663 108C634 108 610 66 576 -43C680 -129 734 -241 734 -369C734 -574 581 -737 388 -737C190 -737 45 -556 45 -360C45 -151 200 15 395 15C429 15 451 11 484 0C488 120 538 189 620 189C701 189 748 125 748 20ZM602 -363C602 -246 588 -181 550 -119C524 -213 463 -265 379 -265C295 -265 235 -209 235 -129C235 -126 235 -119 236 -111C196 -164 177 -244 177 -360C177 -546 232 -690 390 -690C539 -690 602 -575 602 -363ZM480 -54C449 -38 425 -32 386 -32C320 -32 281 -64 281 -119C281 -178 319 -218 374 -218C442 -218 480 -162 480 -64Z')
$glyphs['R'] = @(722, 'M713 -160H671C667 -91 655 -61 628 -61C603 -61 595 -78 578 -147L562 -210C539 -302 502 -344 423 -364C567 -384 636 -442 636 -543C636 -657 540 -722 372 -722H26V-675H44C125 -675 134 -670 134 -628V-94C134 -52 125 -47 44 -47H26V0H354V-47H336C255 -47 246 -52 246 -94V-350H304C393 -350 444 -314 456 -195L461 -144C472 -31 511 15 589 15C671 15 710 -40 713 -160ZM513 -542C513 -436 456 -397 356 -397H246V-642C246 -672 251 -675 315 -675H369C468 -675 513 -633 513 -542Z')
$glyphs['S'] = @(630, 'M590 -205C590 -267 569 -320 530 -358C503 -384 464 -401 384 -421L277 -448C188 -471 146 -510 146 -571C146 -641 203 -689 288 -689C358 -689 415 -659 455 -602C484 -561 502 -519 515 -468H558L546 -728H509L469 -668C422 -713 358 -737 287 -737C156 -737 68 -653 68 -528C68 -419 122 -365 269 -327L364 -303C438 -284 445 -282 466 -266C496 -243 512 -210 512 -171C512 -131 497 -98 467 -71C434 -42 401 -31 346 -31C272 -31 219 -54 172 -106C130 -153 109 -200 94 -277H51L55 8H94L139 -60C206 -5 262 15 349 15C496 15 590 -71 590 -205Z')
$glyphs['T'] = @(667, 'M648 -444 633 -722H34L19 -444H62C69 -494 78 -532 89 -564C115 -637 163 -675 231 -675C264 -675 278 -664 278 -639V-94C278 -52 269 -47 188 -47H162V0H505V-47H479C399 -47 390 -52 390 -94V-639C390 -664 404 -675 437 -675C498 -675 547 -641 572 -581C587 -544 597 -501 605 -444Z')
$glyphs['U'] = @(815, 'M799 -675V-722H514V-675C609 -671 629 -642 629 -505V-284C629 -141 582 -39 427 -39C279 -39 235 -121 235 -264V-628C235 -670 244 -675 325 -675H344V-722H17V-675H34C114 -675 123 -670 123 -628V-201C123 -49 236 15 400 15C580 15 683 -67 683 -278V-505C683 -642 703 -671 799 -675Z')
$glyphs['V'] = @(722, 'M731 -675V-722H460V-675H479C530 -675 560 -655 560 -623C560 -609 555 -586 548 -567L393 -155L210 -620C205 -632 202 -644 202 -650C202 -668 219 -675 264 -675H304V-722H-8V-675H12C56 -675 70 -665 89 -619L342 15H382L612 -577C642 -655 656 -675 713 -675Z')
$glyphs['W'] = @(981, 'M976 -675V-722H731V-675H749C807 -675 825 -658 825 -623C825 -613 823 -599 819 -588L699 -182L561 -620C555 -639 554 -641 554 -648C554 -665 556 -675 626 -675H642V-722H353V-675H376C417 -675 431 -668 439 -644L465 -566L349 -182L205 -630C202 -639 200 -650 200 -655C200 -670 211 -675 243 -675H288V-722H6V-675H25C67 -675 73 -671 85 -636L301 15H344L492 -482L654 15H695L871 -572C894 -653 907 -675 962 -675Z')
$glyphs['X'] = @(704, 'M716 0V-47H702C638 -47 633 -50 599 -99L389 -400L522 -581C577 -656 606 -675 659 -675H675V-722H400V-675H424C472 -675 483 -663 483 -636C483 -625 480 -618 469 -602L361 -445L228 -637C221 -647 217 -657 217 -662C217 -672 227 -675 265 -675H303V-722H-6V-675H11C60 -675 72 -670 95 -637L292 -352L130 -127C90 -72 61 -46 9 -47H-5V0H279V-47H254C214 -47 189 -65 189 -95C189 -108 195 -124 205 -139L321 -307L470 -96C478 -84 483 -73 483 -65C483 -50 479 -47 416 -47H388V0Z')
$glyphs['Y'] = @(704, 'M713 -675V-722H429V-675H452C507 -675 530 -662 530 -630C530 -615 524 -598 513 -578L389 -357L221 -628C213 -640 210 -649 210 -656C210 -669 222 -675 249 -675H308V-722H-13V-675H9C52 -675 67 -666 90 -629L306 -287V-94C306 -52 297 -47 216 -47H190V0H533V-47H507C426 -47 418 -51 418 -94V-299L567 -568C614 -654 638 -675 697 -675Z')
$glyphs['Z'] = @(611, 'M575 -278H528C514 -185 497 -135 468 -99C443 -66 389 -47 324 -47H158L569 -686V-722H73L53 -469H98C130 -636 169 -675 303 -675H433L24 -36V0H557Z')
$glyphs[[string][char]176] = @(400, 'M350 -533C350 -619 286 -686 203 -686C118 -686 50 -619 50 -534C50 -448 116 -380 200 -380C284 -380 350 -447 350 -533ZM293 -533C293 -479 252 -437 200 -437C149 -437 106 -480 106 -533C106 -586 148 -629 202 -629C252 -629 293 -586 293 -533Z')

$conv = New-Object Windows.Media.BrushConverter
function Brush($hex) { $b = $conv.ConvertFromString($hex); $b.Freeze(); $b }

$parsed = New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)

function Get-Width($text, $cap) {
    $w = 0
    foreach ($ch in $text.ToCharArray()) { $w += $glyphs["$ch"][0] }
    $w * $cap / 722
}

# $cap is the height of a capital letter in pixels. The baseline sits at y = 0.
function Get-Shape($text, $cap) {
    $group = New-Object Windows.Media.GeometryGroup
    $group.FillRule = 'Nonzero'
    $x = 0
    foreach ($ch in $text.ToCharArray()) {
        $g = $glyphs["$ch"]
        if ($g[1]) {
            $key = [string]$ch
            if (-not $parsed.ContainsKey($key)) { $parsed[$key] = [Windows.Media.Geometry]::Parse('F1 ' + $g[1]) }
            $shape = $parsed[$key].Clone()
            $shape.Transform = New-Object Windows.Media.TranslateTransform($x, 0)
            [void]$group.Children.Add($shape)
        }
        $x += $g[0]
    }
    $group.Transform = New-Object Windows.Media.ScaleTransform(($cap / 722), ($cap / 722))
    $group.Freeze()
    $group
}

$window = New-Object Windows.Window
$window.Title = 'City Clocks'
$window.WindowStyle = 'None'
$window.AllowsTransparency = $true
# Nearly invisible, so the whole panel can still be dragged and right-clicked
$window.Background = Brush '#01000000'
$window.ResizeMode = 'NoResize'
$window.ShowInTaskbar = $false
$window.ShowActivated = $false
$window.Width = 300
$window.Height = 568
$canvas = New-Object Windows.Controls.Canvas
# Faded until the mouse is over it
$canvas.Opacity = 0
$window.Add_ContentRendered({ Tween $canvas ([Windows.UIElement]::OpacityProperty) 0.58 900 })
$window.Add_MouseEnter({ Tween $canvas ([Windows.UIElement]::OpacityProperty) 0.92 260 })
$window.Add_MouseLeave({ Tween $canvas ([Windows.UIElement]::OpacityProperty) 0.58 420 })
$window.Content = $canvas

# Smooth easing for anything that changes. 30 frames a second is plenty and stays light.
function New-Ease($animation, $ms) {
    $animation.Duration = New-Object Windows.Duration([TimeSpan]::FromMilliseconds($ms))
    $ease = New-Object Windows.Media.Animation.CubicEase
    $ease.EasingMode = 'EaseOut'
    $animation.EasingFunction = $ease
    [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($animation, 30)
}
function Tween($target, $property, [double]$to, $ms = 450) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.To = $to
    New-Ease $a $ms
    $target.BeginAnimation($property, $a)
}
function Show-Softly($element, $ms = 500) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.From = 0; $a.To = 1
    New-Ease $a $ms
    $element.BeginAnimation([Windows.UIElement]::OpacityProperty, $a)
}
function Tween-Color($brush, $hex) {
    $a = New-Object Windows.Media.Animation.ColorAnimation
    $a.To = [Windows.Media.ColorConverter]::ConvertFromString($hex)
    New-Ease $a 220
    $brush.BeginAnimation([Windows.Media.SolidColorBrush]::ColorProperty, $a)
}

function Put($element, $x, $y) {
    [Windows.Controls.Canvas]::SetLeft($element, $x)
    [Windows.Controls.Canvas]::SetTop($element, $y)
    [void]$canvas.Children.Add($element)
}
# align: 0 = x is the left edge, 0.5 = center, 1 = right edge
function Add-Label($text, $cap, $color, $x, $y, $align = 0) {
    $p = New-Object Windows.Shapes.Path
    $p.Fill = Brush $color
    $p.Data = Get-Shape $text $cap
    Put $p ($x - (Get-Width $text $cap) * $align) $y
    $p
}
function Add-Line($x1, $y1, $x2, $y2, $color, $width) {
    $l = New-Object Windows.Shapes.Line
    $l.X1 = $x1; $l.Y1 = $y1; $l.X2 = $x2; $l.Y2 = $y2
    $l.Stroke = Brush $color
    $l.StrokeThickness = $width
    [void]$canvas.Children.Add($l)
    $l
}

$cx = 170

# ---- Weather: high and low sidebar, now, next five hours, UV ----
$dg = [string][char]176
function Set-Label($path, $text, $cap, $x, $align) {
    if ($path.Tag -ne "$text|$cap") {
        $path.Tag = "$text|$cap"
        $path.Data = Get-Shape $text $cap
        Show-Softly $path
    }
    [Windows.Controls.Canvas]::SetLeft($path, $x - (Get-Width $text $cap) * $align)
}
function New-Fade($from, $to, $x1, $y1, $x2, $y2) {
    $f = New-Object Windows.Media.LinearGradientBrush
    $f.StartPoint = New-Object Windows.Point($x1, $y1)
    $f.EndPoint = New-Object Windows.Point($x2, $y2)
    foreach ($pair in @(@($from, 0), @($to, 1))) {
        $color = [Windows.Media.ColorConverter]::ConvertFromString($pair[0])
        [void]$f.GradientStops.Add((New-Object Windows.Media.GradientStop($color, $pair[1])))
    }
    $f
}
function Add-Bar($x, $y, $w, $h, $fill) {
    $r = New-Object Windows.Shapes.Rectangle
    $r.Width = $w; $r.Height = $h; $r.Fill = $fill
    Put $r $x $y
}

# Sidebar: red at the high, blue at the low, with a small mark for right now
Add-Bar 29 22 1.5 142 (New-Fade '#FF8E4C46' '#FF46618A' 0 0 0 1)
$nowMark = Add-Line 26 22 34 22 '#FFD8D5CC' 1.2
$slide = New-Object Windows.Media.TranslateTransform(0, 71)
$nowMark.RenderTransform = $slide
$nowMark.Visibility = 'Hidden'
$highText = Add-Label ' ' 10 '#FFD8D5CC' 39 32 0
[void](Add-Label 'HI' 6 '#FF77777C' 39 44 0)
$lowText = Add-Label ' ' 10 '#FFD8D5CC' 39 152 0
[void](Add-Label 'LO' 6 '#FF77777C' 39 164 0)

$placeText = Add-Label 'FINDING YOU' 7.5 '#FF8A877F' 78 30 0
$nowTemp = Add-Label ' ' 22 '#FFF4F1EA' 78 63 0
$nowText = Add-Label ' ' 7.5 '#FFAFACA4' 270 63 1

# Weather icons: filled shapes with soft gradients, built once
$layers = @{
    sun = @(
        @('fill', 'M17.4,12 A5.4,5.4 0 1 1 6.6,12 A5.4,5.4 0 1 1 17.4,12 Z', '#FFD8D5CC', 0),
        @('line', 'M12,2 L12,3.8 M12,20.2 L12,22 M2,12 L3.8,12 M20.2,12 L22,12 M4.9,4.9 L6.2,6.2 M17.8,17.8 L19.1,19.1 M4.9,19.1 L6.2,17.8 M17.8,6.2 L19.1,4.9', '#FFD8D5CC', 2)
    )
    moon = , @('fill', 'M14.5,3 C9,3.5 4.5,8 4.5,13 C4.5,17.8 8.4,21.3 13,21.3 C16.6,21.3 19.6,19.3 21,16.2 C15,17.6 10.2,13.6 10.6,8.6 C10.8,6.200 12.3,4.1 14.5,3 Z', '#FFD8D5CC', 0)
    partly = @(
        @('fill', 'M13.4,8.5 A4.4,4.4 0 1 1 4.6,8.5 A4.4,4.4 0 1 1 13.4,8.5 Z', '#FFD8D5CC', 0),
        @('line', 'M9,1.5 L9,2.4 M2,8.5 L2.9,8.5 M4,3.5 L4.7,4.2 M14,3.5 L13.3,4.2', '#FFD8D5CC', 1.6),
        @('line', 'M8.72,20.65 C6.52,20.65 4.9,19.12 4.9,17.16 C4.9,15.29 6.26,13.93 8.04,13.77 C8.47,11.04 10.68,9.18 13.4,9.18 C15.86,9.18 17.91,10.71 18.59,13.0 C20.62,13.17 22.16,14.79 22.16,16.82 C22.16,18.95 20.54,20.65 18.41,20.65 Z', '#FF000000', 3),
        @('fill', 'M8.72,20.65 C6.52,20.65 4.9,19.12 4.9,17.16 C4.9,15.29 6.26,13.93 8.04,13.77 C8.47,11.04 10.68,9.18 13.4,9.18 C15.86,9.18 17.91,10.71 18.59,13.0 C20.62,13.17 22.16,14.79 22.16,16.82 C22.16,18.95 20.54,20.65 18.41,20.65 Z', '#FFD8D5CC', 0)
    )
    partlynight = @(
        @('fill', 'M10,1.5 C6,2 3,5 3,8.8 C3,12.4 5.8,14.8 9,14.8 C11.6,14.8 13.8,13.4 14.8,11.2 C10.4,12.2 6.9,9.3 7.2,5.7 C7.4,3.9 8.4,2.4 10,1.5 Z', '#FFD8D5CC', 0),
        @('line', 'M8.72,20.65 C6.52,20.65 4.9,19.12 4.9,17.16 C4.9,15.29 6.26,13.93 8.04,13.77 C8.47,11.04 10.68,9.18 13.4,9.18 C15.86,9.18 17.91,10.71 18.59,13.0 C20.62,13.17 22.16,14.79 22.16,16.82 C22.16,18.95 20.54,20.65 18.41,20.65 Z', '#FF000000', 3),
        @('fill', 'M8.72,20.65 C6.52,20.65 4.9,19.12 4.9,17.16 C4.9,15.29 6.26,13.93 8.04,13.77 C8.47,11.04 10.68,9.18 13.4,9.18 C15.86,9.18 17.91,10.71 18.59,13.0 C20.62,13.17 22.16,14.79 22.16,16.82 C22.16,18.95 20.54,20.65 18.41,20.65 Z', '#FFD8D5CC', 0)
    )
    cloud = , @('fill', 'M6.5,19 C3.9,19 2,17.2 2,14.9 C2,12.7 3.6,11.1 5.7,10.9 C6.2,7.7 8.8,5.5 12,5.5 C14.9,5.5 17.3,7.3 18.1,10 C20.5,10.2 22.3,12.1 22.3,14.5 C22.3,17 20.4,19 17.9,19 Z', '#FFD8D5CC', 0)
    fog = @(
        @('fill', 'M6.5,16 C3.9,16 2,14.2 2,11.9 C2,9.7 3.6,8.1 5.7,7.9 C6.2,4.7 8.8,2.5 12,2.5 C14.9,2.5 17.3,4.3 18.1,7 C20.5,7.2 22.3,9.1 22.3,11.5 C22.3,14 20.4,16 17.9,16 Z', '#FFD8D5CC', 0),
        @('line', 'M5,19 L19,19 M7,22.3 L17,22.3', '#FFD8D5CC', 1.8)
    )
    rain = @(
        @('fill', 'M6.5,16 C3.9,16 2,14.2 2,11.9 C2,9.7 3.6,8.1 5.7,7.9 C6.2,4.7 8.8,2.5 12,2.5 C14.9,2.5 17.3,4.3 18.1,7 C20.5,7.2 22.3,9.1 22.3,11.5 C22.3,14 20.4,16 17.9,16 Z', '#FFD8D5CC', 0),
        @('line', 'M8,18.5 L6.8,22 M13,18.5 L11.8,22 M18,18.5 L16.8,22', '#FFD8D5CC', 2)
    )
    snow = @(
        @('fill', 'M6.5,16 C3.9,16 2,14.2 2,11.9 C2,9.7 3.6,8.1 5.7,7.9 C6.2,4.7 8.8,2.5 12,2.5 C14.9,2.5 17.3,4.3 18.1,7 C20.5,7.2 22.3,9.1 22.3,11.5 C22.3,14 20.4,16 17.9,16 Z', '#FFD8D5CC', 0),
        @('fill', 'M8.3,19.5 A1.3,1.3 0 1 1 5.7,19.5 A1.3,1.3 0 1 1 8.3,19.5 Z M13.3,21.8 A1.3,1.3 0 1 1 10.7,21.8 A1.3,1.3 0 1 1 13.3,21.8 Z M18.3,19.5 A1.3,1.3 0 1 1 15.7,19.5 A1.3,1.3 0 1 1 18.3,19.5 Z', '#FFD8D5CC', 0)
    )
    storm = @(
        @('fill', 'M6.5,16 C3.9,16 2,14.2 2,11.9 C2,9.7 3.6,8.1 5.7,7.9 C6.2,4.7 8.8,2.5 12,2.5 C14.9,2.5 17.3,4.3 18.1,7 C20.5,7.2 22.3,9.1 22.3,11.5 C22.3,14 20.4,16 17.9,16 Z', '#FFD8D5CC', 0),
        @('fill', 'M13,13 L8.5,19.5 L11.8,19.5 L10.2,24 L16,17 L12.6,17 L14.5,13 Z', '#FFD8D5CC', 0)
    )
}
function New-Icon($parts) {
    $drawing = New-Object Windows.Media.DrawingGroup
    # A clear 24 x 24 square keeps every icon on the same scale
    $square = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, 24, 24)))
    [void]$drawing.Children.Add((New-Object Windows.Media.GeometryDrawing([Windows.Media.Brushes]::Transparent, $null, $square)))
    foreach ($part in $parts) {
        $shape = [Windows.Media.Geometry]::Parse('F1 ' + $part[1])
        $paint = Brush $part[2]
        if ($part[0] -eq 'fill') {
            $item = New-Object Windows.Media.GeometryDrawing($paint, $null, $shape)
        } else {
            $pen = New-Object Windows.Media.Pen($paint, [double]$part[3])
            $pen.StartLineCap = 'Round'; $pen.EndLineCap = 'Round'
            $item = New-Object Windows.Media.GeometryDrawing($null, $pen, $shape)
        }
        [void]$drawing.Children.Add($item)
    }
    $image = New-Object Windows.Media.DrawingImage($drawing)
    $image.Freeze()
    $image
}
$icons = @{}
foreach ($kind in $layers.Keys) { $icons[$kind] = New-Icon $layers[$kind] }

function Get-Sky($code, $isDay) {
    $clear = if ($isDay) { 'sun' } else { 'moon' }
    if ($code -eq 0) { return @($clear, 'CLEAR') }
    if ($code -eq 1) { return @($clear, 'MOSTLY CLEAR') }
    if ($code -eq 2) {
        $half = if ($isDay) { 'partly' } else { 'partlynight' }
        return @($half, 'PARTLY CLOUDY')
    }
    if ($code -eq 3) { return @('cloud', 'CLOUDY') }
    if ($code -le 48) { return @('fog', 'FOG') }
    if ($code -le 57) { return @('rain', 'DRIZZLE') }
    if ($code -le 67) { return @('rain', 'RAIN') }
    if ($code -le 77) { return @('snow', 'SNOW') }
    if ($code -le 82) { return @('rain', 'SHOWERS') }
    if ($code -le 86) { return @('snow', 'SNOW SHOWERS') }
    @('storm', 'THUNDERSTORMS')
}

$hours = @()
for ($i = 0; $i -lt 5; $i++) {
    $mid = 78 + 38.4 * ($i + 0.5)
    $label = Add-Label ' ' 6 '#FF8A877F' $mid 89 0.5
    $icon = New-Object Windows.Controls.Image
    $icon.Width = 18; $icon.Height = 18
    Put $icon ($mid - 9) 97
    $temp = Add-Label ' ' 8 '#FFF4F1EA' $mid 129 0.5
    $hours += [pscustomobject]@{ Mid = $mid; Label = $label; Icon = $icon; Temp = $temp }
}

# UV: a thin faded scale from 0 to 11 with a dot
$uvText = Add-Label 'UV' 7 '#FF8A877F' 78 161 0
Add-Bar 188 157 82 1.5 (New-Fade '#FF46618A' '#FF8E4C46' 0 0 1 0)
$uvDot = New-Object Windows.Shapes.Ellipse
$uvDot.Width = 5; $uvDot.Height = 5
$uvDot.Fill = Brush '#FFD8D5CC'
$uvDot.Visibility = 'Hidden'
Put $uvDot 185.5 155.25
$glide = New-Object Windows.Media.TranslateTransform(0, 0)
$uvDot.RenderTransform = $glide


# ---- Location and forecast ----
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$web = New-Object Net.WebClient
$namer = New-Object Net.WebClient
$namer.Encoding = [Text.Encoding]::UTF8
$script:watcher = $null
$script:giveUp = [DateTime]::MinValue
$script:spot = $null
$script:request = $null
$script:nameRequest = $null
$script:namedSpot = ''
$script:nextFetch = [DateTime]::MinValue
$script:weather = $null
$script:weatherHour = -1

# The letter shapes only cover plain capitals, so strip accents and anything else
function Clean-Name($text) {
    $plain = -join ($text.Normalize([Text.NormalizationForm]::FormD).ToUpperInvariant().ToCharArray() |
        Where-Object { $glyphs.ContainsKey([string]$_) })
    $plain = $plain.Trim()
    if ($plain.Length -gt 40) { $plain = $plain.Substring(0, 40) }
    $plain
}

# Shrinks long names so they stay inside the panel
function Set-Place($text) {
    $cap = [Math]::Min([double]7.5, [double]192 * 7.5 / (Get-Width $text 7.5))
    Set-Label $placeText $text $cap 78 0
}

function Start-Forecast($now) {
    $en = [Globalization.CultureInfo]::InvariantCulture
    $lat = $script:spot[0].ToString($en)
    $lon = $script:spot[1].ToString($en)
    $url = "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon" +
        '&current=temperature_2m,weather_code,is_day,uv_index&hourly=temperature_2m,weather_code,is_day' +
        '&daily=temperature_2m_max,temperature_2m_min&temperature_unit=fahrenheit&timezone=auto&forecast_days=2'
    $script:request = $web.DownloadStringTaskAsync([uri]$url)
    if ($script:spot[2] -and "$lat,$lon" -ne $script:namedSpot -and -not $script:nameRequest) {
        $script:namedSpot = "$lat,$lon"
        $script:nameRequest = $namer.DownloadStringTaskAsync([uri]"https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$lat&longitude=$lon&localityLanguage=en")
    }
}

function Show-Weather {
    $w = $script:weather
    $en = [Globalization.CultureInfo]::InvariantCulture
    $high = [double]$w.daily.temperature_2m_max[0]
    $low = [double]$w.daily.temperature_2m_min[0]
    $temp = [double]$w.current.temperature_2m
    Set-Label $highText "$([Math]::Round($high))$dg" 10 39 0
    Set-Label $lowText "$([Math]::Round($low))$dg" 10 39 0
    Set-Label $nowTemp "$([Math]::Round($temp))$dg" 22 78 0
    Set-Label $nowText (Get-Sky $w.current.weather_code $w.current.is_day)[1] 7.5 270 1
    $share = [Math]::Max([double]0, [Math]::Min([double]1, ($high - $temp) / [Math]::Max([double]1, $high - $low)))
    Tween $slide ([Windows.Media.TranslateTransform]::YProperty) (142 * $share) 900
    $nowMark.Visibility = 'Visible'

    $uv = [Math]::Round([double]$w.current.uv_index)
    $level = if ($uv -lt 3) { 'LOW' } elseif ($uv -lt 6) { 'MODERATE' } elseif ($uv -lt 8) { 'HIGH' } elseif ($uv -lt 11) { 'VERY HIGH' } else { 'EXTREME' }
    Set-Label $uvText "UV $uv  $level" 7 78 0
    Tween $glide ([Windows.Media.TranslateTransform]::XProperty) (82 * [Math]::Min([double]1, $uv / 11.0)) 900
    $uvDot.Visibility = 'Visible'

    # Forecast times are local to where you are, even if the laptop clock is not
    $there = [DateTime]::UtcNow.AddSeconds($w.utc_offset_seconds)
    $first = 0
    while ($first -lt $w.hourly.time.Count -and [DateTime]::Parse($w.hourly.time[$first], $en) -le $there) { $first++ }
    for ($i = 0; $i -lt 5; $i++) {
        $n = $first + $i
        if ($n -ge $w.hourly.time.Count) { break }
        $slot = $hours[$i]
        $when = [DateTime]::Parse($w.hourly.time[$n], $en)
        Set-Label $slot.Label $when.ToString('htt', $en) 6 $slot.Mid 0.5
        $picture = $icons[(Get-Sky $w.hourly.weather_code[$n] $w.hourly.is_day[$n])[0]]
        if (-not [object]::ReferenceEquals($slot.Icon.Source, $picture)) {
            $slot.Icon.Source = $picture
            Show-Softly $slot.Icon
        }
        Set-Label $slot.Temp "$([Math]::Round($w.hourly.temperature_2m[$n]))$dg" 8 $slot.Mid 0.5
    }
}

# Every 30 minutes, and only while the panel is visible: find the laptop, then fetch
function Update-Weather($now) {
    if ($now -ge $script:nextFetch -and -not $script:watcher -and -not $script:request) {
        $script:nextFetch = $now.AddMinutes(30)
        $script:giveUp = $now.AddSeconds(20)
        $script:watcher = New-Object System.Device.Location.GeoCoordinateWatcher
        $script:watcher.Start()
    }
    if ($script:watcher) {
        $at = $script:watcher.Position.Location
        $blocked = $script:watcher.Permission -eq 'Denied'
        if (-not $at.IsUnknown -or $blocked -or $now -ge $script:giveUp) {
            if (-not $at.IsUnknown) {
                # Rounded to about 1 km before it leaves the laptop
                $script:spot = @([Math]::Round($at.Latitude, 2), [Math]::Round($at.Longitude, 2), $true)
            } elseif (-not $script:spot -or -not $script:spot[2]) {
                $script:spot = @($fallbackLatitude, $fallbackLongitude, $false)
                Set-Place "$fallbackPlace - LOCATION OFF"
                $script:nextFetch = $now.AddMinutes(2)
            }
            $script:watcher.Dispose()
            $script:watcher = $null
            Start-Forecast $now
        }
    }
    if ($script:nameRequest -and $script:nameRequest.IsCompleted) {
        try {
            if ($script:nameRequest.IsFaulted) { throw 'offline' }
            $where = $script:nameRequest.Result | ConvertFrom-Json
            $town = ''
            foreach ($try in @($where.locality, $where.city)) {
                if ($try -and -not $town) { $town = Clean-Name $try }
            }
            $region = ''
            if ($where.principalSubdivision) {
                $region = (Clean-Name $where.principalSubdivision) -replace ' (PREFECTURE|PROVINCE)$', ''
            }
            $name = (@($town, $region) | Where-Object { $_ }) -join ', '
            if (-not $name) { $name = 'CURRENT LOCATION' }
            Set-Place $name
        } catch {
            $script:namedSpot = ''
            Set-Place 'CURRENT LOCATION'
        }
        $script:nameRequest = $null
    }
    if ($script:request -and $script:request.IsCompleted) {
        try {
            if ($script:request.IsFaulted) { throw 'offline' }
            $script:weather = $script:request.Result | ConvertFrom-Json
            $script:weatherHour = -1
        } catch {
            $script:nextFetch = $now.AddMinutes(2)
            if (-not $script:weather) { Set-Label $nowText 'NO CONNECTION' 7.5 270 1 }
        }
        $script:request = $null
    }
    if ($script:weather -and $now.Hour -ne $script:weatherHour) {
        $script:weatherHour = $now.Hour
        Show-Weather
    }
}

# Cities
# Today's date on the laptop's clock
$dateText = Add-Label ' ' 8 '#FF77777C' 28 212 0

$rows = @()
$y = 252
foreach ($c in $cities) {
    [void](Add-Label $c[0] 13 '#FFAFACA4' 28 ($y - 7.5) 0)
    $hour = Add-Label '00' 28 '#FFF4F1EA' ($cx + 7) $y 1
    [void](Add-Label ':' 23 '#FF8A877F' ($cx + 15) ($y - 3) 0.5)
    $minute = Add-Label '00' 28 '#FFF4F1EA' ($cx + 23) $y 0
    $ampm = Add-Label 'AM' 8 '#FFAFACA4' 246 ($y - 10) 0
    $day = Add-Label ' ' 7 '#FF77777C' 246 ($y + 2) 0
    $rows += [pscustomobject]@{ Zone = [TimeZoneInfo]::FindSystemTimeZoneById($c[1]); Hour = $hour; Minute = $minute; AmPm = $ampm; Day = $day }
    $y += 36
}

# Power reserve (laptop battery) and small seconds, side by side
$px = 80
$sx = 218
$py = 481
$gy = $py
function Get-Point($ox, $oy, $radius, $degrees) {
    $a = $degrees * [Math]::PI / 180
    @(($ox + $radius * [Math]::Cos($a)), ($oy + $radius * [Math]::Sin($a)))
}
for ($i = 0; $i -le 20; $i++) {
    $angle = 200 - 11 * $i
    $color = if ($i -le 3) { '#FFB0362E' } else { '#FF77777C' }
    $inner = if ($i % 5 -eq 0) { 23.5 } else { 26 }
    $a = Get-Point $px $gy $inner $angle
    $b = Get-Point $px $gy 29 $angle
    [void](Add-Line $a[0] $a[1] $b[0] $b[1] $color 1)
}
[void](Add-Label 'AB' 5.5 '#FF77777C' ($px - 27) ($gy - 14) 0.5)
[void](Add-Label 'AUF' 5.5 '#FF77777C' ($px + 25) ($gy - 14) 0.5)
$needle = Add-Line $px $gy ($px + 22) $gy '#FFD8D5CC' 1.2
$sweep = New-Object Windows.Media.RotateTransform(200, $px, $gy)
$needle.RenderTransform = $sweep
$percent = Add-Label '0%' 8 '#FFD8D5CC' $px ($gy - 20) 0.5

# Small seconds, modelled on the Zeitwerk subdial
$dialFace = @(
    @('line', 'M19.8,0 A19.8,19.8 0 1 1 -19.8,0 A19.8,19.8 0 1 1 19.8,0 Z', '#FF77777C', 0.8),
    @('line', 'M0.00,-26.40 L0.00,-29.80 M2.76,-26.26 L3.11,-29.64 M5.49,-25.82 L6.20,-29.15 M8.16,-25.11 L9.21,-28.34 M10.74,-24.12 L12.12,-27.22 M13.20,-22.86 L14.90,-25.81 M15.52,-21.36 L17.52,-24.11 M17.67,-19.62 L19.94,-22.15 M19.62,-17.67 L22.15,-19.94 M21.36,-15.52 L24.11,-17.52 M22.86,-13.20 L25.81,-14.90 M24.12,-10.74 L27.22,-12.12 M25.11,-8.16 L28.34,-9.21 M25.82,-5.49 L29.15,-6.20 M26.26,-2.76 L29.64,-3.11 M26.40,-0.00 L29.80,-0.00 M26.26,2.76 L29.64,3.11 M25.82,5.49 L29.15,6.20 M25.11,8.16 L28.34,9.21 M24.12,10.74 L27.22,12.12 M22.86,13.20 L25.81,14.90 M21.36,15.52 L24.11,17.52 M19.62,17.67 L22.15,19.94 M17.67,19.62 L19.94,22.15 M15.52,21.36 L17.52,24.11 M13.20,22.86 L14.90,25.81 M10.74,24.12 L12.12,27.22 M8.16,25.11 L9.21,28.34 M5.49,25.82 L6.20,29.15 M2.76,26.26 L3.11,29.64 M0.00,26.40 L0.00,29.80 M-2.76,26.26 L-3.11,29.64 M-5.49,25.82 L-6.20,29.15 M-8.16,25.11 L-9.21,28.34 M-10.74,24.12 L-12.12,27.22 M-13.20,22.86 L-14.90,25.81 M-15.52,21.36 L-17.52,24.11 M-17.67,19.62 L-19.94,22.15 M-19.62,17.67 L-22.15,19.94 M-21.36,15.52 L-24.11,17.52 M-22.86,13.20 L-25.81,14.90 M-24.12,10.74 L-27.22,12.12 M-25.11,8.16 L-28.34,9.21 M-25.82,5.49 L-29.15,6.20 M-26.26,2.76 L-29.64,3.11 M-26.40,0.00 L-29.80,0.00 M-26.26,-2.76 L-29.64,-3.11 M-25.82,-5.49 L-29.15,-6.20 M-25.11,-8.16 L-28.34,-9.21 M-24.12,-10.74 L-27.22,-12.12 M-22.86,-13.20 L-25.81,-14.90 M-21.36,-15.52 L-24.11,-17.52 M-19.62,-17.67 L-22.15,-19.94 M-17.67,-19.62 L-19.94,-22.15 M-15.52,-21.36 L-17.52,-24.11 M-13.20,-22.86 L-14.90,-25.81 M-10.74,-24.12 L-12.12,-27.22 M-8.16,-25.11 L-9.21,-28.34 M-5.49,-25.82 L-6.20,-29.15 M-2.76,-26.26 L-3.11,-29.64', '#FF77777C', 0.75),
    @('line', 'M9.90,-17.15 L13.20,-22.86 M19.80,-0.00 L26.40,-0.00 M9.90,17.15 L13.20,22.86 M-9.90,17.15 L-13.20,22.86 M-19.80,0.00 L-26.40,0.00 M-9.90,-17.15 L-13.20,-22.86', '#FF77777C', 0.8),
    @('fill', 'M-0.19 -22.77C-0.19 -23.67 -0.81 -24.29 -1.69 -24.29C-2.17 -24.29 -2.47 -24.16 -2.78 -23.80C-2.78 -25.22 -2.36 -26.01 -1.80 -26.01C-1.61 -26.01 -1.47 -25.94 -1.47 -25.83C-1.47 -25.74 -1.68 -25.48 -1.68 -25.25C-1.68 -24.91 -1.41 -24.68 -1.02 -24.68C-0.60 -24.68 -0.33 -24.94 -0.33 -25.35C-0.33 -25.99 -0.88 -26.40 -1.74 -26.40C-3.15 -26.40 -4.08 -25.12 -4.08 -23.39C-4.08 -21.89 -3.28 -21.00 -2.09 -21.00C-0.99 -21.00 -0.19 -21.74 -0.19 -22.77ZM-1.49 -22.69C-1.49 -21.82 -1.71 -21.35 -2.10 -21.35C-2.51 -21.35 -2.74 -21.78 -2.74 -22.55C-2.74 -23.31 -2.58 -23.73 -2.08 -23.73C-1.69 -23.72 -1.49 -23.36 -1.49 -22.69ZM4.08 -23.66C4.08 -25.15 3.31 -26.40 2.15 -26.40C1.02 -26.40 0.20 -25.25 0.20 -23.70C0.20 -22.14 1.02 -21.00 2.15 -21.00C3.25 -21.00 4.08 -22.14 4.08 -23.66ZM2.78 -23.68C2.78 -21.97 2.69 -21.38 2.14 -21.38C1.62 -21.38 1.49 -21.89 1.49 -23.70C1.49 -25.41 1.58 -26.01 2.14 -26.01C2.66 -26.01 2.78 -25.51 2.78 -23.68Z', '#FF77777C', 0),
    @('fill', 'M17.96 -11.09 18.31 -11.29 18.19 -11.50C18.00 -11.83 17.95 -11.98 17.99 -12.08C18.01 -12.15 18.04 -12.17 18.45 -12.40L22.10 -14.51L21.97 -14.74C21.43 -14.97 21.03 -15.36 20.58 -16.12L20.21 -15.91L20.37 -15.64C20.70 -15.06 20.69 -15.05 20.16 -14.75L17.86 -13.42C17.46 -13.19 17.43 -13.17 17.35 -13.19C17.24 -13.20 17.14 -13.32 16.94 -13.67L16.82 -13.87L16.47 -13.67ZM22.53 -8.29C23.83 -9.04 24.52 -10.33 23.93 -11.34C23.37 -12.31 21.97 -12.45 20.62 -11.67C19.27 -10.89 18.69 -9.61 19.26 -8.64C19.81 -7.69 21.22 -7.53 22.53 -8.29ZM21.90 -9.43C20.42 -8.57 19.86 -8.37 19.59 -8.84C19.33 -9.29 19.70 -9.65 21.26 -10.56C22.75 -11.42 23.31 -11.64 23.59 -11.15C23.85 -10.70 23.49 -10.35 21.90 -9.43Z', '#FF77777C', 0),
    @('fill', 'M21.07 12.53 20.86 12.88 21.15 13.14C21.37 13.35 21.43 13.44 21.44 13.51C21.44 13.60 21.44 13.61 21.21 14.02L20.49 15.27C20.42 14.93 20.40 14.70 20.37 14.35C20.31 13.11 20.28 12.82 20.15 12.50C19.99 12.11 19.71 11.78 19.41 11.60C18.72 11.20 17.80 11.58 17.27 12.49C16.76 13.37 16.94 14.38 17.68 14.81C18.13 15.07 18.57 14.99 18.79 14.60C18.99 14.26 18.90 13.92 18.56 13.73C18.28 13.57 18.05 13.60 17.74 13.81C17.66 13.87 17.60 13.88 17.55 13.85C17.35 13.73 17.33 13.25 17.51 12.93C17.78 12.47 18.20 12.38 18.68 12.65C19.22 12.96 19.49 13.39 19.82 14.50C20.16 15.67 20.32 16.09 20.60 16.68L20.90 16.86C20.98 16.68 21.02 16.60 21.07 16.51L22.47 14.07C22.54 13.96 22.60 13.88 22.73 13.69ZM22.78 8.43C21.48 7.69 20.02 7.73 19.44 8.74C18.88 9.71 19.46 11.00 20.80 11.78C22.15 12.56 23.55 12.41 24.11 11.44C24.66 10.49 24.09 9.19 22.78 8.43ZM22.11 9.55C23.59 10.41 24.05 10.78 23.77 11.26C23.51 11.71 23.01 11.57 21.45 10.66C19.96 9.81 19.49 9.43 19.77 8.94C20.03 8.50 20.52 8.63 22.11 9.55Z', '#FF77777C', 0),
    @('fill', 'M-0.33 25.06C-0.33 24.27 -0.76 23.87 -1.67 23.75C-0.89 23.55 -0.46 23.18 -0.46 22.53C-0.46 21.74 -1.17 21.20 -2.23 21.20C-3.19 21.20 -3.93 21.74 -3.93 22.44C-3.93 22.83 -3.63 23.12 -3.25 23.12C-2.89 23.12 -2.64 22.88 -2.64 22.53C-2.64 22.33 -2.72 22.17 -2.94 21.97C-2.98 21.93 -2.99 21.91 -2.99 21.88C-2.99 21.74 -2.71 21.59 -2.42 21.59C-1.95 21.59 -1.68 21.94 -1.68 22.52C-1.68 23.16 -1.90 23.57 -2.25 23.57C-2.37 23.57 -2.74 23.49 -2.82 23.49C-2.99 23.49 -3.09 23.58 -3.09 23.73C-3.09 23.90 -2.98 24.02 -2.82 24.02C-2.52 24.02 -2.36 23.97 -2.33 23.97C-1.86 23.97 -1.63 24.33 -1.63 25.03C-1.63 25.78 -1.94 26.22 -2.50 26.22C-2.81 26.22 -3.14 26.06 -3.14 25.90C-3.14 25.86 -3.12 25.81 -3.07 25.77C-2.84 25.55 -2.79 25.45 -2.79 25.24C-2.79 24.89 -3.07 24.62 -3.44 24.62C-3.84 24.62 -4.11 24.91 -4.11 25.33C-4.11 26.09 -3.38 26.60 -2.30 26.60C-1.17 26.60 -0.33 26.09 -0.33 25.06ZM4.08 23.94C4.08 22.45 3.31 21.20 2.15 21.20C1.02 21.20 0.20 22.35 0.20 23.90C0.20 25.46 1.02 26.60 2.15 26.60C3.25 26.60 4.08 25.46 4.08 23.94ZM2.78 23.92C2.78 25.63 2.69 26.22 2.14 26.22C1.62 26.22 1.49 25.71 1.49 23.90C1.49 22.19 1.58 21.59 2.14 21.59C2.66 21.59 2.78 22.09 2.78 23.92Z', '#FF77777C', 0),
    @('fill', 'M-21.88 12.39 -21.45 12.14 -21.82 11.49 -19.83 10.34 -18.82 9.81 -19.08 9.37 -23.37 8.70 -23.85 8.98 -22.84 10.73 -23.08 10.87C-23.49 11.10 -23.52 11.12 -23.60 11.10C-23.70 11.09 -23.77 11.02 -23.94 10.73L-24.02 10.59L-24.37 10.80L-23.09 13.00L-22.74 12.80L-22.82 12.67C-22.97 12.40 -22.99 12.30 -22.96 12.21C-22.93 12.13 -22.90 12.12 -22.50 11.88L-22.26 11.74ZM-22.41 10.48 -23.15 9.20 -20.79 9.54ZM-18.69 15.51C-17.40 14.76 -16.71 13.47 -17.29 12.46C-17.85 11.49 -19.25 11.35 -20.60 12.13C-21.95 12.91 -22.53 14.19 -21.97 15.16C-21.42 16.11 -20.01 16.27 -18.69 15.51ZM-19.32 14.37C-20.81 15.23 -21.36 15.43 -21.63 14.96C-21.90 14.51 -21.53 14.15 -19.96 13.24C-18.47 12.38 -17.91 12.16 -17.63 12.65C-17.37 13.10 -17.74 13.45 -19.32 14.37Z', '#FF77777C', 0),
    @('fill', 'M-19.93 -11.17C-20.78 -11.66 -21.79 -11.34 -22.33 -10.40C-22.51 -10.10 -22.57 -9.87 -22.62 -9.33L-23.40 -9.91C-23.16 -10.18 -22.98 -10.42 -22.83 -10.67C-22.35 -11.50 -22.49 -12.40 -23.04 -12.72C-23.08 -12.74 -23.12 -12.74 -23.14 -12.71C-23.16 -12.68 -23.17 -12.64 -23.18 -12.59C-23.26 -12.35 -23.48 -11.87 -23.77 -11.37C-24.08 -10.83 -24.29 -10.52 -24.61 -10.17L-22.57 -8.79C-22.51 -8.57 -22.48 -8.51 -22.38 -8.45C-22.24 -8.38 -22.08 -8.42 -22.00 -8.56C-21.92 -8.70 -21.96 -8.89 -22.10 -8.97C-22.13 -8.99 -22.17 -9.00 -22.22 -9.02C-22.26 -9.31 -22.20 -9.61 -22.05 -9.88C-21.77 -10.36 -21.27 -10.40 -20.57 -10.00C-19.78 -9.55 -19.52 -9.03 -19.82 -8.51C-19.99 -8.22 -20.29 -8.02 -20.42 -8.10C-20.46 -8.12 -20.47 -8.15 -20.47 -8.23C-20.45 -8.55 -20.51 -8.72 -20.73 -8.84C-21.05 -9.03 -21.39 -8.93 -21.58 -8.60C-21.80 -8.23 -21.68 -7.83 -21.28 -7.60C-20.63 -7.22 -19.88 -7.56 -19.36 -8.46C-18.75 -9.52 -18.98 -10.62 -19.93 -11.17ZM-18.45 -15.37C-19.74 -16.11 -21.20 -16.07 -21.79 -15.06C-22.35 -14.09 -21.77 -12.80 -20.42 -12.02C-19.07 -11.24 -17.67 -11.39 -17.11 -12.36C-16.56 -13.31 -17.13 -14.61 -18.45 -15.37ZM-19.12 -14.25C-17.63 -13.39 -17.18 -13.02 -17.45 -12.54C-17.71 -12.09 -18.21 -12.23 -19.78 -13.14C-21.26 -13.99 -21.73 -14.37 -21.45 -14.86C-21.19 -15.30 -20.70 -15.17 -19.12 -14.25Z', '#FF77777C', 0)
)
$dialHand = @(
    @('fill', 'M-0.95,0 L-0.3,-28.2 L0.3,-28.2 L0.95,0 Z', '#FFD8D5CC', 0),
    @('fill', 'M-0.7,0 L-0.4,14.4 L0.4,14.4 L0.7,0 Z', '#FFD8D5CC', 0),
    @('line', 'M0,14.2 L2.5,17 L0,19.8 L-2.5,17 Z', '#FFD8D5CC', 0.95),
    @('fill', 'M2.8,0 A2.8,2.8 0 1 1 -2.8,0 A2.8,2.8 0 1 1 2.8,0 Z', '#FFD8D5CC', 0),
    @('fill', 'M1,0 A1,1 0 1 1 -1,0 A1,1 0 1 1 1,0 Z', '#FF000000', 0)
)

function New-Picture($parts) {
    $drawing = New-Object Windows.Media.DrawingGroup
    $square = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(-34, -34, 68, 68)))
    [void]$drawing.Children.Add((New-Object Windows.Media.GeometryDrawing([Windows.Media.Brushes]::Transparent, $null, $square)))
    foreach ($part in $parts) {
        $shape = [Windows.Media.Geometry]::Parse('F1 ' + $part[1])
        if ($part[0] -eq 'fill') {
            $item = New-Object Windows.Media.GeometryDrawing((Brush $part[2]), $null, $shape)
        } else {
            $pen = New-Object Windows.Media.Pen((Brush $part[2]), [double]$part[3])
            $item = New-Object Windows.Media.GeometryDrawing($null, $pen, $shape)
        }
        [void]$drawing.Children.Add($item)
    }
    $picture = New-Object Windows.Media.DrawingImage($drawing)
    $picture.Freeze()
    $picture
}

$face = New-Object Windows.Controls.Image
$face.Width = 68; $face.Height = 68; $face.Source = New-Picture $dialFace
Put $face ($sx - 34) ($py - 34)

$hand = New-Object Windows.Controls.Image
$hand.Width = 68; $hand.Height = 68; $hand.Source = New-Picture $dialHand
$turn = New-Object Windows.Media.RotateTransform(0, 34, 34)
$hand.RenderTransform = $turn
Put $hand ($sx - 34) ($py - 34)

# Shortcuts
$links = New-Object Windows.Controls.WrapPanel
$links.Width = 260
$links.Orientation = 'Horizontal'
$dim = Brush '#FF77777C'
$lit = Brush '#FFF4F1EA'
# Reads shortcuts.txt and keeps only the lines that can be opened on this computer
function Get-Shortcuts {
    $lines = $defaultShortcuts
    if (Test-Path -LiteralPath $shortcutFile) { $lines = Get-Content -LiteralPath $shortcutFile }
    $desktop = [Environment]::GetFolderPath('Desktop')
    foreach ($line in $lines) {
        $text = ([string]$line).Trim()
        if ($text.StartsWith('#') -or $text.IndexOf('=') -lt 1) { continue }
        $name, $target = $text.Split([char[]]'=', 2)
        # Only letters, numbers and simple punctuation can be drawn
        $name = ($name.ToUpperInvariant() -replace "[^A-Z0-9 .,:+%'-]", '').Trim()
        $target = $target.Trim().Trim('"')
        $target = [Environment]::ExpandEnvironmentVariables(($target -ireplace '%DESKTOP%', $desktop.Replace('$', '$$')))
        if (-not $name -or -not $target) { continue }
        $isLink = $target -match '^[a-z][a-z0-9+.-]+:'
        if ($isLink -or (Test-Path -LiteralPath $target) -or (Get-Command $target -CommandType Application -ErrorAction SilentlyContinue)) {
            , @($name, $target)
        }
    }
}
foreach ($app in @(Get-Shortcuts)) {
    $hit = New-Object Windows.Controls.Canvas
    $hit.Width = (Get-Width $app[0] 6.8) + 6.5
    $hit.Height = 20
    $hit.Background = [Windows.Media.Brushes]::Transparent
    $hit.Cursor = 'Hand'
    $hit.Tag = $app[1]
    $word = New-Object Windows.Shapes.Path
    $word.Data = Get-Shape $app[0] 6.8
    $word.Fill = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#FF77777C'))
    [Windows.Controls.Canvas]::SetLeft($word, 3.25)
    [Windows.Controls.Canvas]::SetTop($word, 14)
    [void]$hit.Children.Add($word)
    $hit.Add_MouseEnter({ param($s, $e) Tween-Color $s.Children[0].Fill '#FFF4F1EA' })
    $hit.Add_MouseLeave({ param($s, $e) Tween-Color $s.Children[0].Fill '#FF77777C' })
    $hit.Add_MouseLeftButtonDown({ param($s, $e) $e.Handled = $true; try { Start-Process -FilePath $s.Tag } catch { } })
    [void]$links.Children.Add($hit)
}
Put $links 24.75 526

$script:lastMinute = -1
$script:batteryAt = [DateTime]::MinValue
function Update-Battery {
    $raw = [Desk]::Battery()
    if ($raw -lt 0) { return }
    $level = ($raw % 1000) / 100.0
    Tween $sweep ([Windows.Media.RotateTransform]::AngleProperty) (200 - 220 * $level) 900
    $text = "$([Math]::Round($level * 100))%"
    if ($raw -ge 1000) { $text += ' +' }
    Set-Label $percent $text 8 $px 0.5
}
function Update-Clocks {
    $now = [DateTime]::Now
    if (($now - $script:batteryAt).TotalSeconds -ge 15) { Update-Battery; $script:batteryAt = $now }
    Update-Weather $now
    if ($now.Minute -eq $script:lastMinute) { return }
    $script:lastMinute = $now.Minute
    [TimeZoneInfo]::ClearCachedData()
    $utc = [DateTime]::UtcNow
    $here = [TimeZoneInfo]::ConvertTimeFromUtc($utc, [TimeZoneInfo]::Local)
    $en = [Globalization.CultureInfo]::InvariantCulture
    Set-Label $dateText $here.ToString('dddd, MMMM d', $en).ToUpperInvariant() 8 28 0
    foreach ($r in $rows) {
        $there = [TimeZoneInfo]::ConvertTimeFromUtc($utc, $r.Zone)
        Set-Label $r.Hour $there.ToString('%h', $en) 28 ($cx + 7) 1
        Set-Label $r.Minute $there.ToString('mm', $en) 28 ($cx + 23) 0
        Set-Label $r.AmPm $there.ToString('tt', $en) 8 246 0
        # +1D means it is already tomorrow there
        $days = ($there.Date - $here.Date).Days
        $mark = if ($days -gt 0) { '+1D' } else { ' ' }
        Set-Label $r.Day $mark 7 246 0
    }
}

# Position: centered in the left half of the screen, until you drag it
$posFile = Join-Path $PSScriptRoot 'position5.txt'
$area = [Windows.SystemParameters]::WorkArea
$window.Left = $area.Left + 90
$window.Top = $area.Top + [Math]::Max(0, ($area.Height - $window.Height) / 2)
if (Test-Path $posFile) {
    $p = (Get-Content $posFile -Raw).Trim().Split(';')
    if ($p.Count -eq 2) { $window.Left = [double]$p[0]; $window.Top = [double]$p[1] }
}
$window.Add_MouseLeftButtonDown({
    $window.DragMove()
    Set-Content $posFile "$($window.Left);$($window.Top)"
})

# Start with Windows: on by default, can be switched off in the right-click menu
$startupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'City Clocks.lnk'
$offFlag = Join-Path $PSScriptRoot 'no-autostart.txt'
function Add-Startup {
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($startupLink)
    $s.TargetPath = "$env:SystemRoot\System32\wscript.exe"
    $s.Arguments = "`"$PSScriptRoot\Launch.vbs`""
    $s.Save()
}
if (-not (Test-Path $offFlag)) { Add-Startup }

$menu = New-Object Windows.Controls.ContextMenu
$auto = New-Object Windows.Controls.MenuItem
$auto.Header = 'Start with Windows'
$auto.IsCheckable = $true
$auto.IsChecked = Test-Path $startupLink
$auto.Add_Click({
    if ($auto.IsChecked) {
        Remove-Item $offFlag -ErrorAction SilentlyContinue
        Add-Startup
    } else {
        Set-Content $offFlag 'off'
        Remove-Item $startupLink -ErrorAction SilentlyContinue
    }
})
$quit = New-Object Windows.Controls.MenuItem
$quit.Header = 'Close'
$quit.Add_Click({ $window.Close() })
[void]$menu.Items.Add($auto)
[void]$menu.Items.Add($quit)
$window.ContextMenu = $menu

# Make it part of the desktop
$script:handle = [IntPtr]::Zero
$window.Add_SourceInitialized({
    $script:handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
    [Desk]::Pin($script:handle)
    $script:keepLow = [System.Windows.Interop.HwndSourceHook]{
        param($hwnd, $msg, $wParam, $lParam, $handled)
        if ($msg -eq 0x46) { [Desk]::KeepLow($lParam) }
        [IntPtr]::Zero
    }
    [System.Windows.Interop.HwndSource]::FromHwnd($script:handle).AddHook($script:keepLow)
    [Desk]::Sink($script:handle)
})

Update-Clocks

$beat = New-Object Windows.Threading.DispatcherTimer([Windows.Threading.DispatcherPriority]::Render)
function Step-Hand {
    $t = [DateTime]::Now
    $turn.Angle = 6 * ($t.Second + [Math]::Floor($t.Millisecond / 200) * 0.2)
    $beat.Interval = [TimeSpan]::FromMilliseconds(204 - ($t.Millisecond % 200))
}
$beat.Add_Tick({ Step-Hand })
Step-Hand
$beat.Start()

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    # Covered by other windows or the screen is locked: draw nothing
    if (-not [Desk]::IsSeen($script:handle)) {
        $timer.Interval = [TimeSpan]::FromSeconds(2)
        $beat.Stop()
        return
    }
    if (-not $beat.IsEnabled) { Step-Hand; $beat.Start() }
    Update-Clocks
    # Stay in step with the system second
    $timer.Interval = [TimeSpan]::FromMilliseconds(1005 - [DateTime]::Now.Millisecond)
})
$timer.Start()
[void]$window.ShowDialog()
