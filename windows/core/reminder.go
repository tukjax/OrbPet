package core

import (
	"encoding/json"
	"os"
	"path/filepath"
	"time"
)

// UserSettings persists preferences and daily check-in counts in %APPDATA%\OrbPet\config.json.
type UserSettings struct {
	SkinID             string  `json:"skinId"`
	ColorChip          string  `json:"colorChip"`
	Scale              float64 `json:"scale"`
	MovementMode       string  `json:"movementMode"`
	Paused             bool    `json:"paused"`
	Muted              bool    `json:"muted"`
	RemindersPaused    bool    `json:"remindersPaused"`
	WaterIntervalMin   int     `json:"waterIntervalMin"`
	StandupIntervalMin int     `json:"standupIntervalMin"`
	WaterCountToday    int     `json:"waterCountToday"`
	StandupCountToday  int     `json:"standupCountToday"`
	CheckinDay         string  `json:"checkinDay"`
	WaterSkippedDay    string  `json:"waterSkippedDay"`
	StandupSkippedDay  string  `json:"standupSkippedDay"`
	BondScore          int     `json:"bondScore"`
}

func DefaultUserSettings(now time.Time) UserSettings {
	return UserSettings{
		SkinID:             DefaultBuiltInSkinID,
		ColorChip:          string(ChipOriginal),
		Scale:              0.72,
		MovementMode:       string(ModeRoam),
		Paused:             false,
		Muted:              false,
		RemindersPaused:    false,
		WaterIntervalMin:   45,
		StandupIntervalMin: 60,
		CheckinDay:         dayStamp(now),
	}
}

func dayStamp(t time.Time) string {
	return t.Format("2006-01-02")
}

func validIntervalMin(v, fallback int) int {
	for _, opt := range ReminderIntervalOptions {
		if v == opt {
			return v
		}
	}
	return fallback
}

// ConfigFilePath returns the settings JSON path inside DefaultConfigDir().
func ConfigFilePath() string {
	return filepath.Join(DefaultConfigDir(), "config.json")
}

// LoadSettings loads UserSettings from path, applying safe defaults for missing or invalid fields.
func LoadSettings(path string, now time.Time) UserSettings {
	def := DefaultUserSettings(now)
	data, err := os.ReadFile(path)
	if err != nil {
		return def
	}
	var s UserSettings
	if err := json.Unmarshal(data, &s); err != nil {
		return def
	}
	if s.SkinID == "" {
		s.SkinID = def.SkinID
	}
	s.ColorChip = string(ParseColorChip(s.ColorChip))
	if s.Scale < 0.35 || s.Scale > 2.0 {
		s.Scale = def.Scale
	}
	if s.MovementMode != string(ModeFollow) {
		s.MovementMode = string(ModeRoam)
	}
	s.WaterIntervalMin = validIntervalMin(s.WaterIntervalMin, 45)
	s.StandupIntervalMin = validIntervalMin(s.StandupIntervalMin, 60)
	if s.WaterCountToday < 0 {
		s.WaterCountToday = 0
	}
	if s.StandupCountToday < 0 {
		s.StandupCountToday = 0
	}
	if s.BondScore < 0 {
		s.BondScore = 0
	}
	if s.CheckinDay == "" {
		s.CheckinDay = dayStamp(now)
	}
	return s
}

// SaveSettings writes UserSettings atomically to path.
func SaveSettings(path string, s UserSettings) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	data, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return err
	}
	data = append(data, '\n')
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

// ReminderScheduler manages water and standup reminder timers, daily rollovers, snoozing, and skipping.
type ReminderScheduler struct {
	Settings      UserSettings
	Active        *ReminderKind
	NextWaterAt   time.Time
	NextStandupAt time.Time
}

func NewReminderScheduler(s UserSettings, now time.Time) *ReminderScheduler {
	rs := &ReminderScheduler{
		Settings: s,
	}
	rs.SyncToday(now)
	rs.NextWaterAt = now.Add(time.Duration(rs.Settings.WaterIntervalMin) * time.Minute)
	rs.NextStandupAt = now.Add(time.Duration(rs.Settings.StandupIntervalMin) * time.Minute)
	return rs
}

// SyncToday resets daily check-in counters when the calendar date changes.
func (rs *ReminderScheduler) SyncToday(now time.Time) bool {
	today := dayStamp(now)
	if rs.Settings.CheckinDay != today {
		rs.Settings.CheckinDay = today
		rs.Settings.WaterCountToday = 0
		rs.Settings.StandupCountToday = 0
		return true
	}
	return false
}

// CheckDue checks whether a water or standup reminder should fire at `now`.
func (rs *ReminderScheduler) CheckDue(now time.Time) (ReminderKind, bool) {
	rs.SyncToday(now)
	if rs.Settings.RemindersPaused || rs.Active != nil {
		return "", false
	}
	today := dayStamp(now)
	if rs.Settings.WaterSkippedDay != today && !now.Before(rs.NextWaterAt) {
		k := ReminderWater
		rs.Active = &k
		return k, true
	}
	if rs.Settings.StandupSkippedDay != today && !now.Before(rs.NextStandupAt) {
		k := ReminderStandup
		rs.Active = &k
		return k, true
	}
	return "", false
}

// TriggerNow immediately activates a water or standup reminder.
func (rs *ReminderScheduler) TriggerNow(kind ReminderKind, now time.Time) {
	rs.SyncToday(now)
	k := kind
	rs.Active = &k
}

// CompleteActive records a completed check-in and schedules the next reminder interval.
func (rs *ReminderScheduler) CompleteActive(now time.Time) (ReminderKind, bool) {
	rs.SyncToday(now)
	if rs.Active == nil {
		return "", false
	}
	done := *rs.Active
	rs.Active = nil
	if done == ReminderWater {
		rs.Settings.WaterCountToday++
		rs.NextWaterAt = now.Add(time.Duration(rs.Settings.WaterIntervalMin) * time.Minute)
	} else {
		rs.Settings.StandupCountToday++
		rs.NextStandupAt = now.Add(time.Duration(rs.Settings.StandupIntervalMin) * time.Minute)
	}
	return done, true
}

// SnoozeActive postpones the active reminder by `d` (e.g. 10 minutes).
func (rs *ReminderScheduler) SnoozeActive(now time.Time, d time.Duration) (ReminderKind, bool) {
	if rs.Active == nil {
		return "", false
	}
	kind := *rs.Active
	rs.Active = nil
	if kind == ReminderWater {
		rs.NextWaterAt = now.Add(d)
	} else {
		rs.NextStandupAt = now.Add(d)
	}
	return kind, true
}

// SkipToday skips the active reminder type for the remainder of the current day.
func (rs *ReminderScheduler) SkipToday(now time.Time) (ReminderKind, bool) {
	rs.SyncToday(now)
	if rs.Active == nil {
		return "", false
	}
	kind := *rs.Active
	rs.Active = nil
	today := dayStamp(now)
	if kind == ReminderWater {
		rs.Settings.WaterSkippedDay = today
		rs.NextWaterAt = now.Add(time.Duration(rs.Settings.WaterIntervalMin) * time.Minute)
	} else {
		rs.Settings.StandupSkippedDay = today
		rs.NextStandupAt = now.Add(time.Duration(rs.Settings.StandupIntervalMin) * time.Minute)
	}
	return kind, true
}

func (rs *ReminderScheduler) SetWaterInterval(mins int, now time.Time) {
	rs.Settings.WaterIntervalMin = validIntervalMin(mins, 45)
	rs.NextWaterAt = now.Add(time.Duration(rs.Settings.WaterIntervalMin) * time.Minute)
}

func (rs *ReminderScheduler) SetStandupInterval(mins int, now time.Time) {
	rs.Settings.StandupIntervalMin = validIntervalMin(mins, 60)
	rs.NextStandupAt = now.Add(time.Duration(rs.Settings.StandupIntervalMin) * time.Minute)
}

func (rs *ReminderScheduler) SetPaused(paused bool) {
	rs.Settings.RemindersPaused = paused
	if paused {
		rs.Active = nil
	}
}
