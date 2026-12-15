//go:build windows

package main

import (
	"fmt"
	"image"
	"math"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"syscall"
	"time"
	"unsafe"

	"orbpet/core"
)

const (
	timerTickID      = 1
	timerHeartbeatID = 2
	trayIconID       = 1001
	wmTrayCallback   = wmApp + 1
	wmSmokeTimeout   = wmApp + 2

	btnCompleteID = 2001
	btnSnoozeID   = 2002
	btnSkipID     = 2003

	tickIntervalMS = 33 // ~30fps, matches 24fps sprite sheets while halving DWM load

	singleInstanceMutexName = "Local\\OrbPet_SingleInstance_Mutex"
	petClassName            = "OrbPetCanvasClass"
	cardClassName           = "OrbPetCardClass"
)

type winApp struct {
	hInst             uintptr
	petHWND           uintptr
	cardHWND          uintptr
	trayIcon          uintptr
	surface           layeredSurface
	classesRegistered bool
	cleaned           bool
	exiting           bool

	btnComplete uintptr
	btnSnooze   uintptr
	btnSkip     uintptr
	btnsVisible bool
	fontTitle   uintptr
	fontBody    uintptr

	registry  *core.SkinRegistry
	scheduler *core.ReminderScheduler
	engine    *core.PetEngine
	renderer  *core.SpriteRenderer
	sheet     *image.NRGBA
	sounds    map[string]string
	cfgPath   string

	chip  core.ColorChip
	scale float64

	// Re-entrancy & modal menu guards
	inTick   bool
	menuOpen bool

	// Mouse click vs drag state
	mouseDown    bool
	dragMoved    bool
	downScreenX  int32
	downScreenY  int32
	lastDragTime time.Time
	lastTickTime time.Time

	// Cached pet render state to skip redundant UpdateLayeredWindow calls
	hasRendered      bool
	lastRenderSkinID string
	lastRenderChip   core.ColorChip
	lastRenderX      int32
	lastRenderY      int32
	lastRenderW      int
	lastRenderH      int
	lastRenderRow    int
	lastRenderFrame  int
	lastRenderFacing bool
	lastRenderHoverY float64
	lastRenderAura   float64
	lastRenderHadFX  bool
	ulwCalls         int
	ulwFailures      int

	// Floating card desired state
	cardVisible    bool
	cardIsReminder bool
	cardTitle      string
	cardBody       string
	cardW          int32
	cardH          int32

	// Floating card cached Win32 state to avoid 60Hz DWM / region / repaint storm
	lastCardVisible     bool
	lastCardX           int32
	lastCardY           int32
	lastCardW           int32
	lastCardH           int32
	lastCardTitle       string
	lastCardBody        string
	lastCardIsReminder  bool
	lastRgnW            int32
	lastRgnH            int32
	cardRgnCalls        int
	cardInvalidateCalls int

	// Real Win32 --gui-smoketest telemetry
	smokeTest              bool
	smokeStart             time.Time
	smokeTicks             int
	smokeBubbleTriggered   bool
	smokeReminderTriggered bool
	smokeBaselineCaptured  bool
	smokeBaselineGDI       uint32
	smokeBaselineUser      uint32
	smokeFinalGDI          uint32
	smokeFinalUser         uint32
	smokeFinished          bool
	smokeTimedOut          bool
}

var app *winApp

func logFilePath() string {
	return filepath.Join(os.TempDir(), "orbpet.log")
}

func initLogFile() {
	p := logFilePath()
	if info, err := os.Stat(p); err == nil && info.Size() > 256*1024 {
		_ = os.WriteFile(p, nil, 0o644)
	}
}

func logLine(format string, args ...any) {
	f, err := os.OpenFile(logFilePath(), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		return
	}
	defer f.Close()
	ts := time.Now().Format("2006-01-02T15:04:05.000")
	_, _ = fmt.Fprintf(f, "%s [orbpet] %s\n", ts, fmt.Sprintf(format, args...))
}

func main() {
	smokeTest := false
	for _, arg := range os.Args[1:] {
		switch arg {
		case "--version", "-v":
			fmt.Printf("OrbPet %s (Windows Win32)\n", core.Version)
			return
		case "--selftest":
			os.Exit(runSelftest())
		case "--gui-smoketest":
			smokeTest = true
		}
	}

	enableDPIAwareness()
	if err := runGUI(smokeTest); err != nil {
		logLine("fatal error (smokeTest=%v): %v", smokeTest, err)
		if smokeTest {
			fmt.Fprintf(os.Stderr, "[gui-smoketest] FAIL: %v\n", err)
		} else {
			fmt.Fprintf(os.Stderr, "OrbPet error: %v\n", err)
			showErrorBox(
				"OrbPet 启动失败",
				fmt.Sprintf("OrbPet 启动遇到错误：\n\n%v\n\n日志路径：%s", err, logFilePath()),
			)
		}
		os.Exit(1)
	}
}

func runGUI(smokeTest bool) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()

	initLogFile()
	logLine("starting OrbPet v%s (smokeTest=%v)", core.Version, smokeTest)

	if !smokeTest {
		mutexH, alreadyExists, err := acquireSingleInstanceMutex(singleInstanceMutexName)
		if err != nil {
			logLine("warning: CreateMutexW failed: %v", err)
		} else if alreadyExists {
			logLine("another instance is already running; exiting cleanly")
			return nil
		} else if mutexH != 0 {
			defer closeHandle(mutexH)
		}
	}

	now := time.Now()
	assetsDir := core.ResolveAssetsDir()
	skinsDir := core.DefaultExternalSkinsDir()
	_ = os.MkdirAll(skinsDir, 0o755)
	logLine("assetsDir=%s skinsDir=%s", assetsDir, skinsDir)

	reg, err := core.LoadRegistry(assetsDir, skinsDir)
	if err != nil {
		return fmt.Errorf("load assets: %w", err)
	}

	cfgPath := core.ConfigFilePath()
	var settings core.UserSettings
	if smokeTest {
		settings = core.DefaultUserSettings(now)
		settings.Muted = true
	} else {
		settings = core.LoadSettings(cfgPath, now)
	}

	activeSpec := reg.ByID[settings.SkinID]
	if activeSpec == nil {
		activeSpec = reg.ByID[core.DefaultBuiltInSkinID]
	}
	if activeSpec == nil && len(reg.BuiltInSkins) > 0 {
		activeSpec = reg.BuiltInSkins[0]
	}
	if activeSpec == nil {
		return fmt.Errorf("no skins available")
	}
	settings.SkinID = activeSpec.ID

	sheet, err := core.LoadSpriteSheet(activeSpec.ImagePath)
	if err != nil {
		return fmt.Errorf("load sprite sheet: %w", err)
	}

	work := getWorkArea()
	bounds := core.WorkBounds{
		MinX: float64(work.Left),
		MinY: float64(work.Top),
		MaxX: float64(work.Right),
		MaxY: float64(work.Bottom),
	}

	a := &winApp{
		hInst:        getModuleHandle(),
		registry:     reg,
		scheduler:    core.NewReminderScheduler(settings, now),
		renderer:     core.NewSpriteRenderer(),
		sheet:        sheet,
		sounds:       core.ResolveSounds(reg.DefaultSoundsDir(), activeSpec.SoundsDir),
		cfgPath:      cfgPath,
		chip:         core.ParseColorChip(settings.ColorChip),
		scale:        settings.Scale,
		lastTickTime: now,
		smokeTest:    smokeTest,
		smokeStart:   now,
	}

	canvasW, canvasH := a.computeCanvasDims(activeSpec)
	eng := core.NewPetEngine(bounds, canvasW, canvasH, activeSpec, now.UnixNano())
	eng.Mode = core.MovementMode(settings.MovementMode)
	eng.Paused = settings.Paused
	eng.BondScore = settings.BondScore
	a.engine = eng
	app = a
	defer a.cleanup()

	if err := a.registerClasses(); err != nil {
		return err
	}
	if err := a.createWindows(); err != nil {
		return err
	}
	a.installTrayIcon()

	// Populate the layered surface BEFORE showing petHWND so it never flashes blank/uninitialized.
	a.renderPetFrame(true)
	procShowWindow.Call(a.petHWND, swShowNA)
	logLine("windows ready (petHWND=0x%x cardHWND=0x%x canvas=%dx%d ulwCalls=%d ulwFailures=%d)",
		a.petHWND, a.cardHWND, canvasW, canvasH, a.ulwCalls, a.ulwFailures)

	if !smokeTest {
		a.playSFX("greet")
	}

	if r, _, callErr := procSetTimer.Call(a.petHWND, timerTickID, tickIntervalMS, 0); r == 0 {
		return fmt.Errorf("SetTimer tick failed: %v", callErr)
	}
	if r, _, callErr := procSetTimer.Call(a.petHWND, timerHeartbeatID, 1000, 0); r == 0 {
		return fmt.Errorf("SetTimer heartbeat failed: %v", callErr)
	}

	var watchdogDone chan struct{}
	if smokeTest {
		watchdogDone = make(chan struct{})
		petHWND := a.petHWND
		go func() {
			select {
			case <-watchdogDone:
				return
			case <-time.After(15 * time.Second):
				procPostMessageW.Call(petHWND, wmSmokeTimeout, 0, 0)
			}
		}()
	}

	var m msg
	for {
		ret, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}

	if watchdogDone != nil {
		close(watchdogDone)
	}

	a.cleanup()

	if smokeTest {
		if a.smokeTimedOut {
			return fmt.Errorf("timed out waiting for WM_TIMER loop (ticks=%d)", a.smokeTicks)
		}
		if !a.smokeBaselineCaptured || !a.smokeFinished {
			return fmt.Errorf("smoketest exited early (ticks=%d baseline=%v finished=%v)",
				a.smokeTicks, a.smokeBaselineCaptured, a.smokeFinished)
		}
		if !a.smokeBubbleTriggered || !a.smokeReminderTriggered {
			return fmt.Errorf("smoketest did not exercise bubble/reminder cards (bubble=%v reminder=%v)",
				a.smokeBubbleTriggered, a.smokeReminderTriggered)
		}
		if a.ulwCalls <= 0 || a.ulwFailures != 0 {
			return fmt.Errorf("UpdateLayeredWindow check failed (calls=%d failures=%d)",
				a.ulwCalls, a.ulwFailures)
		}
		gdiDelta := int(a.smokeFinalGDI) - int(a.smokeBaselineGDI)
		if gdiDelta > 2 {
			return fmt.Errorf("GDI object leak detected: baseline=%d final=%d delta=%d (max 2)",
				a.smokeBaselineGDI, a.smokeFinalGDI, gdiDelta)
		}
		summary := fmt.Sprintf(
			"[gui-smoketest] PASS v%s ticks=%d ulwCalls=%d ulwFailures=%d rgnCalls=%d cardInvalidates=%d gdiStart=%d gdiEnd=%d gdiDelta=%d userStart=%d userEnd=%d",
			core.Version,
			a.smokeTicks,
			a.ulwCalls,
			a.ulwFailures,
			a.cardRgnCalls,
			a.cardInvalidateCalls,
			a.smokeBaselineGDI,
			a.smokeFinalGDI,
			gdiDelta,
			a.smokeBaselineUser,
			a.smokeFinalUser,
		)
		logLine("%s", summary)
		fmt.Println(summary)
	} else {
		logLine("shutdown complete (ulwCalls=%d ulwFailures=%d)", a.ulwCalls, a.ulwFailures)
	}

	return nil
}

func (a *winApp) registerClasses() error {
	cursor, _, _ := procLoadCursorW.Call(0, idcArrow)

	pClsName := utf16Ptr(petClassName)
	petCls := wndClassExW{
		CbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		Style:         csHRedraw | csVRedraw,
		LpfnWndProc:   syscall.NewCallback(petWndProc),
		HInstance:     a.hInst,
		HCursor:       cursor,
		LpszClassName: pClsName,
	}
	if r, _, callErr := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&petCls))); r == 0 {
		runtime.KeepAlive(pClsName)
		return fmt.Errorf("RegisterClassExW pet class failed: %v", callErr)
	}
	runtime.KeepAlive(pClsName)

	cClsName := utf16Ptr(cardClassName)
	cardCls := wndClassExW{
		CbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		Style:         csHRedraw | csVRedraw,
		LpfnWndProc:   syscall.NewCallback(cardWndProc),
		HInstance:     a.hInst,
		HCursor:       cursor,
		LpszClassName: cClsName,
	}
	if r, _, callErr := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&cardCls))); r == 0 {
		runtime.KeepAlive(cClsName)
		return fmt.Errorf("RegisterClassExW card class failed: %v", callErr)
	}
	runtime.KeepAlive(cClsName)

	a.classesRegistered = true
	return nil
}

func (a *winApp) createWindows() error {
	pCls := utf16Ptr(petClassName)
	pTitle := utf16Ptr("OrbPet")
	var callErr error
	a.petHWND, _, callErr = procCreateWindowExW.Call(
		wsExLayered|wsExTopmost|wsExToolWindow|wsExNoActivate,
		uintptr(unsafe.Pointer(pCls)),
		uintptr(unsafe.Pointer(pTitle)),
		wsPopup, // Created hidden; shown via swShowNA only after first UpdateLayeredWindow
		uintptr(int32(a.engine.X)),
		uintptr(int32(a.engine.Y)),
		uintptr(int32(a.engine.CanvasW)),
		uintptr(int32(a.engine.CanvasH)),
		0, 0, a.hInst, 0,
	)
	runtime.KeepAlive(pCls)
	runtime.KeepAlive(pTitle)
	if a.petHWND == 0 {
		return fmt.Errorf("CreateWindowExW pet window failed: %v", callErr)
	}

	a.fontTitle = createUIFont(-15, fwSemiBold)
	a.fontBody = createUIFont(-13, fwNormal)

	a.cardW = 296
	a.cardH = 128
	cCls := utf16Ptr(cardClassName)
	cTitle := utf16Ptr("OrbPetCard")
	a.cardHWND, _, callErr = procCreateWindowExW.Call(
		wsExTopmost|wsExToolWindow|wsExNoActivate,
		uintptr(unsafe.Pointer(cCls)),
		uintptr(unsafe.Pointer(cTitle)),
		wsPopup,
		0, 0, uintptr(a.cardW), uintptr(a.cardH),
		0, 0, a.hInst, 0,
	)
	runtime.KeepAlive(cCls)
	runtime.KeepAlive(cTitle)
	if a.cardHWND == 0 {
		return fmt.Errorf("CreateWindowExW card window failed: %v", callErr)
	}

	a.btnComplete = a.createCardButton("已完成", btnCompleteID, 14, 88, 76, 28)
	a.btnSnooze = a.createCardButton("稍后 10 分钟", btnSnoozeID, 98, 88, 104, 28)
	a.btnSkip = a.createCardButton("今日跳过", btnSkipID, 210, 88, 72, 28)
	return nil
}

func (a *winApp) createCardButton(label string, id uintptr, x, y, w, h int32) uintptr {
	cls := utf16Ptr("BUTTON")
	lbl := utf16Ptr(label)
	btn, _, _ := procCreateWindowExW.Call(
		0,
		uintptr(unsafe.Pointer(cls)),
		uintptr(unsafe.Pointer(lbl)),
		wsChild|bsPushBtn,
		uintptr(x), uintptr(y), uintptr(w), uintptr(h),
		a.cardHWND,
		id,
		a.hInst,
		0,
	)
	runtime.KeepAlive(cls)
	runtime.KeepAlive(lbl)
	if btn != 0 && a.fontBody != 0 {
		procSendMessageW.Call(btn, wmSetFont, a.fontBody, 1)
	}
	return btn
}

func (a *winApp) installTrayIcon() {
	iconBGRA := core.MakeTrayIconBGRA(a.sheet, a.engine.ActiveSkin, 32)
	a.trayIcon = createIconFromBGRA(iconBGRA, 32, 32)

	var nid notifyIconDataW
	nid.CbSize = uint32(unsafe.Sizeof(nid))
	nid.HWnd = a.petHWND
	nid.UID = trayIconID
	nid.UFlags = nifMsg | nifIcon | nifTip
	nid.UCallbackMessage = wmTrayCallback
	nid.HIcon = a.trayIcon
	tip, _ := syscall.UTF16FromString("OrbPet 桌面伙伴")
	copy(nid.SzTip[:], tip)

	procShellNotifyIconW.Call(nimAdd, uintptr(unsafe.Pointer(&nid)))
}

func (a *winApp) removeTrayIcon() {
	if a.petHWND != 0 {
		var nid notifyIconDataW
		nid.CbSize = uint32(unsafe.Sizeof(nid))
		nid.HWnd = a.petHWND
		nid.UID = trayIconID
		procShellNotifyIconW.Call(nimDelete, uintptr(unsafe.Pointer(&nid)))
	}
	if a.trayIcon != 0 {
		procDestroyIcon.Call(a.trayIcon)
		a.trayIcon = 0
	}
}

func (a *winApp) cleanup() {
	if a.cleaned {
		return
	}
	a.cleaned = true
	a.exiting = true

	if a.petHWND != 0 {
		procKillTimer.Call(a.petHWND, timerTickID)
		procKillTimer.Call(a.petHWND, timerHeartbeatID)
	}
	if !a.smokeTest && a.scheduler != nil && a.engine != nil {
		a.saveCurrentSettings()
	}
	a.removeTrayIcon()

	if a.cardHWND != 0 {
		procDestroyWindow.Call(a.cardHWND)
		a.cardHWND = 0
	}
	if a.petHWND != 0 {
		procDestroyWindow.Call(a.petHWND)
		a.petHWND = 0
	}

	a.surface.destroy()

	if a.fontTitle != 0 {
		procDeleteObject.Call(a.fontTitle)
		a.fontTitle = 0
	}
	if a.fontBody != 0 {
		procDeleteObject.Call(a.fontBody)
		a.fontBody = 0
	}
	if a.classesRegistered {
		pCls := utf16Ptr(petClassName)
		cCls := utf16Ptr(cardClassName)
		procUnregisterClassW.Call(uintptr(unsafe.Pointer(pCls)), a.hInst)
		procUnregisterClassW.Call(uintptr(unsafe.Pointer(cCls)), a.hInst)
		runtime.KeepAlive(pCls)
		runtime.KeepAlive(cCls)
		a.classesRegistered = false
	}
	if app == a {
		app = nil
	}
}

func (a *winApp) computeCanvasDims(spec *core.SkinSpec) (int, int) {
	sf := 1.0
	if spec != nil && spec.ScaleFactor > 0 {
		sf = spec.ScaleFactor
	}
	spritePx := int(math.Round(220.0 * a.scale * sf))
	if spritePx < 72 {
		spritePx = 72
	}
	if spritePx > 360 {
		spritePx = 360
	}
	canvas := spritePx + 56 // extra room for hover aura & particles
	return canvas, canvas
}

func (a *winApp) renderPetFrame(force bool) {
	spec := a.engine.ActiveSkin
	if spec == nil || a.sheet == nil || a.petHWND == 0 {
		return
	}
	cw := a.engine.CanvasW
	ch := a.engine.CanvasH
	x := int32(math.Round(a.engine.X))
	y := int32(math.Round(a.engine.Y))
	hasFX := len(a.engine.Sparks) > 0 || len(a.engine.Rings) > 0

	if !force && a.hasRendered &&
		spec.ID == a.lastRenderSkinID &&
		a.chip == a.lastRenderChip &&
		x == a.lastRenderX &&
		y == a.lastRenderY &&
		cw == a.lastRenderW &&
		ch == a.lastRenderH &&
		a.engine.Row == a.lastRenderRow &&
		a.engine.Frame == a.lastRenderFrame &&
		a.engine.FacingLeft == a.lastRenderFacing &&
		math.Abs(a.engine.HoverOffsetY-a.lastRenderHoverY) < 0.35 &&
		math.Abs(a.engine.AuraAlpha-a.lastRenderAura) < 0.02 &&
		!hasFX && !a.lastRenderHadFX {
		return
	}

	sw := cw - 56
	sh := ch - 56
	if sw < 48 {
		sw = cw
		sh = ch
	}

	bgra := a.renderer.RenderFrameBGRA(
		a.sheet,
		spec,
		a.engine.Row,
		a.engine.Frame,
		a.engine.FacingLeft,
		a.chip,
		cw,
		ch,
		sw,
		sh,
		a.engine.HoverOffsetY,
		a.engine.AuraAlpha,
		a.engine.Sparks,
		a.engine.Rings,
	)

	a.ulwCalls++
	if a.surface.update(a.petHWND, x, y, int32(cw), int32(ch), bgra) {
		a.hasRendered = true
		a.lastRenderSkinID = spec.ID
		a.lastRenderChip = a.chip
		a.lastRenderX = x
		a.lastRenderY = y
		a.lastRenderW = cw
		a.lastRenderH = ch
		a.lastRenderRow = a.engine.Row
		a.lastRenderFrame = a.engine.Frame
		a.lastRenderFacing = a.engine.FacingLeft
		a.lastRenderHoverY = a.engine.HoverOffsetY
		a.lastRenderAura = a.engine.AuraAlpha
		a.lastRenderHadFX = hasFX
	} else {
		a.ulwFailures++
	}
}

func (a *winApp) playSFX(key string) {
	if a.smokeTest || a.scheduler.Settings.Muted {
		return
	}
	if path, ok := a.sounds[key]; ok && path != "" {
		playSoundFile(path)
	}
}

func (a *winApp) saveCurrentSettings() {
	if a.smokeTest {
		return
	}
	s := a.scheduler.Settings
	if a.engine.ActiveSkin != nil {
		s.SkinID = a.engine.ActiveSkin.ID
	}
	s.ColorChip = string(a.chip)
	s.Scale = a.scale
	s.MovementMode = string(a.engine.Mode)
	s.Paused = a.engine.Paused
	s.BondScore = a.engine.BondScore
	a.scheduler.Settings = s
	_ = core.SaveSettings(a.cfgPath, s)
}

func (a *winApp) applySkin(spec *core.SkinSpec, playSwitchSound bool) {
	if spec == nil {
		return
	}
	sheet, err := core.LoadSpriteSheet(spec.ImagePath)
	if err != nil {
		return
	}
	a.sheet = sheet
	a.engine.ActiveSkin = spec
	a.engine.Row = 0
	a.engine.Frame = 0
	a.renderer.Clear()
	a.sounds = core.ResolveSounds(a.registry.DefaultSoundsDir(), spec.SoundsDir)

	cw, ch := a.computeCanvasDims(spec)
	a.engine.SetCanvasSize(cw, ch)
	a.engine.SpawnRing(false)
	a.renderPetFrame(true)
	if playSwitchSound {
		a.playSFX("switch")
	}
	a.saveCurrentSettings()
}

func (a *winApp) reloadSkins() {
	a.registry.ScanExternalSkins()
	curID := ""
	if a.engine.ActiveSkin != nil {
		curID = a.engine.ActiveSkin.ID
	}
	next := a.registry.ByID[curID]
	if next == nil {
		next = a.registry.ByID[core.DefaultBuiltInSkinID]
	}
	if next == nil && len(a.registry.BuiltInSkins) > 0 {
		next = a.registry.BuiltInSkins[0]
	}
	if next != nil {
		a.applySkin(next, true)
		msg := fmt.Sprintf("皮肤已重载：共 %d 款外观 ✨", len(a.registry.AllSkins()))
		a.engine.ShowBubble(msg, 3500*time.Millisecond, time.Now())
		a.syncCardWindow()
	}
}

func (a *winApp) setCardButtonsVisible(visible bool) {
	if visible == a.btnsVisible {
		return
	}
	cmd := uintptr(swHide)
	if visible {
		cmd = swShowNoAct
	}
	procShowWindow.Call(a.btnComplete, cmd)
	procShowWindow.Call(a.btnSnooze, cmd)
	procShowWindow.Call(a.btnSkip, cmd)
	a.btnsVisible = visible
}

func (a *winApp) showReminderCard(kind core.ReminderKind) {
	var dlg *core.SkinDialogue
	if a.engine.ActiveSkin != nil {
		dlg = a.engine.ActiveSkin.Dialogue
	}
	a.cardIsReminder = true
	a.cardTitle = core.ResolveReminderTitle(dlg, kind)
	a.cardBody = core.ResolveReminderBody(dlg, kind)
	a.cardW = 296
	a.cardH = 128
	a.cardVisible = true

	a.setCardButtonsVisible(true)
	a.positionAndShowCard()
	a.playSFX(kind.SoundKey())
}

func (a *winApp) syncCardWindow() {
	if a.scheduler.Active != nil {
		if !a.cardVisible || !a.cardIsReminder {
			a.showReminderCard(*a.scheduler.Active)
		} else {
			a.positionAndShowCard()
		}
		return
	}

	if a.engine.BubbleText != "" {
		a.cardIsReminder = false
		a.cardTitle = ""
		a.cardBody = a.engine.BubbleText
		a.cardW = 264
		a.cardH = 66
		a.cardVisible = true
		a.setCardButtonsVisible(false)
		a.positionAndShowCard()
		return
	}

	if a.cardVisible || a.lastCardVisible {
		a.cardVisible = false
		a.lastCardVisible = false
		procShowWindow.Call(a.cardHWND, swHide)
	}
}

func (a *winApp) positionAndShowCard() {
	if a.cardHWND == 0 {
		return
	}
	workLeft := int32(a.engine.Bounds.MinX)
	workTop := int32(a.engine.Bounds.MinY)
	workRight := int32(a.engine.Bounds.MaxX)
	workBottom := int32(a.engine.Bounds.MaxY)
	if workRight <= workLeft || workBottom <= workTop {
		work := getWorkArea()
		workLeft = work.Left
		workTop = work.Top
		workRight = work.Right
		workBottom = work.Bottom
	}

	x := int32(math.Round(a.engine.X)) + int32(a.engine.CanvasW)/2 - a.cardW/2
	y := int32(math.Round(a.engine.Y)) - a.cardH - 8
	if y < workTop+8 {
		y = int32(math.Round(a.engine.Y)) + int32(a.engine.CanvasH) + 8
	}
	if x < workLeft+8 {
		x = workLeft + 8
	}
	if x+a.cardW > workRight-8 {
		x = workRight - a.cardW - 8
	}
	if y+a.cardH > workBottom-8 {
		y = workBottom - a.cardH - 8
	}

	// Only recreate the rounded window region when card dimensions actually change.
	if a.cardW != a.lastRgnW || a.cardH != a.lastRgnH {
		rgn, _, _ := procCreateRoundRectRgn.Call(0, 0, uintptr(a.cardW+1), uintptr(a.cardH+1), 16, 16)
		if rgn != 0 {
			if r, _, _ := procSetWindowRgn.Call(a.cardHWND, rgn, 1); r == 0 {
				procDeleteObject.Call(rgn)
			} else {
				a.lastRgnW = a.cardW
				a.lastRgnH = a.cardH
				a.cardRgnCalls++
			}
		}
	}

	visChanged := !a.lastCardVisible
	sizeChanged := a.cardW != a.lastCardW || a.cardH != a.lastCardH
	dx := x - a.lastCardX
	if dx < 0 {
		dx = -dx
	}
	dy := y - a.lastCardY
	if dy < 0 {
		dy = -dy
	}
	posChanged := dx >= 1 || dy >= 1
	contentChanged := a.cardTitle != a.lastCardTitle ||
		a.cardBody != a.lastCardBody ||
		a.cardIsReminder != a.lastCardIsReminder ||
		sizeChanged

	if visChanged {
		procSetWindowPos.Call(
			a.cardHWND,
			hwndTopmost,
			uintptr(x), uintptr(y),
			uintptr(a.cardW), uintptr(a.cardH),
			swpNoAct|swpShowWin,
		)
	} else if sizeChanged {
		procSetWindowPos.Call(
			a.cardHWND,
			0,
			uintptr(x), uintptr(y),
			uintptr(a.cardW), uintptr(a.cardH),
			swpNoZOrder|swpNoAct,
		)
	} else if posChanged {
		procSetWindowPos.Call(
			a.cardHWND,
			0,
			uintptr(x), uintptr(y),
			0, 0,
			swpNoZOrder|swpNoAct|swpNoSize,
		)
	}

	if contentChanged || visChanged {
		procInvalidateRect.Call(a.cardHWND, 0, 1)
		a.cardInvalidateCalls++
	}

	a.lastCardVisible = true
	a.lastCardX = x
	a.lastCardY = y
	a.lastCardW = a.cardW
	a.lastCardH = a.cardH
	a.lastCardTitle = a.cardTitle
	a.lastCardBody = a.cardBody
	a.lastCardIsReminder = a.cardIsReminder
}

func (a *winApp) onTick() {
	if a.inTick || a.menuOpen || a.exiting {
		return
	}
	a.inTick = true
	defer func() { a.inTick = false }()

	now := time.Now()
	dt := now.Sub(a.lastTickTime).Seconds()
	a.lastTickTime = now

	if cx, cy, ok := getCursorPos(); ok {
		a.engine.SetCursor(float64(cx), float64(cy))
	}

	a.engine.Step(dt, now)
	a.renderPetFrame(false)
	a.syncCardWindow()

	if a.smokeTest {
		a.smokeTicks++
		if a.smokeTicks == 1 && !a.smokeBubbleTriggered {
			a.smokeBubbleTriggered = true
			a.engine.ShowBubble("OrbPet GUI smoketest 巡航中 ✨", 450*time.Millisecond, now)
			a.syncCardWindow()
		}
		if a.smokeTicks == 5 && !a.smokeBaselineCaptured {
			a.smokeBaselineGDI = getGuiResources(grGDIObjects)
			a.smokeBaselineUser = getGuiResources(grUserObjects)
			a.smokeBaselineCaptured = true
		}
		if a.smokeTicks == 16 && !a.smokeReminderTriggered {
			a.smokeReminderTriggered = true
			a.scheduler.TriggerNow(core.ReminderWater, now)
			a.showReminderCard(core.ReminderWater)
		}
		if !a.smokeFinished && a.smokeBaselineCaptured && a.smokeReminderTriggered &&
			((now.Sub(a.smokeStart) >= 1200*time.Millisecond && a.smokeTicks >= 20) || a.smokeTicks >= 45) {
			a.smokeFinalGDI = getGuiResources(grGDIObjects)
			a.smokeFinalUser = getGuiResources(grUserObjects)
			a.smokeFinished = true
			procPostQuitMessage.Call(0)
		}
	}
}

func (a *winApp) onHeartbeat() {
	if a.menuOpen || a.exiting {
		return
	}
	now := time.Now()
	work := getWorkArea()
	a.engine.SetBounds(core.WorkBounds{
		MinX: float64(work.Left),
		MinY: float64(work.Top),
		MaxX: float64(work.Right),
		MaxY: float64(work.Bottom),
	})

	if a.smokeTest {
		return
	}

	idle := getIdleSeconds()
	prevSleepy := a.engine.Sleepy
	a.engine.UpdateWorkContext(idle, now.Hour(), now)
	if !prevSleepy && a.engine.Sleepy {
		a.playSFX("sleep")
	}

	if kind, due := a.scheduler.CheckDue(now); due {
		a.showReminderCard(kind)
	}
}

func (a *winApp) showContextMenu() {
	if a.menuOpen || a.exiting {
		return
	}
	now := time.Now()
	a.scheduler.SyncToday(now)

	root, _, _ := procCreatePopupMenu.Call()
	if root == 0 {
		return
	}
	defer procDestroyMenu.Call(root)

	actions := make(map[uintptr]func())
	nextCmd := uintptr(3000)
	addItem := func(menu uintptr, label string, checked bool, disabled bool, fn func()) {
		flags := uintptr(mfString)
		if checked {
			flags |= mfChecked
		}
		if disabled {
			flags |= mfGrayed | mfDisabled
		}
		cmd := uintptr(0)
		if fn != nil {
			cmd = nextCmd
			nextCmd++
			actions[cmd] = fn
		}
		ptr := utf16Ptr(label)
		procAppendMenuW.Call(menu, flags, cmd, uintptr(unsafe.Pointer(ptr)))
		runtime.KeepAlive(ptr)
	}
	addSep := func(menu uintptr) {
		procAppendMenuW.Call(menu, mfSeparator, 0, 0)
	}
	addSub := func(parent uintptr, label string, sub uintptr) {
		ptr := utf16Ptr(label)
		procAppendMenuW.Call(parent, mfPopup|mfString, sub, uintptr(unsafe.Pointer(ptr)))
		runtime.KeepAlive(ptr)
	}

	curName := ""
	curID := ""
	if a.engine.ActiveSkin != nil {
		curName = a.engine.ActiveSkin.Name
		curID = a.engine.ActiveSkin.ID
	}

	addItem(root, fmt.Sprintf("OrbPet · %s (%s)", curName, a.chip.Title()), false, true, nil)
	addItem(root, fmt.Sprintf("今日打卡：💧 喝水 %d 次  ｜  🧍 起身 %d 次",
		a.scheduler.Settings.WaterCountToday, a.scheduler.Settings.StandupCountToday), false, true, nil)
	addSep(root)

	addItem(root, "自由漫游", !a.engine.Paused && a.engine.Mode == core.ModeRoam, false, func() {
		a.engine.SetMovementMode(core.ModeRoam, time.Now())
		a.saveCurrentSettings()
	})
	addItem(root, "跟随鼠标", !a.engine.Paused && a.engine.Mode == core.ModeFollow, false, func() {
		a.engine.SetMovementMode(core.ModeFollow, time.Now())
		a.playSFX("greet")
		a.syncCardWindow()
		a.saveCurrentSettings()
	})
	addItem(root, "暂停漫游", a.engine.Paused, false, func() {
		a.engine.Paused = !a.engine.Paused
		a.saveCurrentSettings()
	})
	addSep(root)

	// 外观与皮肤
	skinsMenu, _, _ := procCreatePopupMenu.Call()
	builtInMenu, _, _ := procCreatePopupMenu.Call()
	for _, spec := range a.registry.BuiltInSkins {
		sp := spec
		addItem(builtInMenu, sp.Name, sp.ID == curID, false, func() {
			a.applySkin(sp, true)
		})
	}
	addSub(skinsMenu, fmt.Sprintf("内置外观 (%d)", len(a.registry.BuiltInSkins)), builtInMenu)

	extMenu, _, _ := procCreatePopupMenu.Call()
	if len(a.registry.ExternalSkins) == 0 {
		addItem(extMenu, "暂无自定义皮肤（放入皮肤文件夹后重载）", false, true, nil)
	} else {
		var standalone []*core.SkinSpec
		var ungrouped []*core.SkinSpec
		groupedMap := make(map[string][]*core.SkinSpec)
		var groupOrder []string

		for _, sp := range a.registry.ExternalSkins {
			if sp.PackID != "" {
				continue
			}
			standalone = append(standalone, sp)
			if sp.GroupID == "" {
				ungrouped = append(ungrouped, sp)
			} else {
				if _, exists := groupedMap[sp.GroupID]; !exists {
					groupOrder = append(groupOrder, sp.GroupID)
				}
				groupedMap[sp.GroupID] = append(groupedMap[sp.GroupID], sp)
			}
		}

		for _, sp := range ungrouped {
			s := sp
			addItem(extMenu, s.Name, s.ID == curID, false, func() { a.applySkin(s, true) })
		}
		for _, g := range groupOrder {
			list := groupedMap[g]
			gSub, _, _ := procCreatePopupMenu.Call()
			for _, sp := range list {
				s := sp
				addItem(gSub, s.Name, s.ID == curID, false, func() { a.applySkin(s, true) })
			}
			addSub(extMenu, fmt.Sprintf("%s (%d)", g, len(list)), gSub)
		}

		if len(standalone) > 0 && len(a.registry.ExternalPacks) > 0 {
			addSep(extMenu)
		}

		for _, pack := range a.registry.ExternalPacks {
			var packSkins []*core.SkinSpec
			for _, sid := range pack.SkinIDs {
				if sp := a.registry.ByID[sid]; sp != nil {
					packSkins = append(packSkins, sp)
				}
			}
			if len(packSkins) == 0 {
				continue
			}

			packSub, _, _ := procCreatePopupMenu.Call()
			type groupBucket struct {
				title string
				skins []*core.SkinSpec
			}
			var buckets []groupBucket
			knownGroups := make(map[string]bool)
			for _, g := range pack.Groups {
				knownGroups[g.ID] = true
				var members []*core.SkinSpec
				for _, sp := range packSkins {
					if sp.GroupID == g.ID {
						members = append(members, sp)
					}
				}
				if len(members) > 0 {
					buckets = append(buckets, groupBucket{title: g.Title, skins: members})
				}
			}
			extraMap := make(map[string][]*core.SkinSpec)
			var extraKeys []string
			for _, sp := range packSkins {
				if sp.GroupID != "" && !knownGroups[sp.GroupID] {
					if _, ok := extraMap[sp.GroupID]; !ok {
						extraKeys = append(extraKeys, sp.GroupID)
					}
					extraMap[sp.GroupID] = append(extraMap[sp.GroupID], sp)
				}
			}
			sort.Strings(extraKeys)
			for _, gid := range extraKeys {
				buckets = append(buckets, groupBucket{title: gid, skins: extraMap[gid]})
			}
			var ungroupedPack []*core.SkinSpec
			for _, sp := range packSkins {
				if sp.GroupID == "" {
					ungroupedPack = append(ungroupedPack, sp)
				}
			}

			if len(buckets) > 1 {
				for _, b := range buckets {
					gSub, _, _ := procCreatePopupMenu.Call()
					for _, sp := range b.skins {
						s := sp
						addItem(gSub, s.Name, s.ID == curID, false, func() { a.applySkin(s, true) })
					}
					addSub(packSub, fmt.Sprintf("%s (%d)", b.title, len(b.skins)), gSub)
				}
				if len(ungroupedPack) > 0 {
					addSep(packSub)
					for _, sp := range ungroupedPack {
						s := sp
						addItem(packSub, s.Name, s.ID == curID, false, func() { a.applySkin(s, true) })
					}
				}
			} else {
				for _, sp := range packSkins {
					s := sp
					addItem(packSub, s.Name, s.ID == curID, false, func() { a.applySkin(s, true) })
				}
			}

			addSub(extMenu, fmt.Sprintf("%s (%d)", pack.Name, len(packSkins)), packSub)
		}
	}
	addSub(skinsMenu, fmt.Sprintf("自定义皮肤 (%d)", len(a.registry.ExternalSkins)), extMenu)
	addSep(skinsMenu)
	addItem(skinsMenu, "打开皮肤文件夹…", false, false, func() {
		_ = os.MkdirAll(a.registry.ExternalSkinsDir, 0o755)
		openFolderInExplorer(a.registry.ExternalSkinsDir)
	})
	addItem(skinsMenu, "重新加载皮肤", false, false, func() {
		a.reloadSkins()
	})
	addSub(root, fmt.Sprintf("外观与皮肤 (共 %d 款)", len(a.registry.AllSkins())), skinsMenu)

	// 主题配色
	chipMenu, _, _ := procCreatePopupMenu.Call()
	for _, c := range core.AllColorChips() {
		chip := c
		addItem(chipMenu, chip.Title(), chip == a.chip, false, func() {
			a.chip = chip
			a.renderer.Clear()
			a.renderPetFrame(true)
			a.playSFX("switch")
			a.saveCurrentSettings()
		})
	}
	addSub(root, fmt.Sprintf("主题配色 (%s)", a.chip.Title()), chipMenu)

	// 体型大小
	sizeMenu, _, _ := procCreatePopupMenu.Call()
	for _, p := range core.ScalePresets {
		preset := p
		addItem(sizeMenu, preset.Label, math.Abs(a.scale-preset.Value) < 0.035, false, func() {
			a.scale = preset.Value
			cw, ch := a.computeCanvasDims(a.engine.ActiveSkin)
			a.engine.SetCanvasSize(cw, ch)
			a.renderPetFrame(true)
			a.saveCurrentSettings()
		})
	}
	addSub(root, "体型大小", sizeMenu)
	addSep(root)

	// 健康提醒
	addItem(root, "立即提醒喝水 💧", false, false, func() {
		a.scheduler.TriggerNow(core.ReminderWater, time.Now())
		a.showReminderCard(core.ReminderWater)
	})
	addItem(root, "立即提醒起身 🧍", false, false, func() {
		a.scheduler.TriggerNow(core.ReminderStandup, time.Now())
		a.showReminderCard(core.ReminderStandup)
	})

	healthMenu, _, _ := procCreatePopupMenu.Call()
	waterSub, _, _ := procCreatePopupMenu.Call()
	for _, m := range core.ReminderIntervalOptions {
		mins := m
		addItem(waterSub, fmt.Sprintf("%d 分钟", mins), a.scheduler.Settings.WaterIntervalMin == mins, false, func() {
			a.scheduler.SetWaterInterval(mins, time.Now())
			a.saveCurrentSettings()
		})
	}
	addSub(healthMenu, fmt.Sprintf("喝水间隔 (%d 分钟)", a.scheduler.Settings.WaterIntervalMin), waterSub)

	standSub, _, _ := procCreatePopupMenu.Call()
	for _, m := range core.ReminderIntervalOptions {
		mins := m
		addItem(standSub, fmt.Sprintf("%d 分钟", mins), a.scheduler.Settings.StandupIntervalMin == mins, false, func() {
			a.scheduler.SetStandupInterval(mins, time.Now())
			a.saveCurrentSettings()
		})
	}
	addSub(healthMenu, fmt.Sprintf("起身间隔 (%d 分钟)", a.scheduler.Settings.StandupIntervalMin), standSub)
	addSep(healthMenu)
	addItem(healthMenu, "暂停健康提醒", a.scheduler.Settings.RemindersPaused, false, func() {
		a.scheduler.SetPaused(!a.scheduler.Settings.RemindersPaused)
		a.syncCardWindow()
		a.saveCurrentSettings()
	})
	addSub(root, "健康提醒设置", healthMenu)

	addItem(root, "静音音效", a.scheduler.Settings.Muted, false, func() {
		a.scheduler.Settings.Muted = !a.scheduler.Settings.Muted
		a.saveCurrentSettings()
	})
	addSep(root)
	addItem(root, "退出", false, false, func() {
		procPostQuitMessage.Call(0)
	})

	a.menuOpen = true
	cx, cy, _ := getCursorPos()
	procSetForegroundWindow.Call(a.petHWND)
	cmd, _, _ := procTrackPopupMenu.Call(
		root,
		tpmRightButton|tpmReturnCmd|tpmSuppressNotify,
		uintptr(cx),
		uintptr(cy),
		0,
		a.petHWND,
		0,
	)
	procPostMessageW.Call(a.petHWND, 0, 0, 0)
	a.menuOpen = false
	a.lastTickTime = time.Now()

	if fn, ok := actions[cmd]; ok && fn != nil {
		fn()
	}
}

func petWndProc(hwnd, uMsg, wParam, lParam uintptr) uintptr {
	if app == nil {
		r, _, _ := procDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
		return r
	}
	switch uMsg {
	case wmTimer:
		if wParam == timerTickID {
			app.onTick()
		} else if wParam == timerHeartbeatID {
			app.onHeartbeat()
		}
		return 0

	case wmSmokeTimeout:
		if app.smokeTest {
			app.smokeTimedOut = true
			procPostQuitMessage.Call(0)
		}
		return 0

	case wmLButtonDown:
		cx, cy, _ := getCursorPos()
		app.mouseDown = true
		app.dragMoved = false
		app.downScreenX = cx
		app.downScreenY = cy
		app.lastDragTime = time.Now()
		procSetCapture.Call(hwnd)
		return 0

	case wmMouseMove:
		if app.mouseDown {
			cx, cy, _ := getCursorPos()
			dx := cx - app.downScreenX
			dy := cy - app.downScreenY
			if !app.dragMoved && (dx*dx+dy*dy) >= 36 {
				app.dragMoved = true
				app.engine.OnDragStart(float64(app.downScreenX), float64(app.downScreenY))
			}
			if app.dragMoved {
				now := time.Now()
				dt := now.Sub(app.lastDragTime).Seconds()
				app.lastDragTime = now
				app.engine.OnDragMove(float64(cx), float64(cy), dt)
				app.renderPetFrame(false)
			}
		}
		return 0

	case wmLButtonUp:
		if app.mouseDown {
			app.mouseDown = false
			procReleaseCapture.Call()
			now := time.Now()
			if app.dragMoved {
				app.engine.OnDragEnd(now)
			} else {
				app.engine.OnLeftClick(now)
				app.playSFX("greet")
				app.syncCardWindow()
				app.saveCurrentSettings()
			}
		}
		return 0

	case wmRButtonUp:
		app.showContextMenu()
		return 0

	case wmTrayCallback:
		switch lParam & 0xFFFF {
		case wmRButtonUp:
			app.showContextMenu()
		case wmLButtonUp:
			app.engine.OnLeftClick(time.Now())
			app.playSFX("greet")
			app.syncCardWindow()
		}
		return 0

	case wmDestroy:
		if !app.exiting {
			procPostQuitMessage.Call(0)
		}
		return 0
	}

	r, _, _ := procDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
	return r
}

func cardWndProc(hwnd, uMsg, wParam, lParam uintptr) uintptr {
	if app == nil {
		r, _, _ := procDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
		return r
	}
	switch uMsg {
	case wmEraseBkgnd:
		return 1

	case wmPaint:
		var ps paintStruct
		hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		if hdc != 0 {
			var rc rect
			procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&rc)))

			bgBrush, _, _ := procCreateSolidBrush.Call(rgbColor(24, 28, 38))
			borderPen, _, _ := procCreatePen.Call(psSolid, 1, rgbColor(90, 175, 235))
			oldBrush, _, _ := procSelectObject.Call(hdc, bgBrush)
			oldPen, _, _ := procSelectObject.Call(hdc, borderPen)
			procRoundRect.Call(hdc, 0, 0, uintptr(rc.Right), uintptr(rc.Bottom), 16, 16)
			procSelectObject.Call(hdc, oldBrush)
			procSelectObject.Call(hdc, oldPen)
			procDeleteObject.Call(bgBrush)
			procDeleteObject.Call(borderPen)

			procSetBkMode.Call(hdc, transparentBk)

			if app.cardIsReminder {
				procSetTextColor.Call(hdc, rgbColor(145, 225, 255))
				oldFont, _, _ := procSelectObject.Call(hdc, app.fontTitle)
				titleRc := rect{Left: 14, Top: 12, Right: rc.Right - 14, Bottom: 36}
				tPtr := utf16Ptr(app.cardTitle)
				procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(tPtr)), ^uintptr(0), uintptr(unsafe.Pointer(&titleRc)), dtLeft|dtNoPrefix)
				runtime.KeepAlive(tPtr)

				procSetTextColor.Call(hdc, rgbColor(236, 242, 248))
				procSelectObject.Call(hdc, app.fontBody)
				bodyRc := rect{Left: 14, Top: 38, Right: rc.Right - 14, Bottom: 82}
				bPtr := utf16Ptr(app.cardBody)
				procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(bPtr)), ^uintptr(0), uintptr(unsafe.Pointer(&bodyRc)), dtLeft|dtWordBreak|dtNoPrefix)
				runtime.KeepAlive(bPtr)
				if oldFont != 0 {
					procSelectObject.Call(hdc, oldFont)
				}
			} else {
				procSetTextColor.Call(hdc, rgbColor(242, 247, 252))
				oldFont, _, _ := procSelectObject.Call(hdc, app.fontBody)
				bodyRc := rect{Left: 14, Top: 14, Right: rc.Right - 14, Bottom: rc.Bottom - 10}
				bPtr := utf16Ptr(app.cardBody)
				procDrawTextW.Call(hdc, uintptr(unsafe.Pointer(bPtr)), ^uintptr(0), uintptr(unsafe.Pointer(&bodyRc)), dtLeft|dtWordBreak|dtNoPrefix)
				runtime.KeepAlive(bPtr)
				if oldFont != 0 {
					procSelectObject.Call(hdc, oldFont)
				}
			}

			procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
		}
		return 0

	case wmCommand:
		cmdID := wParam & 0xFFFF
		now := time.Now()
		switch cmdID {
		case btnCompleteID:
			if kind, ok := app.scheduler.CompleteActive(now); ok {
				app.engine.BondScore += 2
				app.engine.SpawnSparks(core.SparkStar, 10)
				app.engine.SpawnRing(true)
				app.playSFX("cheer")
				if kind == core.ReminderWater {
					app.engine.ShowBubble(fmt.Sprintf("喝水打卡 +1！今天已喝水 %d 次 💧", app.scheduler.Settings.WaterCountToday), 3500*time.Millisecond, now)
				} else {
					app.engine.ShowBubble(fmt.Sprintf("起身打卡 +1！今天已起身 %d 次 🧍", app.scheduler.Settings.StandupCountToday), 3500*time.Millisecond, now)
				}
				app.saveCurrentSettings()
				app.syncCardWindow()
			}
			return 0

		case btnSnoozeID:
			if _, ok := app.scheduler.SnoozeActive(now, 10*time.Minute); ok {
				app.engine.ShowBubble("好的，10 分钟后再提醒你哦~", 2500*time.Millisecond, now)
				app.syncCardWindow()
			}
			return 0

		case btnSkipID:
			if _, ok := app.scheduler.SkipToday(now); ok {
				app.engine.ShowBubble("今天这项提醒已跳过，注意照顾好自己 ✨", 2500*time.Millisecond, now)
				app.saveCurrentSettings()
				app.syncCardWindow()
			}
			return 0
		}
	}

	r, _, _ := procDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
	return r
}
