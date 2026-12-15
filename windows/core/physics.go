package core

import (
	"math"
	"math/rand"
	"time"
)

type SparkKind int

const (
	SparkGlow SparkKind = iota
	SparkStar
	SparkHeart
)

type Spark struct {
	X    float64
	Y    float64
	VX   float64
	VY   float64
	Life float64
	Size float64
	Kind SparkKind
}

type EnergyRing struct {
	Radius    float64
	MaxRadius float64
	Life      float64
	Warm      bool
}

type WorkBounds struct {
	MinX float64
	MinY float64
	MaxX float64
	MaxY float64
}

// PetEngine implements the 60Hz desktop companion state machine, 15 behaviors,
// drag/throw physics, bond progression, work context awareness, and speech scheduling.
type PetEngine struct {
	// Screen position (top-left of pet canvas) & velocity
	X  float64
	Y  float64
	VX float64
	VY float64

	CanvasW int
	CanvasH int
	Bounds  WorkBounds

	Mode       MovementMode
	Paused     bool
	Dragging   bool
	Sleepy     bool
	FacingLeft bool

	// Animation state
	Row          int
	Frame        int
	frameAccum   float64
	HoverPhase   float64
	HoverOffsetY float64
	AuraAlpha    float64

	// Behavior state machine
	ActiveBehavior   BehaviorIntent
	behaviorElapsed  float64
	behaviorDuration float64
	behaviorOriginX  float64
	behaviorOriginY  float64
	behaviorDir      float64
	nextIntentAt     time.Time

	// Bond & work context
	BondScore   int
	WorkContext WorkContext

	// Speech bubble state
	BubbleText   string
	BubbleUntil  time.Time
	NextSpeechAt time.Time

	// Visual particles
	Sparks []Spark
	Rings  []EnergyRing

	// Cursor tracking
	CursorX   float64
	CursorY   float64
	HasCursor bool

	// Drag throw tracking
	dragLastX float64
	dragLastY float64

	// Active skin & RNG
	ActiveSkin *SkinSpec
	rng        *rand.Rand
}

func NewPetEngine(bounds WorkBounds, canvasW, canvasH int, skin *SkinSpec, seed int64) *PetEngine {
	if bounds.MaxX <= bounds.MinX {
		bounds = WorkBounds{MinX: 0, MinY: 0, MaxX: 1920, MaxY: 1040}
	}
	if canvasW < 64 {
		canvasW = 240
	}
	if canvasH < 64 {
		canvasH = 240
	}
	if seed == 0 {
		seed = time.Now().UnixNano()
	}
	now := time.Now()
	startX := bounds.MaxX - float64(canvasW) - 48
	startY := bounds.MaxY - float64(canvasH) - 48
	if startX < bounds.MinX {
		startX = bounds.MinX
	}
	if startY < bounds.MinY {
		startY = bounds.MinY
	}
	return &PetEngine{
		X:                startX,
		Y:                startY,
		CanvasW:          canvasW,
		CanvasH:          canvasH,
		Bounds:           bounds,
		Mode:             ModeRoam,
		ActiveBehavior:   IntentRoam,
		behaviorDuration: 3.5,
		behaviorDir:      1.0,
		nextIntentAt:     now.Add(2 * time.Second),
		WorkContext:      ContextNormal,
		NextSpeechAt:     now.Add(36 * time.Second),
		ActiveSkin:       skin,
		AuraAlpha:        0.55,
		rng:              rand.New(rand.NewSource(seed)),
	}
}

func (e *PetEngine) BondTier() int {
	switch {
	case e.BondScore >= 60:
		return 3
	case e.BondScore >= 25:
		return 2
	case e.BondScore >= 8:
		return 1
	default:
		return 0
	}
}

func (e *PetEngine) SetCanvasSize(w, h int) {
	cx := e.X + float64(e.CanvasW)*0.5
	cy := e.Y + float64(e.CanvasH)*0.5
	e.CanvasW = w
	e.CanvasH = h
	e.X = cx - float64(w)*0.5
	e.Y = cy - float64(h)*0.5
	e.clampToBounds()
}

func (e *PetEngine) SetBounds(b WorkBounds) {
	if b.MaxX <= b.MinX || b.MaxY <= b.MinY {
		return
	}
	e.Bounds = b
	e.clampToBounds()
}

func (e *PetEngine) SetCursor(x, y float64) {
	e.CursorX = x
	e.CursorY = y
	e.HasCursor = true
}

func (e *PetEngine) SetMovementMode(mode MovementMode, now time.Time) string {
	e.Mode = mode
	e.Paused = false
	e.Sleepy = false
	if mode == ModeFollow {
		e.SpawnRing(false)
		line := ResolveFollowOn(e.activeDialogue())
		e.ShowBubble(line, 4*time.Second, now)
		return line
	}
	e.pickNextBehavior(now)
	return ""
}

func (e *PetEngine) activeDialogue() *SkinDialogue {
	if e.ActiveSkin != nil {
		return e.ActiveSkin.Dialogue
	}
	return nil
}

func (e *PetEngine) ShowBubble(text string, dur time.Duration, now time.Time) {
	if text == "" {
		return
	}
	e.BubbleText = text
	e.BubbleUntil = now.Add(dur)
}

func (e *PetEngine) ClearBubble() {
	e.BubbleText = ""
	e.BubbleUntil = time.Time{}
}

// OnLeftClick handles a friendly click interaction: bond++, particles, hop, and greeting bubble.
func (e *PetEngine) OnLeftClick(now time.Time) string {
	e.BondScore++
	e.Sleepy = false
	e.SpawnRing(true)
	e.SpawnSparks(SparkStar, 6)
	if e.BondTier() >= 2 {
		e.SpawnSparks(SparkHeart, 3)
	}
	e.TriggerBehavior(IntentJump, now)
	pool := ResolveClickPool(e.activeDialogue(), e.BondTier())
	line := pool[e.rng.Intn(len(pool))]
	e.ShowBubble(line, 4*time.Second, now)
	return line
}

func (e *PetEngine) OnDragStart(screenX, screenY float64) {
	e.Dragging = true
	e.Sleepy = false
	e.VX = 0
	e.VY = 0
	e.dragLastX = screenX
	e.dragLastY = screenY
}

func (e *PetEngine) OnDragMove(screenX, screenY, dt float64) {
	if !e.Dragging {
		return
	}
	dx := screenX - e.dragLastX
	dy := screenY - e.dragLastY
	e.X += dx
	e.Y += dy
	if dt > 0.001 {
		instVX := clampFloat(dx/dt, -1200, 1200)
		instVY := clampFloat(dy/dt, -1200, 1200)
		e.VX = e.VX*0.45 + instVX*0.55
		e.VY = e.VY*0.45 + instVY*0.55
	}
	if dx < -1.5 {
		e.FacingLeft = true
	} else if dx > 1.5 {
		e.FacingLeft = false
	}
	e.dragLastX = screenX
	e.dragLastY = screenY
	e.clampToBounds()
}

func (e *PetEngine) OnDragEnd(now time.Time) {
	if !e.Dragging {
		return
	}
	e.Dragging = false
	e.ActiveBehavior = IntentRoam
	e.behaviorElapsed = 0
	e.behaviorDuration = 1.4
	e.nextIntentAt = now.Add(1400 * time.Millisecond)
}

func (e *PetEngine) TriggerBehavior(intent BehaviorIntent, now time.Time) {
	e.ActiveBehavior = intent
	e.behaviorElapsed = 0
	e.behaviorOriginX = e.X
	e.behaviorOriginY = e.Y
	if e.rng.Intn(2) == 0 {
		e.behaviorDir = 1.0
	} else {
		e.behaviorDir = -1.0
	}

	switch intent {
	case IntentHover:
		e.behaviorDuration = 2.6 + e.rng.Float64()*1.8
		e.VX *= 0.2
		e.VY *= 0.2
	case IntentJump:
		e.behaviorDuration = 1.0
	case IntentSpin:
		e.behaviorDuration = 1.6
	case IntentScan:
		e.behaviorDuration = 2.4
	case IntentOrbit:
		e.behaviorDuration = 3.2
	case IntentChargeAura:
		e.behaviorDuration = 2.2
		e.SpawnRing(false)
		e.SpawnSparks(SparkGlow, 8)
	case IntentFigure8:
		e.behaviorDuration = 4.0
	case IntentWallSlide:
		e.behaviorDuration = 2.8
	case IntentDivePullup:
		e.behaviorDuration = 2.0
	case IntentPeekNod:
		e.behaviorDuration = 2.0
	case IntentCuriousApproach:
		e.behaviorDuration = 2.8
	case IntentDoubleHopCheer:
		e.behaviorDuration = 1.5
		e.SpawnSparks(SparkStar, 7)
	case IntentSpiralStar:
		e.behaviorDuration = 2.8
		e.SpawnSparks(SparkStar, 10)
	case IntentHeartSpark:
		e.behaviorDuration = 2.2
		e.SpawnRing(true)
		e.SpawnSparks(SparkHeart, 8)
	default: // IntentRoam
		e.ActiveBehavior = IntentRoam
		e.behaviorDuration = 3.2 + e.rng.Float64()*3.0
		angle := e.rng.Float64() * math.Pi * 2.0
		speed := 75.0 + e.rng.Float64()*75.0
		e.VX = math.Cos(angle) * speed
		e.VY = math.Sin(angle) * speed * 0.55
	}
	e.nextIntentAt = now.Add(time.Duration(e.behaviorDuration * float64(time.Second)))
}

func (e *PetEngine) pickNextBehavior(now time.Time) {
	allowed := AllowedBehaviors(e.BondTier())
	// Weight roam & hover slightly higher so motion feels calm and natural
	if e.WorkContext == ContextTyping {
		if e.rng.Float64() < 0.65 {
			e.TriggerBehavior(IntentHover, now)
			return
		}
	}
	if e.rng.Float64() < 0.42 {
		e.TriggerBehavior(IntentRoam, now)
		return
	}
	choice := allowed[e.rng.Intn(len(allowed))]
	e.TriggerBehavior(choice, now)
}

// UpdateWorkContext updates normal / typing / rest / latenight context from idle seconds and local hour.
// Returns an optional speech bubble line triggered by context transitions.
func (e *PetEngine) UpdateWorkContext(idleSec float64, localHour int, now time.Time) string {
	prev := e.WorkContext
	var next WorkContext
	if idleSec >= 180 {
		next = ContextRest
		e.Sleepy = true
	} else {
		e.Sleepy = false
		if localHour >= 23 || localHour < 5 {
			next = ContextLateNight
		} else if idleSec < 4.0 {
			next = ContextTyping
		} else {
			next = ContextNormal
		}
	}
	e.WorkContext = next

	if prev == next {
		return ""
	}
	var pool []string
	switch {
	case prev == ContextRest && next != ContextRest:
		pool = ResolveWelcomeBackLines(e.activeDialogue())
	case next == ContextRest:
		pool = ResolveRestLines(e.activeDialogue())
	case next == ContextLateNight:
		pool = ResolveLateNightPool(e.activeDialogue(), e.BondTier())
	case next == ContextTyping && e.rng.Float64() < 0.35:
		pool = ResolveTypingPool(e.activeDialogue(), e.BondTier())
	}
	if len(pool) > 0 {
		line := pool[e.rng.Intn(len(pool))]
		e.ShowBubble(line, 5*time.Second, now)
		return line
	}
	return ""
}

// Step advances physics, autonomous behavior, animation frames, particles, and periodic speech by dt seconds.
func (e *PetEngine) Step(dt float64, now time.Time) {
	if dt <= 0 {
		return
	}
	if dt > 0.1 {
		dt = 0.1
	}

	e.HoverPhase += dt * 3.2
	e.HoverOffsetY = math.Sin(e.HoverPhase) * 5.0
	if e.Sleepy {
		e.HoverOffsetY = math.Sin(e.HoverPhase*0.45) * 2.5
	}

	// Expire speech bubble
	if e.BubbleText != "" && !e.BubbleUntil.IsZero() && now.After(e.BubbleUntil) {
		e.ClearBubble()
	}

	// Periodic friendly speech during active roam
	if !e.Paused && !e.Dragging && !e.Sleepy && e.BubbleText == "" && now.After(e.NextSpeechAt) {
		pool := ResolveRoamPool(e.activeDialogue(), e.BondTier())
		if e.WorkContext == ContextLateNight {
			pool = ResolveLateNightPool(e.activeDialogue(), e.BondTier())
		}
		if len(pool) > 0 {
			e.ShowBubble(pool[e.rng.Intn(len(pool))], 4500*time.Millisecond, now)
		}
		e.NextSpeechAt = now.Add(time.Duration(48+e.rng.Intn(36)) * time.Second)
	}

	// Update particles & rings
	e.stepParticles(dt)

	if e.Dragging {
		e.updateAnimation(dt, false)
		return
	}

	if e.Paused || e.Sleepy {
		e.VX *= math.Pow(0.86, dt*60.0)
		e.VY *= math.Pow(0.86, dt*60.0)
		e.X += e.VX * dt
		e.Y += e.VY * dt
		e.clampToBounds()
		e.AuraAlpha = 0.35 + 0.15*math.Sin(e.HoverPhase*0.6)
		e.updateAnimation(dt*0.5, false)
		return
	}

	if e.Mode == ModeFollow && e.HasCursor {
		targetX := e.CursorX - float64(e.CanvasW)*0.5
		targetY := e.CursorY - float64(e.CanvasH)*0.5
		dx := targetX - e.X
		dy := targetY - e.Y
		dist := math.Hypot(dx, dy)
		if dist > 42.0 {
			speed := clampFloat(dist*2.8, 70.0, 420.0)
			e.VX = (dx / dist) * speed
			e.VY = (dy / dist) * speed
		} else {
			e.VX *= math.Pow(0.84, dt*60.0)
			e.VY *= math.Pow(0.84, dt*60.0)
		}
		e.X += e.VX * dt
		e.Y += e.VY * dt
		e.clampToBounds()
		e.AuraAlpha = 0.65 + 0.2*math.Sin(e.HoverPhase)
		e.updateDirectionAndAnim(dt)
		return
	}

	// Autonomous behavior state machine
	e.behaviorElapsed += dt
	if now.After(e.nextIntentAt) || e.behaviorElapsed >= e.behaviorDuration {
		e.pickNextBehavior(now)
	}

	e.stepBehavior(dt)
	e.clampToBounds()
	e.updateDirectionAndAnim(dt)
}

func (e *PetEngine) stepBehavior(dt float64) {
	t := e.behaviorElapsed
	p := 0.0
	if e.behaviorDuration > 0 {
		p = clampFloat(t/e.behaviorDuration, 0, 1)
	}
	e.AuraAlpha = 0.50 + 0.18*math.Sin(e.HoverPhase)

	switch e.ActiveBehavior {
	case IntentHover:
		e.VX *= math.Pow(0.90, dt*60.0)
		e.VY *= math.Pow(0.90, dt*60.0)
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentJump:
		e.HoverOffsetY -= math.Abs(math.Sin(p*math.Pi)) * 34.0
		e.X += e.VX * 0.35 * dt
		e.VX *= math.Pow(0.94, dt*60.0)
	case IntentDoubleHopCheer:
		e.HoverOffsetY -= math.Abs(math.Sin(p*math.Pi*2.0)) * 28.0
		e.AuraAlpha = 0.85
	case IntentSpin:
		if int(t*10)%2 == 0 {
			e.FacingLeft = !e.FacingLeft
		}
		e.HoverOffsetY -= math.Sin(p*math.Pi) * 14.0
	case IntentScan:
		e.FacingLeft = math.Sin(p*math.Pi*2.0) < 0
		e.VX = math.Cos(p*math.Pi*2.0) * 32.0
		e.X += e.VX * dt
	case IntentOrbit:
		ang := p * math.Pi * 2.0 * e.behaviorDir
		e.VX = -math.Sin(ang) * 95.0
		e.VY = math.Cos(ang) * 55.0
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentChargeAura:
		e.AuraAlpha = 0.65 + 0.35*math.Sin(p*math.Pi*4.0)
		e.HoverOffsetY -= math.Sin(p*math.Pi) * 10.0
	case IntentFigure8:
		ang := p * math.Pi * 2.0
		e.VX = math.Cos(ang) * 115.0 * e.behaviorDir
		e.VY = math.Cos(2.0*ang) * 65.0
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentWallSlide:
		e.VX = 40.0 * e.behaviorDir
		e.VY = math.Sin(p*math.Pi*2.0) * 85.0
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentDivePullup:
		e.VX = 135.0 * e.behaviorDir
		e.VY = math.Cos(p*math.Pi) * 120.0
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentPeekNod:
		e.HoverOffsetY += math.Sin(p*math.Pi*4.0) * 8.0
		e.VX *= math.Pow(0.90, dt*60.0)
	case IntentCuriousApproach:
		if e.HasCursor {
			tx := e.CursorX - float64(e.CanvasW)*0.5
			ty := e.CursorY - float64(e.CanvasH)*0.5
			dx := tx - e.X
			dy := ty - e.Y
			dist := math.Hypot(dx, dy)
			if dist > 110 {
				e.VX = (dx / dist) * 120.0
				e.VY = (dy / dist) * 120.0
			} else {
				e.VX *= 0.88
				e.VY *= 0.88
			}
		}
		e.X += e.VX * dt
		e.Y += e.VY * dt
	case IntentSpiralStar:
		ang := p * math.Pi * 4.0 * e.behaviorDir
		r := 70.0 * (1.0 - 0.5*p)
		e.VX = -math.Sin(ang) * r
		e.VY = math.Cos(ang) * r * 0.65
		e.X += e.VX * dt
		e.Y += e.VY * dt
		e.AuraAlpha = 0.85
	case IntentHeartSpark:
		e.HoverOffsetY -= math.Abs(math.Sin(p*math.Pi*2.0)) * 18.0
		e.AuraAlpha = 0.90
	default: // IntentRoam + throw momentum decay
		e.X += e.VX * dt
		e.Y += e.VY * dt
		// Gentle velocity damping if thrown faster than cruise speed
		speed := math.Hypot(e.VX, e.VY)
		if speed > 165.0 {
			decay := math.Pow(0.94, dt*60.0)
			e.VX *= decay
			e.VY *= decay
		}
	}
}

func (e *PetEngine) clampToBounds() {
	maxX := e.Bounds.MaxX - float64(e.CanvasW)
	maxY := e.Bounds.MaxY - float64(e.CanvasH)
	if maxX < e.Bounds.MinX {
		maxX = e.Bounds.MinX
	}
	if maxY < e.Bounds.MinY {
		maxY = e.Bounds.MinY
	}
	if e.X < e.Bounds.MinX {
		e.X = e.Bounds.MinX
		if e.VX < 0 {
			e.VX = -e.VX * 0.72
		}
	} else if e.X > maxX {
		e.X = maxX
		if e.VX > 0 {
			e.VX = -e.VX * 0.72
		}
	}
	if e.Y < e.Bounds.MinY {
		e.Y = e.Bounds.MinY
		if e.VY < 0 {
			e.VY = -e.VY * 0.72
		}
	} else if e.Y > maxY {
		e.Y = maxY
		if e.VY > 0 {
			e.VY = -e.VY * 0.72
		}
	}
}

func (e *PetEngine) updateDirectionAndAnim(dt float64) {
	if e.VX < -8.0 {
		e.FacingLeft = true
	} else if e.VX > 8.0 {
		e.FacingLeft = false
	}
	speed := math.Hypot(e.VX, e.VY)
	walking := speed > 22.0

	rows := 1
	if e.ActiveSkin != nil && e.ActiveSkin.Rows > 0 {
		rows = e.ActiveSkin.Rows
	}

	switch {
	case rows >= 6:
		baseRow := 0 // down
		if math.Abs(e.VX) > 12.0 || math.Abs(e.VY) > 12.0 {
			if e.VY < -24.0 {
				baseRow = 2 // rightup
			} else if math.Abs(e.VX) > 18.0 {
				baseRow = 1 // rightdown
			}
		}
		if walking {
			e.Row = baseRow + 3
		} else {
			e.Row = baseRow
		}
	case rows == 2:
		if walking {
			e.Row = 1
		} else {
			e.Row = 0
		}
	default:
		e.Row = 0
	}

	e.updateAnimation(dt, walking)
}

func (e *PetEngine) updateAnimation(dt float64, walking bool) {
	cols := 1
	fps := 24.0
	if e.ActiveSkin != nil {
		if e.ActiveSkin.Cols > 0 {
			cols = e.ActiveSkin.Cols
		}
		fps = e.ActiveSkin.EffectiveFPS()
	}
	if walking {
		fps *= 1.15
	}
	if fps < 1.0 {
		fps = 1.0
	}
	e.frameAccum += dt * fps
	if e.frameAccum >= 1.0 {
		steps := int(e.frameAccum)
		e.frameAccum -= float64(steps)
		e.Frame = (e.Frame + steps) % cols
	}
}

func (e *PetEngine) SpawnSparks(kind SparkKind, count int) {
	for i := 0; i < count; i++ {
		ang := e.rng.Float64() * math.Pi * 2.0
		spd := 28.0 + e.rng.Float64()*55.0
		e.Sparks = append(e.Sparks, Spark{
			X:    math.Cos(ang) * 14.0,
			Y:    math.Sin(ang) * 14.0,
			VX:   math.Cos(ang) * spd,
			VY:   math.Sin(ang)*spd - 22.0,
			Life: 1.0,
			Size: 3.5 + e.rng.Float64()*3.0,
			Kind: kind,
		})
	}
	if len(e.Sparks) > 48 {
		e.Sparks = e.Sparks[len(e.Sparks)-48:]
	}
}

func (e *PetEngine) SpawnRing(warm bool) {
	e.Rings = append(e.Rings, EnergyRing{
		Radius:    18.0,
		MaxRadius: float64(e.CanvasW) * 0.44,
		Life:      1.0,
		Warm:      warm,
	})
	if len(e.Rings) > 8 {
		e.Rings = e.Rings[len(e.Rings)-8:]
	}
}

func (e *PetEngine) stepParticles(dt float64) {
	if len(e.Sparks) > 0 {
		kept := e.Sparks[:0]
		for _, sp := range e.Sparks {
			sp.X += sp.VX * dt
			sp.Y += sp.VY * dt
			sp.VY += 28.0 * dt
			sp.Life -= dt * 1.15
			if sp.Life > 0 {
				kept = append(kept, sp)
			}
		}
		e.Sparks = kept
	}
	if len(e.Rings) > 0 {
		kept := e.Rings[:0]
		for _, rg := range e.Rings {
			rg.Radius += (rg.MaxRadius - rg.Radius) * clampFloat(dt*4.5, 0, 1)
			rg.Life -= dt * 1.3
			if rg.Life > 0 {
				kept = append(kept, rg)
			}
		}
		e.Rings = kept
	}
}
