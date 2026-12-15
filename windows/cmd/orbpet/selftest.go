package main

import (
	"fmt"
	"os"
	"time"

	"orbpet/core"
)

func runSelftest() int {
	assetsDir := core.ResolveAssetsDir()
	skinsDir := core.DefaultExternalSkinsDir()

	reg, err := core.LoadRegistry(assetsDir, skinsDir)
	if err != nil {
		fmt.Fprintf(os.Stderr, "[selftest] FAIL: load registry: %v\n", err)
		return 1
	}
	if len(reg.BuiltInSkins) < 2 {
		fmt.Fprintf(os.Stderr, "[selftest] FAIL: expected >=2 built-in skins, got %d\n", len(reg.BuiltInSkins))
		return 1
	}

	sounds := core.ResolveSounds(reg.DefaultSoundsDir(), "")
	if len(sounds) < len(core.SoundKeys) {
		fmt.Fprintf(os.Stderr, "[selftest] FAIL: expected %d sounds, got %d\n", len(core.SoundKeys), len(sounds))
		return 1
	}

	spec := reg.ByID[core.DefaultBuiltInSkinID]
	if spec == nil {
		spec = reg.BuiltInSkins[0]
	}
	sheet, err := core.LoadSpriteSheet(spec.ImagePath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "[selftest] FAIL: load sprite sheet %s: %v\n", spec.ImagePath, err)
		return 1
	}

	sr := core.NewSpriteRenderer()
	for _, chip := range core.AllColorChips() {
		buf := sr.RenderFrameBGRA(sheet, spec, 0, 0, false, chip, 192, 192, 150, 150, 0, 0.5, nil, nil)
		if len(buf) != 192*192*4 {
			fmt.Fprintf(os.Stderr, "[selftest] FAIL: unexpected buffer len for %s\n", chip)
			return 1
		}
		if buf[3] != 0 {
			fmt.Fprintf(os.Stderr, "[selftest] FAIL: corner not transparent for %s\n", chip)
			return 1
		}
	}

	eng := core.NewPetEngine(core.WorkBounds{MinX: 0, MinY: 0, MaxX: 1920, MaxY: 1040}, 220, 220, spec, 7)
	now := time.Now()
	for _, b := range core.AllBehaviors() {
		eng.TriggerBehavior(b, now)
		eng.Step(1.0/60.0, now.Add(16*time.Millisecond))
	}

	sched := core.NewReminderScheduler(core.DefaultUserSettings(now), now)
	sched.TriggerNow(core.ReminderWater, now)
	if _, ok := sched.CompleteActive(now); !ok || sched.Settings.WaterCountToday != 1 {
		fmt.Fprintf(os.Stderr, "[selftest] FAIL: reminder completion check failed\n")
		return 1
	}

	fmt.Printf(
		"[selftest] PASS v%s builtIn=%d external=%d packs=%d sounds=%d behaviors=%d assets=%s\n",
		core.Version,
		len(reg.BuiltInSkins),
		len(reg.ExternalSkins),
		len(reg.ExternalPacks),
		len(sounds),
		len(core.AllBehaviors()),
		assetsDir,
	)
	return 0
}
