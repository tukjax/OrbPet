package core

import "strings"

const (
	Version              = "1.1.1"
	DefaultBuiltInSkinID = "starlight_orb"
)

// SkinDialogue mirrors macOS Pet.swift SkinDialogue (all 20 optional fields).
type SkinDialogue struct {
	Roam            []string `json:"roam,omitempty"`
	RoamTier0       []string `json:"roamTier0,omitempty"`
	RoamTier1       []string `json:"roamTier1,omitempty"`
	RoamTier2       []string `json:"roamTier2,omitempty"`
	RoamTier3       []string `json:"roamTier3,omitempty"`
	Click           []string `json:"click,omitempty"`
	ClickWarm       []string `json:"clickWarm,omitempty"`
	Typing          []string `json:"typing,omitempty"`
	TypingWarm      []string `json:"typingWarm,omitempty"`
	Rest            []string `json:"rest,omitempty"`
	WelcomeBack     []string `json:"welcomeBack,omitempty"`
	LateNight       []string `json:"lateNight,omitempty"`
	LateNightTier01 []string `json:"lateNightTier01,omitempty"`
	LateNightTier2  []string `json:"lateNightTier2,omitempty"`
	LateNightTier3  []string `json:"lateNightTier3,omitempty"`
	FollowOn        *string  `json:"followOn,omitempty"`
	WaterTitle      *string  `json:"waterTitle,omitempty"`
	WaterBody       *string  `json:"waterBody,omitempty"`
	StandupTitle    *string  `json:"standupTitle,omitempty"`
	StandupBody     *string  `json:"standupBody,omitempty"`
}

// NonEmptyLines returns trimmed-check non-empty strings or nil if none remain.
func NonEmptyLines(list []string) []string {
	if len(list) == 0 {
		return nil
	}
	out := make([]string, 0, len(list))
	for _, s := range list {
		if strings.TrimSpace(s) != "" {
			out = append(out, s)
		}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

// NonEmptyText returns a copy of text pointer if non-whitespace, otherwise nil.
func NonEmptyText(text *string) *string {
	if text == nil || strings.TrimSpace(*text) == "" {
		return nil
	}
	v := *text
	return &v
}

func firstLines(a, b []string) []string {
	if fa := NonEmptyLines(a); fa != nil {
		return fa
	}
	return NonEmptyLines(b)
}

func firstText(a, b *string) *string {
	if fa := NonEmptyText(a); fa != nil {
		return fa
	}
	return NonEmptyText(b)
}

// MergeDialogues merges base (pack-level) and override (skin-level) dialogue with exact macOS parity.
func MergeDialogues(base, override *SkinDialogue) *SkinDialogue {
	if base == nil {
		return override
	}
	if override == nil {
		return base
	}

	oRoam := NonEmptyLines(override.Roam)
	oRoamT0 := NonEmptyLines(override.RoamTier0)
	mergedRoam := oRoam
	if mergedRoam == nil {
		mergedRoam = NonEmptyLines(base.Roam)
	}
	var mergedRoamT0 []string
	if oRoamT0 != nil {
		mergedRoamT0 = oRoamT0
	} else if oRoam == nil {
		mergedRoamT0 = NonEmptyLines(base.RoamTier0)
	}

	oLate := NonEmptyLines(override.LateNight)
	oLateT01 := NonEmptyLines(override.LateNightTier01)
	mergedLate := oLate
	if mergedLate == nil {
		mergedLate = NonEmptyLines(base.LateNight)
	}
	var mergedLateT01 []string
	if oLateT01 != nil {
		mergedLateT01 = oLateT01
	} else if oLate == nil {
		mergedLateT01 = NonEmptyLines(base.LateNightTier01)
	}

	return &SkinDialogue{
		Roam:            mergedRoam,
		RoamTier0:       mergedRoamT0,
		RoamTier1:       firstLines(override.RoamTier1, base.RoamTier1),
		RoamTier2:       firstLines(override.RoamTier2, base.RoamTier2),
		RoamTier3:       firstLines(override.RoamTier3, base.RoamTier3),
		Click:           firstLines(override.Click, base.Click),
		ClickWarm:       firstLines(override.ClickWarm, base.ClickWarm),
		Typing:          firstLines(override.Typing, base.Typing),
		TypingWarm:      firstLines(override.TypingWarm, base.TypingWarm),
		Rest:            firstLines(override.Rest, base.Rest),
		WelcomeBack:     firstLines(override.WelcomeBack, base.WelcomeBack),
		LateNight:       mergedLate,
		LateNightTier01: mergedLateT01,
		LateNightTier2:  firstLines(override.LateNightTier2, base.LateNightTier2),
		LateNightTier3:  firstLines(override.LateNightTier3, base.LateNightTier3),
		FollowOn:        firstText(override.FollowOn, base.FollowOn),
		WaterTitle:      firstText(override.WaterTitle, base.WaterTitle),
		WaterBody:       firstText(override.WaterBody, base.WaterBody),
		StandupTitle:    firstText(override.StandupTitle, base.StandupTitle),
		StandupBody:     firstText(override.StandupBody, base.StandupBody),
	}
}

// Default OrbPet Chinese speech lines & reminder texts matching macOS Pet.swift verbatim.
var (
	DefaultRoamLinesTier0 = []string{
		"星光充能完毕，随时陪你一起工作 ✨",
		"状态满分，今天也要保持好心情哦~",
		"悬浮核心平稳运行中，桌面巡航模式已开启！",
		"累了的话可以轻轻点我一下放松片刻 ✨",
		"桌面秩序良好，请放心专注手头的事情吧~",
		"微风拂过屏幕，陪你度过高效的一天 🌟",
	}
	DefaultRoamLinesTier1 = []string{
		"和你待在一起，桌面都变得暖融融的呢~",
		"刚刚巡逻了一圈，一切井井有条 ✨",
	}
	DefaultRoamLinesTier2 = []string{
		"刚才认真做事的样子超赞的！",
		"需要一点灵感吗？把幸运星光分给你 🌟",
	}
	DefaultRoamLinesTier3 = []string{
		"有你在屏幕前，每一秒都闪闪发光 ✨",
		"无论多忙，我都会安静陪在你的桌面上~",
		"今天也是元气满满的好日子呀 💖",
	}
	DefaultClickLinesBase = []string{
		"嗨~ 找我有什么事吗？",
		"收到信号！星核能量满格 ✨",
		"嘿嘿，被轻轻戳了一下，好开心~",
	}
	DefaultClickLinesWarm = []string{
		"贴贴指尖~ 能量瞬间充满 ✨",
		"最喜欢你偶尔来打招呼啦 💖",
	}
	DefaultTypingCareLinesBase = []string{
		"检测到你正在专注输入，我在角落安静陪你 ✨",
		"思路全开！已为你开启安静护航模式~",
	}
	DefaultTypingCareLinesWarm = []string{
		"敲字节奏好流畅，今天状态超棒！",
		"专注的时光最闪耀，我在一旁替你加油 🌟",
	}
	DefaultRestYawnLines = []string{
		"呼~ 离开一会儿休息了吗？我也轻轻打个盹 💤",
		"记得远眺放松一下眼睛哦，我先帮你守着桌面 💤",
	}
	DefaultWelcomeBackLines = []string{
		"欢迎回来！休息好了就继续出发吧 ✨",
		"回来啦！我已经准备好继续陪伴咯 🌟",
	}
	DefaultLateNightLinesTier01 = []string{
		"这么晚还在忙呀，辛苦了！记得早点休息哦 🌙",
		"夜色很深啦，要注意身体，别熬太晚 🌙",
	}
	DefaultLateNightLinesTier2 = []string{
		"夜深啦~ 忙完这一段就去好好睡一觉吧 🌙",
	}
	DefaultLateNightLinesTier3 = []string{
		"星光都快睡着啦，我陪你收尾这一段，早点休息哟 🌙✨",
	}
)

const (
	DefaultFollowOnLine     = "跟随模式已开启，紧跟你的鼠标咯~"
	DefaultWaterTitle       = "💧 OrbPet · 喝水提醒"
	DefaultWaterBody        = "工作辛苦啦！喝口温水润润喉，补充一下水分吧~"
	DefaultStandupTitle     = "🧍 OrbPet · 起身提醒"
	DefaultStandupBody      = "久坐容易累哦~ 站起来舒展肩颈，活动两分钟吧！"
)

func resolvedLines(custom []string, fallback []string) []string {
	if c := NonEmptyLines(custom); c != nil {
		return c
	}
	return fallback
}

func resolvedText(custom *string, fallback string) string {
	if c := NonEmptyText(custom); c != nil {
		return *c
	}
	return fallback
}

// ResolveRoamPool resolves roam dialogue pool for the given bond tier (0..3).
func ResolveRoamPool(d *SkinDialogue, tier int) []string {
	var customT0 []string
	if d != nil {
		customT0 = NonEmptyLines(d.RoamTier0)
		if customT0 == nil {
			customT0 = NonEmptyLines(d.Roam)
		}
	}
	base := customT0
	if base == nil {
		base = DefaultRoamLinesTier0
	}
	pool := append([]string(nil), base...)
	if tier >= 1 {
		var c []string
		if d != nil {
			c = d.RoamTier1
		}
		pool = append(pool, resolvedLines(c, DefaultRoamLinesTier1)...)
	}
	if tier >= 2 {
		var c []string
		if d != nil {
			c = d.RoamTier2
		}
		pool = append(pool, resolvedLines(c, DefaultRoamLinesTier2)...)
	}
	if tier >= 3 {
		var c []string
		if d != nil {
			c = d.RoamTier3
		}
		pool = append(pool, resolvedLines(c, DefaultRoamLinesTier3)...)
	}
	return pool
}

// ResolveClickPool resolves click greeting dialogue pool.
func ResolveClickPool(d *SkinDialogue, tier int) []string {
	var cBase, cWarm []string
	if d != nil {
		cBase = d.Click
		cWarm = d.ClickWarm
	}
	base := resolvedLines(cBase, DefaultClickLinesBase)
	if tier >= 2 {
		warm := resolvedLines(cWarm, DefaultClickLinesWarm)
		out := make([]string, 0, len(base)+len(warm))
		out = append(out, base...)
		out = append(out, warm...)
		return out
	}
	return append([]string(nil), base...)
}

// ResolveTypingPool resolves typing care dialogue pool.
func ResolveTypingPool(d *SkinDialogue, tier int) []string {
	var cBase, cWarm []string
	if d != nil {
		cBase = d.Typing
		cWarm = d.TypingWarm
	}
	base := resolvedLines(cBase, DefaultTypingCareLinesBase)
	if tier >= 2 {
		warm := resolvedLines(cWarm, DefaultTypingCareLinesWarm)
		out := make([]string, 0, len(base)+len(warm))
		out = append(out, base...)
		out = append(out, warm...)
		return out
	}
	return append([]string(nil), base...)
}

// ResolveRestLines resolves away/rest yawn lines.
func ResolveRestLines(d *SkinDialogue) []string {
	var c []string
	if d != nil {
		c = d.Rest
	}
	return append([]string(nil), resolvedLines(c, DefaultRestYawnLines)...)
}

// ResolveWelcomeBackLines resolves return-from-rest lines.
func ResolveWelcomeBackLines(d *SkinDialogue) []string {
	var c []string
	if d != nil {
		c = d.WelcomeBack
	}
	return append([]string(nil), resolvedLines(c, DefaultWelcomeBackLines)...)
}

// ResolveLateNightPool resolves late-night care lines for the given bond tier.
func ResolveLateNightPool(d *SkinDialogue, tier int) []string {
	var cT01, cLate, cT2, cT3 []string
	if d != nil {
		cT01 = d.LateNightTier01
		cLate = d.LateNight
		cT2 = d.LateNightTier2
		cT3 = d.LateNightTier3
	}
	customT01 := NonEmptyLines(cT01)
	if customT01 == nil {
		customT01 = NonEmptyLines(cLate)
	}
	t01 := customT01
	if t01 == nil {
		t01 = DefaultLateNightLinesTier01
	}
	t2 := resolvedLines(cT2, DefaultLateNightLinesTier2)
	t3 := resolvedLines(cT3, DefaultLateNightLinesTier3)

	if tier >= 3 {
		out := make([]string, 0, len(t3)+len(t2))
		out = append(out, t3...)
		out = append(out, t2...)
		return out
	}
	if tier == 2 {
		out := make([]string, 0, len(t2)+len(t01))
		out = append(out, t2...)
		out = append(out, t01...)
		return out
	}
	return append([]string(nil), t01...)
}

// ResolveFollowOn resolves follow mode announcement text.
func ResolveFollowOn(d *SkinDialogue) string {
	var c *string
	if d != nil {
		c = d.FollowOn
	}
	return resolvedText(c, DefaultFollowOnLine)
}

// ResolveReminderTitle resolves health reminder title with active skin override.
func ResolveReminderTitle(d *SkinDialogue, kind ReminderKind) string {
	if kind == ReminderWater {
		var c *string
		if d != nil {
			c = d.WaterTitle
		}
		return resolvedText(c, DefaultWaterTitle)
	}
	var c *string
	if d != nil {
		c = d.StandupTitle
	}
	return resolvedText(c, DefaultStandupTitle)
}

// ResolveReminderBody resolves health reminder body with active skin override.
func ResolveReminderBody(d *SkinDialogue, kind ReminderKind) string {
	if kind == ReminderWater {
		var c *string
		if d != nil {
			c = d.WaterBody
		}
		return resolvedText(c, DefaultWaterBody)
	}
	var c *string
	if d != nil {
		c = d.StandupBody
	}
	return resolvedText(c, DefaultStandupBody)
}

// Manifest & catalog structs matching macOS Pet.swift schemas 100%.

type SkinGroupEntry struct {
	ID    string `json:"id"`
	Title string `json:"title"`
}

type PackSkinEntry struct {
	ID                string        `json:"id"`
	Name              string        `json:"name"`
	Group             *string       `json:"group,omitempty"`
	Image             *string       `json:"image,omitempty"`
	CellSize          *int          `json:"cellSize,omitempty"`
	Cols              *int          `json:"cols,omitempty"`
	Rows              *int          `json:"rows,omitempty"`
	RowNames          []string      `json:"rowNames,omitempty"`
	ScaleFactor       *float64      `json:"scaleFactor,omitempty"`
	FPS               *float64      `json:"fps,omitempty"`
	StripGroundShadow *bool         `json:"stripGroundShadow,omitempty"`
	Dialogue          *SkinDialogue `json:"dialogue,omitempty"`
}

type SkinPackManifest struct {
	PackName          *string          `json:"packName,omitempty"`
	CellSize          *int             `json:"cellSize,omitempty"`
	Cols              *int             `json:"cols,omitempty"`
	Rows              *int             `json:"rows,omitempty"`
	RowNames          []string         `json:"rowNames,omitempty"`
	FPS               *float64         `json:"fps,omitempty"`
	SpritesDir        *string          `json:"spritesDir,omitempty"`
	SoundsDir         *string          `json:"soundsDir,omitempty"`
	StripGroundShadow *bool            `json:"stripGroundShadow,omitempty"`
	Dialogue          *SkinDialogue    `json:"dialogue,omitempty"`
	Groups            []SkinGroupEntry `json:"groups,omitempty"`
	Skins             []PackSkinEntry  `json:"skins"`
}

type ExternalSkinPackMeta struct {
	ID      string
	Name    string
	Groups  []SkinGroupEntry
	SkinIDs []string
}

type BuiltInSkinEntry struct {
	ID                string        `json:"id"`
	Name              string        `json:"name"`
	Image             *string       `json:"image,omitempty"`
	CellSize          *int          `json:"cellSize,omitempty"`
	Cols              *int          `json:"cols,omitempty"`
	Rows              *int          `json:"rows,omitempty"`
	RowNames          []string      `json:"rowNames,omitempty"`
	ScaleFactor       *float64      `json:"scaleFactor,omitempty"`
	FPS               *float64      `json:"fps,omitempty"`
	StripGroundShadow *bool         `json:"stripGroundShadow,omitempty"`
	Dialogue          *SkinDialogue `json:"dialogue,omitempty"`
}

type BuiltInCatalog struct {
	CellSize int                `json:"cellSize"`
	Cols     int                `json:"cols"`
	Rows     int                `json:"rows"`
	RowNames []string           `json:"rowNames"`
	FPS      *float64           `json:"fps,omitempty"`
	Skins    []BuiltInSkinEntry `json:"skins"`
}

type ExternalSkinManifest struct {
	ID                *string       `json:"id,omitempty"`
	Name              *string       `json:"name,omitempty"`
	Group             *string       `json:"group,omitempty"`
	Image             *string       `json:"image,omitempty"`
	CellSize          *int          `json:"cellSize,omitempty"`
	Cols              *int          `json:"cols,omitempty"`
	Rows              *int          `json:"rows,omitempty"`
	RowNames          []string      `json:"rowNames,omitempty"`
	ScaleFactor       *float64      `json:"scaleFactor,omitempty"`
	FPS               *float64      `json:"fps,omitempty"`
	StripGroundShadow *bool         `json:"stripGroundShadow,omitempty"`
	Dialogue          *SkinDialogue `json:"dialogue,omitempty"`
}

type SkinSpec struct {
	ID                string
	Name              string
	IsBuiltIn         bool
	PackID            string
	PackName          string
	GroupID           string
	ImagePath         string
	SoundsDir         string
	CellSize          int
	Cols              int
	Rows              int
	RowNames          []string
	ScaleFactor       float64
	FPS               float64 // 0 means default (24)
	StripGroundShadow bool
	Dialogue          *SkinDialogue
}

func (s *SkinSpec) EffectiveFPS() float64 {
	if s != nil && s.FPS > 0 {
		return s.FPS
	}
	return 24.0
}

// ColorChip represents the 5 real-time theme color filters.
type ColorChip string

const (
	ChipOriginal      ColorChip = "original"
	ChipSnowWhite     ColorChip = "white"
	ChipObsidianBlack ColorChip = "black"
	ChipAuroraBlue    ColorChip = "blue"
	ChipCrimson       ColorChip = "crimson"
)

func AllColorChips() []ColorChip {
	return []ColorChip{
		ChipOriginal,
		ChipSnowWhite,
		ChipObsidianBlack,
		ChipAuroraBlue,
		ChipCrimson,
	}
}

func ParseColorChip(raw string) ColorChip {
	switch ColorChip(strings.TrimSpace(strings.ToLower(raw))) {
	case ChipSnowWhite:
		return ChipSnowWhite
	case ChipObsidianBlack:
		return ChipObsidianBlack
	case ChipAuroraBlue:
		return ChipAuroraBlue
	case ChipCrimson:
		return ChipCrimson
	default:
		return ChipOriginal
	}
}

func (c ColorChip) Title() string {
	switch c {
	case ChipSnowWhite:
		return "雪绒白"
	case ChipObsidianBlack:
		return "曜石黑"
	case ChipAuroraBlue:
		return "极光蓝"
	case ChipCrimson:
		return "绯红"
	default:
		return "原色"
	}
}

type MovementMode string

const (
	ModeRoam   MovementMode = "roam"
	ModeFollow MovementMode = "follow"
)

type WorkContext string

const (
	ContextNormal    WorkContext = "normal"
	ContextTyping    WorkContext = "typing"
	ContextRest      WorkContext = "rest"
	ContextLateNight WorkContext = "latenight"
)

type BehaviorIntent string

const (
	IntentRoam            BehaviorIntent = "roam"
	IntentHover           BehaviorIntent = "hover"
	IntentJump            BehaviorIntent = "jump"
	IntentSpin            BehaviorIntent = "spin"
	IntentScan            BehaviorIntent = "scan"
	IntentOrbit           BehaviorIntent = "orbit"
	IntentChargeAura      BehaviorIntent = "charge_aura"
	IntentFigure8         BehaviorIntent = "figure8"
	IntentWallSlide       BehaviorIntent = "wall_slide"
	IntentDivePullup      BehaviorIntent = "dive_pullup"
	IntentPeekNod         BehaviorIntent = "peek_nod"
	IntentCuriousApproach BehaviorIntent = "curious_approach"
	IntentDoubleHopCheer  BehaviorIntent = "double_hop_cheer"
	IntentSpiralStar      BehaviorIntent = "spiral_star"
	IntentHeartSpark      BehaviorIntent = "heart_spark"
)

func AllBehaviors() []BehaviorIntent {
	return []BehaviorIntent{
		IntentRoam,
		IntentHover,
		IntentJump,
		IntentSpin,
		IntentScan,
		IntentOrbit,
		IntentChargeAura,
		IntentFigure8,
		IntentWallSlide,
		IntentDivePullup,
		IntentPeekNod,
		IntentCuriousApproach,
		IntentDoubleHopCheer,
		IntentSpiralStar,
		IntentHeartSpark,
	}
}

func (b BehaviorIntent) MinimumBondTier() int {
	switch b {
	case IntentRoam, IntentHover, IntentJump, IntentSpin, IntentScan, IntentOrbit, IntentChargeAura:
		return 0
	case IntentFigure8, IntentWallSlide:
		return 1
	case IntentDivePullup, IntentPeekNod, IntentCuriousApproach:
		return 2
	case IntentDoubleHopCheer, IntentSpiralStar, IntentHeartSpark:
		return 3
	default:
		return 0
	}
}

func AllowedBehaviors(tier int) []BehaviorIntent {
	all := AllBehaviors()
	out := make([]BehaviorIntent, 0, len(all))
	for _, b := range all {
		if b.MinimumBondTier() <= tier {
			out = append(out, b)
		}
	}
	return out
}

type ReminderKind string

const (
	ReminderWater   ReminderKind = "water"
	ReminderStandup ReminderKind = "standup"
)

func (k ReminderKind) SoundKey() string {
	if k == ReminderWater {
		return "water"
	}
	return "standup"
}

// ScalePreset mirrors macOS size presets.
type ScalePreset struct {
	Label string
	Value float64
}

var ScalePresets = []ScalePreset{
	{Label: "小巧 (0.55x)", Value: 0.55},
	{Label: "紧凑 (0.65x)", Value: 0.65},
	{Label: "标准高清 (0.72x)", Value: 0.72},
	{Label: "偏大 (0.95x)", Value: 0.95},
	{Label: "超大 (1.25x)", Value: 1.25},
}

var ReminderIntervalOptions = []int{15, 30, 45, 60, 90}
