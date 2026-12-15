package core

import (
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func repoAssetsDir(t *testing.T) string {
	t.Helper()
	// windows/core -> ../../assets
	dir, err := filepath.Abs(filepath.Join("..", "..", "assets"))
	if err != nil {
		t.Fatalf("resolve assets dir: %v", err)
	}
	if _, err := os.Stat(filepath.Join(dir, "sprites", "catalog.json")); err != nil {
		t.Fatalf("built-in catalog not found at %s: %v", dir, err)
	}
	return dir
}

func writeSyntheticSheet(t *testing.T, path string, cellSize, cols, rows int, drawShadow bool) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}
	w := cellSize * cols
	h := cellSize * rows
	img := image.NewNRGBA(image.Rect(0, 0, w, h))

	for r := 0; r < rows; r++ {
		for c := 0; c < cols; c++ {
			ox := c * cellSize
			oy := r * cellSize
			// Bright colored orb centered in upper/middle cell
			cx := cellSize / 2
			cy := int(float64(cellSize) * 0.42)
			rad := int(float64(cellSize) * 0.24)
			for y := cy - rad; y <= cy+rad; y++ {
				for x := cx - rad; x <= cx+rad; x++ {
					dx := x - cx
					dy := y - cy
					if dx*dx+dy*dy <= rad*rad {
						img.SetNRGBA(ox+x, oy+y, color.NRGBA{R: 120, G: 200, B: 250, A: 255})
					}
				}
			}
			// Optional disconnected dark oval ground shadow in bottom band
			if drawShadow {
				scy := int(float64(cellSize) * 0.80)
				rx := int(float64(cellSize) * 0.16)
				ry := int(float64(cellSize) * 0.05)
				for y := scy - ry; y <= scy+ry; y++ {
					for x := cx - rx; x <= cx+rx; x++ {
						nx := float64(x-cx) / float64(rx)
						ny := float64(y-scy) / float64(ry)
						if nx*nx+ny*ny <= 1.0 {
							img.SetNRGBA(ox+x, oy+y, color.NRGBA{R: 28, G: 30, B: 32, A: 200})
						}
					}
				}
			}
		}
	}

	f, err := os.Create(path)
	if err != nil {
		t.Fatalf("create png: %v", err)
	}
	defer f.Close()
	if err := png.Encode(f, img); err != nil {
		t.Fatalf("encode png: %v", err)
	}
}

func TestBuiltInCatalogAndSounds(t *testing.T) {
	assetsDir := repoAssetsDir(t)
	emptySkinsDir := t.TempDir()

	reg, err := LoadRegistry(assetsDir, emptySkinsDir)
	if err != nil {
		t.Fatalf("LoadRegistry failed: %v", err)
	}
	if len(reg.BuiltInSkins) != 2 {
		t.Fatalf("expected 2 built-in skins, got %d", len(reg.BuiltInSkins))
	}
	for _, want := range []string{"starlight_orb", "aurora_prism"} {
		spec, ok := reg.ByID[want]
		if !ok {
			t.Fatalf("missing built-in skin %q", want)
		}
		if !spec.IsBuiltIn || spec.CellSize != 256 || spec.Cols != 24 || spec.Rows != 6 {
			t.Fatalf("unexpected spec for %s: %+v", want, spec)
		}
		sheet, err := LoadSpriteSheet(spec.ImagePath)
		if err != nil {
			t.Fatalf("LoadSpriteSheet(%s): %v", want, err)
		}
		if sheet.Bounds().Dx() != 256*24 || sheet.Bounds().Dy() != 256*6 {
			t.Fatalf("unexpected dimensions for %s: %v", want, sheet.Bounds())
		}
	}

	sounds := ResolveSounds(reg.DefaultSoundsDir(), "")
	if len(sounds) != len(SoundKeys) {
		t.Fatalf("expected %d built-in sounds, got %d (%v)", len(SoundKeys), len(sounds), sounds)
	}
	for _, k := range SoundKeys {
		if sounds[k] == "" {
			t.Fatalf("missing built-in sound %q", k)
		}
	}
}

func TestExternalStandaloneAndMultiSkinPack(t *testing.T) {
	assetsDir := repoAssetsDir(t)
	skinsDir := t.TempDir()

	// 1. Standalone single-row skin with stripGroundShadow & custom sound & dialogue
	soloDir := filepath.Join(skinsDir, "pixel_buddy")
	writeSyntheticSheet(t, filepath.Join(soloDir, "spritesheet.png"), 128, 4, 1, true)
	if err := os.MkdirAll(filepath.Join(soloDir, "sounds"), 0o755); err != nil {
		t.Fatal(err)
	}
	customGreet := filepath.Join(soloDir, "sounds", "greet.wav")
	if err := os.WriteFile(customGreet, []byte("RIFFmockwav"), 0o644); err != nil {
		t.Fatal(err)
	}
	soloManifest := `{
  "id": "pixel_buddy",
  "name": "像素伙伴",
  "image": "spritesheet.png",
  "cellSize": 128,
  "cols": 4,
  "rows": 1,
  "fps": 12,
  "scaleFactor": 0.9,
  "stripGroundShadow": true,
  "dialogue": {
    "roam": ["像素伙伴巡航中~"],
    "waterTitle": "💧 像素补水站"
  }
}`
	if err := os.WriteFile(filepath.Join(soloDir, "skin.json"), []byte(soloManifest), 0o644); err != nil {
		t.Fatal(err)
	}

	// 2. Multi-skin pack with 2 groups + pack-level dialogue + skin-level override + pack sounds
	packDir := filepath.Join(skinsDir, "cosmos_pack")
	writeSyntheticSheet(t, filepath.Join(packDir, "sprites", "alpha.png"), 128, 6, 1, false)
	writeSyntheticSheet(t, filepath.Join(packDir, "sprites", "beta.png"), 128, 6, 2, false)
	if err := os.MkdirAll(filepath.Join(packDir, "sounds"), 0o755); err != nil {
		t.Fatal(err)
	}
	packWaterSound := filepath.Join(packDir, "sounds", "water.mp3")
	if err := os.WriteFile(packWaterSound, []byte("ID3mockmp3"), 0o644); err != nil {
		t.Fatal(err)
	}
	packManifest := `{
  "packName": "星际合集",
  "cellSize": 128,
  "cols": 6,
  "rows": 1,
  "fps": 14,
  "spritesDir": "sprites",
  "soundsDir": "sounds",
  "dialogue": {
    "roamTier0": ["合集默认漫游台词"],
    "waterTitle": "💧 合集喝水标题",
    "standupTitle": "🧍 合集起身标题",
    "followOn": "合集跟随开启"
  },
  "groups": [
    { "id": "classic", "title": "经典系列" },
    { "id": "neon", "title": "霓虹系列" }
  ],
  "skins": [
    {
      "id": "alpha",
      "name": "阿尔法",
      "group": "classic",
      "scaleFactor": 0.95
    },
    {
      "id": "beta",
      "name": "贝塔",
      "group": "neon",
      "rows": 2,
      "dialogue": {
        "roam": ["贝塔专属漫游台词"],
        "waterTitle": "💧 贝塔专属补水"
      }
    }
  ]
}`
	if err := os.WriteFile(filepath.Join(packDir, "pack.json"), []byte(packManifest), 0o644); err != nil {
		t.Fatal(err)
	}

	reg, err := LoadRegistry(assetsDir, skinsDir)
	if err != nil {
		t.Fatalf("LoadRegistry: %v", err)
	}
	if len(reg.ExternalSkins) != 3 {
		t.Fatalf("expected 3 external skins, got %d", len(reg.ExternalSkins))
	}
	if len(reg.ExternalPacks) != 1 || len(reg.ExternalPacks[0].Groups) != 2 {
		t.Fatalf("unexpected external packs: %+v", reg.ExternalPacks)
	}

	// Verify standalone skin + stripGroundShadow + sound override
	solo := reg.ByID["pixel_buddy"]
	if solo == nil || !solo.StripGroundShadow || solo.Rows != 1 || solo.Cols != 4 {
		t.Fatalf("unexpected solo spec: %+v", solo)
	}
	soloSheet, err := LoadSpriteSheet(solo.ImagePath)
	if err != nil {
		t.Fatal(err)
	}
	renderer := NewSpriteRenderer()
	cell := renderer.ExtractCell(soloSheet, solo, 0, 0, ChipOriginal)
	shadowPixel := cell.NRGBAAt(64, 102)
	if shadowPixel.A != 0 {
		t.Fatalf("expected bottom disconnected shadow pixel to be stripped (A=0), got %+v", shadowPixel)
	}
	orbPixel := cell.NRGBAAt(64, 53)
	if orbPixel.A == 0 {
		t.Fatalf("expected main orb body pixel to remain opaque, got %+v", orbPixel)
	}

	soloSounds := ResolveSounds(reg.DefaultSoundsDir(), solo.SoundsDir)
	if soloSounds["greet"] != customGreet {
		t.Fatalf("expected custom greet sound %q, got %q", customGreet, soloSounds["greet"])
	}
	if soloSounds["water"] == "" || soloSounds["water"] == customGreet {
		t.Fatalf("expected fallback built-in water sound, got %q", soloSounds["water"])
	}

	// Verify pack dialogue merge & fallback semantics
	alpha := reg.ByID["alpha"]
	beta := reg.ByID["beta"]
	if alpha == nil || beta == nil {
		t.Fatalf("missing pack skins alpha/beta")
	}
	if beta.Rows != 2 {
		t.Fatalf("expected beta rows=2, got %d", beta.Rows)
	}

	// Alpha inherits pack-level roamTier0, waterTitle, standupTitle, followOn; falls back to built-in waterBody
	if got := ResolveRoamPool(alpha.Dialogue, 0); len(got) == 0 || got[0] != "合集默认漫游台词" {
		t.Fatalf("unexpected alpha roam pool: %v", got)
	}
	if got := ResolveReminderTitle(alpha.Dialogue, ReminderWater); got != "💧 合集喝水标题" {
		t.Fatalf("unexpected alpha water title: %q", got)
	}
	if got := ResolveReminderBody(alpha.Dialogue, ReminderWater); got != DefaultWaterBody {
		t.Fatalf("expected default water body fallback, got %q", got)
	}

	// Beta overrides roam (must supersede pack roamTier0!) & waterTitle, inherits pack standupTitle & followOn
	if got := ResolveRoamPool(beta.Dialogue, 0); len(got) == 0 || got[0] != "贝塔专属漫游台词" {
		t.Fatalf("expected beta roam override to supersede pack roamTier0, got: %v", got)
	}
	if got := ResolveReminderTitle(beta.Dialogue, ReminderWater); got != "💧 贝塔专属补水" {
		t.Fatalf("unexpected beta water title: %q", got)
	}
	if got := ResolveReminderTitle(beta.Dialogue, ReminderStandup); got != "🧍 合集起身标题" {
		t.Fatalf("expected beta to inherit pack standupTitle, got %q", got)
	}
	if got := ResolveFollowOn(beta.Dialogue); got != "合集跟随开启" {
		t.Fatalf("expected beta to inherit pack followOn, got %q", got)
	}

	packSounds := ResolveSounds(reg.DefaultSoundsDir(), beta.SoundsDir)
	if packSounds["water"] != packWaterSound {
		t.Fatalf("expected pack custom water.mp3 %q, got %q", packWaterSound, packSounds["water"])
	}
}

func TestColorChipsAndBGRARendering(t *testing.T) {
	assetsDir := repoAssetsDir(t)
	reg, err := LoadRegistry(assetsDir, t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	spec := reg.ByID[DefaultBuiltInSkinID]
	sheet, err := LoadSpriteSheet(spec.ImagePath)
	if err != nil {
		t.Fatal(err)
	}

	sr := NewSpriteRenderer()
	var origBuf []byte
	for _, chip := range AllColorChips() {
		buf := sr.RenderFrameBGRA(sheet, spec, 0, 0, false, chip, 200, 200, 160, 160, 0, 0.5, nil, nil)
		if len(buf) != 200*200*4 {
			t.Fatalf("unexpected BGRA buffer size for %s: %d", chip, len(buf))
		}
		// Top-left corner must remain fully transparent
		if buf[3] != 0 {
			t.Fatalf("expected transparent corner for chip %s, got alpha=%d", chip, buf[3])
		}
		nonZero := 0
		for i := 3; i < len(buf); i += 4 {
			if buf[i] > 0 {
				nonZero++
			}
			// Premultiplied invariant: B,G,R <= A
			a := buf[i]
			if buf[i-3] > a || buf[i-2] > a || buf[i-1] > a {
				t.Fatalf("premultiplied BGRA invariant violated for chip %s at pixel %d: BGRA=(%d,%d,%d,%d)",
					chip, i/4, buf[i-3], buf[i-2], buf[i-1], a)
			}
		}
		if nonZero < 500 {
			t.Fatalf("expected non-empty rendered sprite for chip %s, got only %d opaque pixels", chip, nonZero)
		}
		if chip == ChipOriginal {
			origBuf = append([]byte(nil), buf...)
		} else {
			diff := 0
			for i := 0; i < len(buf); i += 4 {
				if buf[i] != origBuf[i] || buf[i+1] != origBuf[i+1] || buf[i+2] != origBuf[i+2] {
					diff++
				}
			}
			if diff < 200 {
				t.Fatalf("color chip %s did not visibly transform pixels (diff=%d)", chip, diff)
			}
		}
	}

	// Verify reusable buffer retains capacity and backing array across frames of the same size
	frameA := sr.RenderFrameBGRA(sheet, spec, 0, 0, false, ChipOriginal, 200, 200, 160, 160, 0, 0.4, nil, nil)
	frameB := sr.RenderFrameBGRA(sheet, spec, 0, 1, false, ChipOriginal, 200, 200, 160, 160, 0, 0.4, nil, nil)
	if &frameA[0] != &frameB[0] {
		t.Fatalf("expected SpriteRenderer to reuse its BGRA buffer backing array across frames")
	}

	// Verify mirrored single-row rendering differs horizontally when asymmetric
	mirrored := append([]byte(nil), sr.RenderFrameBGRA(sheet, spec, 1, 0, true, ChipOriginal, 200, 200, 160, 160, 0, 0.4, nil, nil)...)
	unmirrored := sr.RenderFrameBGRA(sheet, spec, 1, 0, false, ChipOriginal, 200, 200, 160, 160, 0, 0.4, nil, nil)
	diff := 0
	for i := 0; i < len(mirrored); i++ {
		if mirrored[i] != unmirrored[i] {
			diff++
		}
	}
	if diff == 0 {
		t.Fatalf("expected mirrored frame to differ from unmirrored frame")
	}

	trayIcon := MakeTrayIconBGRA(sheet, spec, 32)
	if len(trayIcon) != 32*32*4 {
		t.Fatalf("unexpected tray icon size: %d", len(trayIcon))
	}
}

func TestPhysicsContinuityAndBehaviors(t *testing.T) {
	assetsDir := repoAssetsDir(t)
	reg, err := LoadRegistry(assetsDir, t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	spec := reg.ByID[DefaultBuiltInSkinID]
	bounds := WorkBounds{MinX: 0, MinY: 0, MaxX: 1920, MaxY: 1040}
	eng := NewPetEngine(bounds, 220, 220, spec, 42)

	if len(AllBehaviors()) < 15 {
		t.Fatalf("expected 15 behaviors, got %d", len(AllBehaviors()))
	}

	// Exercise every single behavior intent across 60Hz ticks
	now := time.Date(2026, 12, 15, 14, 0, 0, 0, time.Local)
	for _, intent := range AllBehaviors() {
		eng.TriggerBehavior(intent, now)
		for step := 0; step < 30; step++ {
			now = now.Add(16 * time.Millisecond)
			eng.Step(1.0/60.0, now)
			if eng.X < bounds.MinX || eng.X > bounds.MaxX-float64(eng.CanvasW) ||
				eng.Y < bounds.MinY || eng.Y > bounds.MaxY-float64(eng.CanvasH) {
				t.Fatalf("engine out of bounds during %s: (%.1f, %.1f)", intent, eng.X, eng.Y)
			}
		}
	}

	// Test drag & throw damping from open space away from screen edges
	eng.X = 500
	eng.Y = 500
	eng.OnDragStart(500, 500)
	eng.OnDragMove(580, 470, 0.05)
	eng.OnDragEnd(now)
	if eng.VX <= 0 {
		t.Fatalf("expected positive throw velocity after rightward drag, got VX=%.2f", eng.VX)
	}
	v0 := eng.VX
	for i := 0; i < 40; i++ {
		now = now.Add(16 * time.Millisecond)
		eng.Step(1.0/60.0, now)
	}
	if eng.VX >= v0 && eng.VX > 165.0 {
		t.Fatalf("expected throw velocity damping, before=%.2f after=%.2f", v0, eng.VX)
	}

	// Test click interaction & bond progression
	line := eng.OnLeftClick(now)
	if line == "" || eng.BondScore != 1 || len(eng.Sparks) == 0 || len(eng.Rings) == 0 {
		t.Fatalf("unexpected click response: line=%q bond=%d sparks=%d rings=%d",
			line, eng.BondScore, len(eng.Sparks), len(eng.Rings))
	}

	// Test follow mode
	followLine := eng.SetMovementMode(ModeFollow, now)
	if followLine != DefaultFollowOnLine {
		t.Fatalf("unexpected followOn line: %q", followLine)
	}
	eng.SetCursor(200, 200)
	startX := eng.X
	for i := 0; i < 30; i++ {
		now = now.Add(16 * time.Millisecond)
		eng.Step(1.0/60.0, now)
	}
	if eng.X >= startX {
		t.Fatalf("expected pet to move toward cursor at X=200 (startX=%.1f, nowX=%.1f)", startX, eng.X)
	}
}

func TestReminderSchedulerAndPersistence(t *testing.T) {
	cfgPath := filepath.Join(t.TempDir(), "config.json")
	t0 := time.Date(2026, 12, 15, 10, 0, 0, 0, time.Local)

	settings := LoadSettings(cfgPath, t0)
	if settings.WaterIntervalMin != 45 || settings.StandupIntervalMin != 60 {
		t.Fatalf("unexpected default intervals: %+v", settings)
	}

	sched := NewReminderScheduler(settings, t0)
	if _, due := sched.CheckDue(t0.Add(20 * time.Minute)); due {
		t.Fatalf("reminder should not be due at +20m")
	}

	// Water becomes due at +45m
	kind, due := sched.CheckDue(t0.Add(45 * time.Minute))
	if !due || kind != ReminderWater {
		t.Fatalf("expected water reminder due at +45m, got kind=%q due=%v", kind, due)
	}

	// Snooze 10 minutes
	if _, ok := sched.SnoozeActive(t0.Add(45*time.Minute), 10*time.Minute); !ok {
		t.Fatalf("SnoozeActive failed")
	}
	if _, due := sched.CheckDue(t0.Add(50 * time.Minute)); due {
		t.Fatalf("reminder should stay snoozed at +50m")
	}
	kind, due = sched.CheckDue(t0.Add(55 * time.Minute))
	if !due || kind != ReminderWater {
		t.Fatalf("expected snoozed water reminder at +55m")
	}

	// Complete check-in
	if done, ok := sched.CompleteActive(t0.Add(55 * time.Minute)); !ok || done != ReminderWater {
		t.Fatalf("CompleteActive failed")
	}
	if sched.Settings.WaterCountToday != 1 {
		t.Fatalf("expected WaterCountToday=1, got %d", sched.Settings.WaterCountToday)
	}

	// Standup due at +60m, then skip today
	kind, due = sched.CheckDue(t0.Add(60 * time.Minute))
	if !due || kind != ReminderStandup {
		t.Fatalf("expected standup reminder due at +60m, got kind=%q due=%v", kind, due)
	}
	if skipped, ok := sched.SkipToday(t0.Add(60 * time.Minute)); !ok || skipped != ReminderStandup {
		t.Fatalf("SkipToday failed")
	}
	if _, due := sched.CheckDue(t0.Add(180 * time.Minute)); due && sched.Active != nil && *sched.Active == ReminderStandup {
		t.Fatalf("standup should remain skipped today")
	}

	// Save & reload settings
	sched.Settings.ColorChip = string(ChipAuroraBlue)
	sched.Settings.Scale = 0.95
	if err := SaveSettings(cfgPath, sched.Settings); err != nil {
		t.Fatalf("SaveSettings: %v", err)
	}
	reloaded := LoadSettings(cfgPath, t0)
	if reloaded.WaterCountToday != 1 || reloaded.ColorChip != string(ChipAuroraBlue) || reloaded.Scale != 0.95 {
		t.Fatalf("unexpected reloaded settings: %+v", reloaded)
	}

	// Next day rollover resets check-in counters
	nextDay := t0.Add(24 * time.Hour)
	sched2 := NewReminderScheduler(reloaded, nextDay)
	if sched2.Settings.WaterCountToday != 0 || sched2.Settings.StandupCountToday != 0 {
		t.Fatalf("expected daily rollover to reset counters, got %+v", sched2.Settings)
	}
}
