//go:build windows

package main

import (
	"fmt"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"syscall"
	"unsafe"
)

var (
	user32   = syscall.NewLazyDLL("user32.dll")
	gdi32    = syscall.NewLazyDLL("gdi32.dll")
	shell32  = syscall.NewLazyDLL("shell32.dll")
	winmm    = syscall.NewLazyDLL("winmm.dll")
	kernel32 = syscall.NewLazyDLL("kernel32.dll")

	procSetProcessDpiAwarenessContext = user32.NewProc("SetProcessDpiAwarenessContext")
	procSetProcessDPIAware            = user32.NewProc("SetProcessDPIAware")
	procRegisterClassExW              = user32.NewProc("RegisterClassExW")
	procUnregisterClassW              = user32.NewProc("UnregisterClassW")
	procCreateWindowExW               = user32.NewProc("CreateWindowExW")
	procDefWindowProcW                = user32.NewProc("DefWindowProcW")
	procDestroyWindow                 = user32.NewProc("DestroyWindow")
	procShowWindow                    = user32.NewProc("ShowWindow")
	procUpdateWindow                  = user32.NewProc("UpdateWindow")
	procInvalidateRect                = user32.NewProc("InvalidateRect")
	procSetWindowPos                  = user32.NewProc("SetWindowPos")
	procMoveWindow                    = user32.NewProc("MoveWindow")
	procGetWindowRect                 = user32.NewProc("GetWindowRect")
	procGetClientRect                 = user32.NewProc("GetClientRect")
	procGetMessageW                   = user32.NewProc("GetMessageW")
	procTranslateMessage              = user32.NewProc("TranslateMessage")
	procDispatchMessageW              = user32.NewProc("DispatchMessageW")
	procPostMessageW                  = user32.NewProc("PostMessageW")
	procPostQuitMessage               = user32.NewProc("PostQuitMessage")
	procSetTimer                      = user32.NewProc("SetTimer")
	procKillTimer                     = user32.NewProc("KillTimer")
	procGetDC                         = user32.NewProc("GetDC")
	procReleaseDC                     = user32.NewProc("ReleaseDC")
	procUpdateLayeredWindow           = user32.NewProc("UpdateLayeredWindow")
	procGetCursorPos                  = user32.NewProc("GetCursorPos")
	procSetCapture                    = user32.NewProc("SetCapture")
	procReleaseCapture                = user32.NewProc("ReleaseCapture")
	procSystemParametersInfoW         = user32.NewProc("SystemParametersInfoW")
	procLoadCursorW                   = user32.NewProc("LoadCursorW")
	procCreatePopupMenu               = user32.NewProc("CreatePopupMenu")
	procAppendMenuW                   = user32.NewProc("AppendMenuW")
	procTrackPopupMenu                = user32.NewProc("TrackPopupMenu")
	procDestroyMenu                   = user32.NewProc("DestroyMenu")
	procSetForegroundWindow           = user32.NewProc("SetForegroundWindow")
	procCreateIconIndirect            = user32.NewProc("CreateIconIndirect")
	procDestroyIcon                   = user32.NewProc("DestroyIcon")
	procGetLastInputInfo              = user32.NewProc("GetLastInputInfo")
	procBeginPaint                    = user32.NewProc("BeginPaint")
	procEndPaint                      = user32.NewProc("EndPaint")
	procDrawTextW                     = user32.NewProc("DrawTextW")
	procSetWindowRgn                  = user32.NewProc("SetWindowRgn")
	procSendMessageW                  = user32.NewProc("SendMessageW")
	procSetWindowTextW                = user32.NewProc("SetWindowTextW")
	procGetGuiResources               = user32.NewProc("GetGuiResources")
	procMessageBoxW                   = user32.NewProc("MessageBoxW")

	procCreateCompatibleDC = gdi32.NewProc("CreateCompatibleDC")
	procDeleteDC           = gdi32.NewProc("DeleteDC")
	procCreateDIBSection   = gdi32.NewProc("CreateDIBSection")
	procCreateBitmap       = gdi32.NewProc("CreateBitmap")
	procSelectObject       = gdi32.NewProc("SelectObject")
	procDeleteObject       = gdi32.NewProc("DeleteObject")
	procCreateSolidBrush   = gdi32.NewProc("CreateSolidBrush")
	procCreatePen          = gdi32.NewProc("CreatePen")
	procRoundRect          = gdi32.NewProc("RoundRect")
	procCreateRoundRectRgn = gdi32.NewProc("CreateRoundRectRgn")
	procSetBkMode          = gdi32.NewProc("SetBkMode")
	procSetTextColor       = gdi32.NewProc("SetTextColor")
	procCreateFontW        = gdi32.NewProc("CreateFontW")

	procShellNotifyIconW = shell32.NewProc("Shell_NotifyIconW")
	procShellExecuteW    = shell32.NewProc("ShellExecuteW")

	procPlaySoundW     = winmm.NewProc("PlaySoundW")
	procMciSendStringW = winmm.NewProc("mciSendStringW")

	procGetModuleHandleW  = kernel32.NewProc("GetModuleHandleW")
	procGetTickCount      = kernel32.NewProc("GetTickCount")
	procRtlMoveMemory     = kernel32.NewProc("RtlMoveMemory")
	procCreateMutexW      = kernel32.NewProc("CreateMutexW")
	procCloseHandle       = kernel32.NewProc("CloseHandle")
	procGetCurrentProcess = kernel32.NewProc("GetCurrentProcess")
)

// Win32 constants
const (
	wsPopup   = 0x80000000
	wsChild   = 0x40000000
	wsVisible = 0x10000000
	bsPushBtn = 0x00000000

	wsExTopmost    = 0x00000008
	wsExToolWindow = 0x00000080
	wsExLayered    = 0x00080000
	wsExNoActivate = 0x08000000

	csHRedraw = 0x0002
	csVRedraw = 0x0001

	swHide      = 0
	swShowNoAct = 4
	swShowNA    = 8

	hwndTopmost = ^uintptr(0) // (HWND)-1
	swpNoSize   = 0x0001
	swpNoMove   = 0x0002
	swpNoZOrder = 0x0004
	swpNoAct    = 0x0010
	swpShowWin  = 0x0040

	wmDestroy     = 0x0002
	wmPaint       = 0x000F
	wmEraseBkgnd  = 0x0014
	wmCommand     = 0x0111
	wmTimer       = 0x0113
	wmMouseMove   = 0x0200
	wmLButtonDown = 0x0201
	wmLButtonUp   = 0x0202
	wmRButtonUp   = 0x0205
	wmSetFont     = 0x0030
	wmApp         = 0x8000

	ulwAlpha   = 0x00000002
	acSrcOver  = 0x00
	acSrcAlpha = 0x01
	biRGB      = 0
	dibRGB     = 0

	spiGetWorkArea = 0x0030
	idcArrow       = 32512

	mfString    = 0x00000000
	mfGrayed    = 0x00000001
	mfDisabled  = 0x00000002
	mfChecked   = 0x00000008
	mfPopup     = 0x00000010
	mfSeparator = 0x00000800

	tpmRightButton    = 0x0002
	tpmReturnCmd      = 0x0100
	tpmSuppressNotify = 0x0080

	nimAdd    = 0x00000000
	nimModify = 0x00000001
	nimDelete = 0x00000002
	nifMsg    = 0x00000001
	nifIcon   = 0x00000002
	nifTip    = 0x00000004

	sndAsync     = 0x0001
	sndNoDefault = 0x0002
	sndFilename  = 0x00020000

	transparentBk  = 1
	psSolid        = 0
	dtLeft         = 0x0000
	dtWordBreak    = 0x0010
	dtNoPrefix     = 0x0800
	fwNormal       = 400
	fwSemiBold     = 600
	defaultCharset = 1

	mbOK        = 0x00000000
	mbIconError = 0x00000010

	grGDIObjects  = 0
	grUserObjects = 1

	errAlreadyExists = syscall.Errno(183)
)

type point struct {
	X int32
	Y int32
}

type size struct {
	CX int32
	CY int32
}

type rect struct {
	Left   int32
	Top    int32
	Right  int32
	Bottom int32
}

type blendFunction struct {
	BlendOp             byte
	BlendFlags          byte
	SourceConstantAlpha byte
	AlphaFormat         byte
}

type bitmapInfoHeader struct {
	BiSize          uint32
	BiWidth         int32
	BiHeight        int32
	BiPlanes        uint16
	BiBitCount      uint16
	BiCompression   uint32
	BiSizeImage     uint32
	BiXPelsPerMeter int32
	BiYPelsPerMeter int32
	BiClrUsed       uint32
	BiClrImportant  uint32
}

type bitmapInfo struct {
	BmiHeader bitmapInfoHeader
	BmiColors [1]uint32
}

type wndClassExW struct {
	CbSize        uint32
	Style         uint32
	LpfnWndProc   uintptr
	CbClsExtra    int32
	CbWndExtra    int32
	HInstance     uintptr
	HIcon         uintptr
	HCursor       uintptr
	HbrBackground uintptr
	LpszMenuName  *uint16
	LpszClassName *uint16
	HIconSm       uintptr
}

type msg struct {
	HWnd    uintptr
	Message uint32
	WParam  uintptr
	LParam  uintptr
	Time    uint32
	Pt      point
}

type iconInfo struct {
	FIcon    int32
	XHotspot uint32
	YHotspot uint32
	HbmMask  uintptr
	HbmColor uintptr
}

type notifyIconDataW struct {
	CbSize           uint32
	HWnd             uintptr
	UID              uint32
	UFlags           uint32
	UCallbackMessage uint32
	HIcon            uintptr
	SzTip            [128]uint16
	DwState          uint32
	DwStateMask      uint32
	SzInfo           [256]uint16
	UVersion         uint32
	SzInfoTitle      [64]uint16
	DwInfoFlags      uint32
	GuidItem         [16]byte
	HBalloonIcon     uintptr
}

type lastInputInfo struct {
	CbSize uint32
	DwTime uint32
}

type paintStruct struct {
	HDC         uintptr
	FErase      int32
	RcPaint     rect
	FRestore    int32
	FIncUpdate  int32
	RgbReserved [32]byte
}

// layeredSurface holds a persistent GDI memory DC + 32bpp top-down DIBSection
// reused across frames to eliminate per-frame kernel GDI allocation/teardown.
// bitsAddr is stored as uintptr (never unsafe.Pointer) so Go's GC never scans foreign GDI memory.
type layeredSurface struct {
	memDC    uintptr
	hBmp     uintptr
	oldObj   uintptr
	bitsAddr uintptr
	w        int32
	h        int32
}

func (s *layeredSurface) ensure(w, h int32) bool {
	if w <= 0 || h <= 0 {
		return false
	}
	if s.memDC != 0 && s.hBmp != 0 && s.bitsAddr != 0 && s.w == w && s.h == h {
		return true
	}
	s.destroy()

	screenDC, _, _ := procGetDC.Call(0)
	if screenDC == 0 {
		return false
	}
	defer procReleaseDC.Call(0, screenDC)

	memDC, _, _ := procCreateCompatibleDC.Call(screenDC)
	if memDC == 0 {
		return false
	}

	var bi bitmapInfo
	bi.BmiHeader.BiSize = uint32(unsafe.Sizeof(bi.BmiHeader))
	bi.BmiHeader.BiWidth = w
	bi.BmiHeader.BiHeight = -h // top-down DIB
	bi.BmiHeader.BiPlanes = 1
	bi.BmiHeader.BiBitCount = 32
	bi.BmiHeader.BiCompression = biRGB

	var bitsAddr uintptr
	hBmp, _, _ := procCreateDIBSection.Call(
		memDC,
		uintptr(unsafe.Pointer(&bi)),
		dibRGB,
		uintptr(unsafe.Pointer(&bitsAddr)),
		0,
		0,
	)
	if hBmp == 0 || bitsAddr == 0 {
		if hBmp != 0 {
			procDeleteObject.Call(hBmp)
		}
		procDeleteDC.Call(memDC)
		return false
	}

	oldObj, _, _ := procSelectObject.Call(memDC, hBmp)
	if oldObj == 0 {
		procDeleteObject.Call(hBmp)
		procDeleteDC.Call(memDC)
		return false
	}

	s.memDC = memDC
	s.hBmp = hBmp
	s.oldObj = oldObj
	s.bitsAddr = bitsAddr
	s.w = w
	s.h = h
	return true
}

func (s *layeredSurface) update(hwnd uintptr, x, y, w, h int32, bgra []byte) bool {
	n := int(w) * int(h) * 4
	if hwnd == 0 || w <= 0 || h <= 0 || n <= 0 || len(bgra) < n {
		return false
	}
	if !s.ensure(w, h) {
		return false
	}

	procRtlMoveMemory.Call(s.bitsAddr, uintptr(unsafe.Pointer(&bgra[0])), uintptr(n))
	runtime.KeepAlive(bgra)

	ptDst := point{X: x, Y: y}
	sz := size{CX: w, CY: h}
	ptSrc := point{X: 0, Y: 0}
	bf := blendFunction{
		BlendOp:             acSrcOver,
		BlendFlags:          0,
		SourceConstantAlpha: 255,
		AlphaFormat:         acSrcAlpha,
	}

	r, _, _ := procUpdateLayeredWindow.Call(
		hwnd,
		0, // NULL screen DC uses default palette without per-frame GetDC/ReleaseDC
		uintptr(unsafe.Pointer(&ptDst)),
		uintptr(unsafe.Pointer(&sz)),
		s.memDC,
		uintptr(unsafe.Pointer(&ptSrc)),
		0,
		uintptr(unsafe.Pointer(&bf)),
		ulwAlpha,
	)
	return r != 0
}

func (s *layeredSurface) destroy() {
	if s.memDC != 0 {
		if s.oldObj != 0 {
			procSelectObject.Call(s.memDC, s.oldObj)
			s.oldObj = 0
		}
		if s.hBmp != 0 {
			procDeleteObject.Call(s.hBmp)
			s.hBmp = 0
		}
		procDeleteDC.Call(s.memDC)
		s.memDC = 0
	} else if s.hBmp != 0 {
		procDeleteObject.Call(s.hBmp)
		s.hBmp = 0
	}
	s.bitsAddr = 0
	s.w = 0
	s.h = 0
}

var (
	playSoundMu  sync.Mutex
	playSoundBuf []uint16
	mciMu        sync.Mutex
)

func utf16Ptr(s string) *uint16 {
	p, _ := syscall.UTF16PtrFromString(s)
	return p
}

func enableDPIAwareness() {
	// DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = (HANDLE)-4
	if procSetProcessDpiAwarenessContext.Find() == nil {
		ctx := ^uintptr(3)
		r, _, _ := procSetProcessDpiAwarenessContext.Call(ctx)
		if r != 0 {
			return
		}
	}
	if procSetProcessDPIAware.Find() == nil {
		procSetProcessDPIAware.Call()
	}
}

func getModuleHandle() uintptr {
	h, _, _ := procGetModuleHandleW.Call(0)
	return h
}

func acquireSingleInstanceMutex(name string) (handle uintptr, alreadyExists bool, err error) {
	namePtr := utf16Ptr(name)
	h, _, callErr := procCreateMutexW.Call(0, 0, uintptr(unsafe.Pointer(namePtr)))
	runtime.KeepAlive(namePtr)
	if h == 0 {
		return 0, false, callErr
	}
	if callErr == errAlreadyExists {
		procCloseHandle.Call(h)
		return 0, true, nil
	}
	return h, false, nil
}

func closeHandle(h uintptr) {
	if h != 0 {
		procCloseHandle.Call(h)
	}
}

func getGuiResources(flags uint32) uint32 {
	if procGetGuiResources.Find() != nil {
		return 0
	}
	hProc, _, _ := procGetCurrentProcess.Call()
	r, _, _ := procGetGuiResources.Call(hProc, uintptr(flags))
	return uint32(r)
}

func showErrorBox(title, text string) {
	tPtr := utf16Ptr(title)
	mPtr := utf16Ptr(text)
	procMessageBoxW.Call(
		0,
		uintptr(unsafe.Pointer(mPtr)),
		uintptr(unsafe.Pointer(tPtr)),
		mbOK|mbIconError,
	)
	runtime.KeepAlive(tPtr)
	runtime.KeepAlive(mPtr)
}

func getWorkArea() rect {
	var rc rect
	r, _, _ := procSystemParametersInfoW.Call(spiGetWorkArea, 0, uintptr(unsafe.Pointer(&rc)), 0)
	if r == 0 || rc.Right <= rc.Left || rc.Bottom <= rc.Top {
		return rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}
	}
	return rc
}

func getCursorPos() (int32, int32, bool) {
	var pt point
	r, _, _ := procGetCursorPos.Call(uintptr(unsafe.Pointer(&pt)))
	return pt.X, pt.Y, r != 0
}

func getIdleSeconds() float64 {
	var lii lastInputInfo
	lii.CbSize = uint32(unsafe.Sizeof(lii))
	r, _, _ := procGetLastInputInfo.Call(uintptr(unsafe.Pointer(&lii)))
	if r == 0 {
		return 0
	}
	nowTick, _, _ := procGetTickCount.Call()
	elapsed := uint32(nowTick) - lii.DwTime
	return float64(elapsed) / 1000.0
}

func createIconFromBGRA(bgra []byte, w, h int32) uintptr {
	n := int(w) * int(h) * 4
	if w <= 0 || h <= 0 || n <= 0 || len(bgra) < n {
		return 0
	}
	screenDC, _, _ := procGetDC.Call(0)
	if screenDC == 0 {
		return 0
	}
	defer procReleaseDC.Call(0, screenDC)

	var bi bitmapInfo
	bi.BmiHeader.BiSize = uint32(unsafe.Sizeof(bi.BmiHeader))
	bi.BmiHeader.BiWidth = w
	bi.BmiHeader.BiHeight = -h
	bi.BmiHeader.BiPlanes = 1
	bi.BmiHeader.BiBitCount = 32
	bi.BmiHeader.BiCompression = biRGB

	var bitsAddr uintptr
	hColor, _, _ := procCreateDIBSection.Call(
		screenDC,
		uintptr(unsafe.Pointer(&bi)),
		dibRGB,
		uintptr(unsafe.Pointer(&bitsAddr)),
		0,
		0,
	)
	if hColor == 0 || bitsAddr == 0 {
		if hColor != 0 {
			procDeleteObject.Call(hColor)
		}
		return 0
	}
	defer procDeleteObject.Call(hColor)

	procRtlMoveMemory.Call(bitsAddr, uintptr(unsafe.Pointer(&bgra[0])), uintptr(n))
	runtime.KeepAlive(bgra)

	// Real zero-initialized 1bpp word-aligned mask bitmap (never pass NULL to CreateBitmap).
	maskStride := ((int(w) + 15) / 16) * 2
	maskBits := make([]byte, maskStride*int(h))
	hMask, _, _ := procCreateBitmap.Call(
		uintptr(w),
		uintptr(h),
		1,
		1,
		uintptr(unsafe.Pointer(&maskBits[0])),
	)
	runtime.KeepAlive(maskBits)
	if hMask == 0 {
		return 0
	}
	defer procDeleteObject.Call(hMask)

	ii := iconInfo{
		FIcon:    1,
		HbmMask:  hMask,
		HbmColor: hColor,
	}
	hIcon, _, _ := procCreateIconIndirect.Call(uintptr(unsafe.Pointer(&ii)))
	runtime.KeepAlive(&ii)
	return hIcon
}

func openFolderInExplorer(dir string) {
	if dir == "" {
		return
	}
	verb := utf16Ptr("open")
	target := utf16Ptr(dir)
	procShellExecuteW.Call(
		0,
		uintptr(unsafe.Pointer(verb)),
		uintptr(unsafe.Pointer(target)),
		0,
		0,
		1, // SW_SHOWNORMAL
	)
	runtime.KeepAlive(verb)
	runtime.KeepAlive(target)
}

func playSoundFile(path string) {
	if path == "" {
		return
	}
	ext := strings.ToLower(filepath.Ext(path))
	if ext == ".wav" {
		u16, err := syscall.UTF16FromString(path)
		if err != nil || len(u16) == 0 {
			return
		}
		playSoundMu.Lock()
		playSoundBuf = u16
		procPlaySoundW.Call(
			uintptr(unsafe.Pointer(&playSoundBuf[0])),
			0,
			sndFilename|sndAsync|sndNoDefault,
		)
		playSoundMu.Unlock()
		return
	}
	// Non-WAV (.mp3 / .m4a / .aiff): use MCI asynchronously
	go func(p string) {
		mciMu.Lock()
		defer mciMu.Unlock()
		alias := "orbpet_sfx"
		mciSend("close " + alias)
		cmd := fmt.Sprintf(`open "%s" alias %s`, p, alias)
		if mciSend(cmd) == 0 {
			mciSend("play " + alias)
		}
	}(path)
}

func mciSend(cmd string) uintptr {
	ptr := utf16Ptr(cmd)
	r, _, _ := procMciSendStringW.Call(
		uintptr(unsafe.Pointer(ptr)),
		0,
		0,
		0,
	)
	runtime.KeepAlive(ptr)
	return r
}

func createUIFont(height int32, weight int32) uintptr {
	face := utf16Ptr("Microsoft YaHei UI")
	f, _, _ := procCreateFontW.Call(
		uintptr(uint32(height)),
		0, 0, 0,
		uintptr(weight),
		0, 0, 0,
		defaultCharset,
		0, 0, 0, 0,
		uintptr(unsafe.Pointer(face)),
	)
	runtime.KeepAlive(face)
	return f
}

func rgbColor(r, g, b byte) uintptr {
	return uintptr(uint32(r) | uint32(g)<<8 | uint32(b)<<16)
}
