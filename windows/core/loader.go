package core

import (
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"image/draw"
	_ "image/png"
	"math"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
)

var SoundKeys = []string{
	"greet",
	"switch",
	"water",
	"standup",
	"cheer",
	"reward",
	"sleep",
}

var SoundOverrideExtensions = []string{"wav", "mp3", "m4a", "aiff"}

// DefaultExternalSkinsDir returns the cross-platform user Skins directory.
func DefaultExternalSkinsDir() string {
	if env := strings.TrimSpace(os.Getenv("ORBPET_SKINS_DIR")); env != "" {
		return expandHome(env)
	}
	switch runtime.GOOS {
	case "windows":
		if appData := strings.TrimSpace(os.Getenv("APPDATA")); appData != "" {
			return filepath.Join(appData, "OrbPet", "Skins")
		}
		if cfg, err := os.UserConfigDir(); err == nil && cfg != "" {
			return filepath.Join(cfg, "OrbPet", "Skins")
		}
	case "darwin":
		if home, err := os.UserHomeDir(); err == nil && home != "" {
			return filepath.Join(home, "Library", "Application Support", "OrbPet", "Skins")
		}
	default:
		if home, err := os.UserHomeDir(); err == nil && home != "" {
			return filepath.Join(home, ".local", "share", "OrbPet", "Skins")
		}
	}
	return filepath.Join(".", "Skins")
}

// DefaultConfigDir returns the cross-platform user config directory.
func DefaultConfigDir() string {
	if env := strings.TrimSpace(os.Getenv("ORBPET_CONFIG_DIR")); env != "" {
		return expandHome(env)
	}
	switch runtime.GOOS {
	case "windows":
		if appData := strings.TrimSpace(os.Getenv("APPDATA")); appData != "" {
			return filepath.Join(appData, "OrbPet")
		}
		if cfg, err := os.UserConfigDir(); err == nil && cfg != "" {
			return filepath.Join(cfg, "OrbPet")
		}
	case "darwin":
		if home, err := os.UserHomeDir(); err == nil && home != "" {
			return filepath.Join(home, "Library", "Application Support", "OrbPet")
		}
	default:
		if home, err := os.UserHomeDir(); err == nil && home != "" {
			return filepath.Join(home, ".config", "OrbPet")
		}
	}
	return "."
}

func expandHome(p string) string {
	if p == "~" || strings.HasPrefix(p, "~/") || strings.HasPrefix(p, `~\`) {
		if home, err := os.UserHomeDir(); err == nil {
			return filepath.Join(home, p[1:])
		}
	}
	return p
}

// ResolveAssetsDir locates the directory containing sprites/catalog.json and sounds/.
func ResolveAssetsDir() string {
	if env := strings.TrimSpace(os.Getenv("ORBPET_ASSETS_DIR")); env != "" {
		return expandHome(env)
	}
	candidates := []string{}
	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "assets"),
			filepath.Join(exeDir, "..", "assets"),
			filepath.Join(exeDir, "..", "..", "assets"),
			filepath.Join(exeDir, "..", "..", "..", "assets"),
		)
	}
	if wd, err := os.Getwd(); err == nil {
		candidates = append(candidates,
			filepath.Join(wd, "assets"),
			filepath.Join(wd, "..", "assets"),
			filepath.Join(wd, "..", "..", "assets"),
		)
	}
	for _, c := range candidates {
		abs, err := filepath.Abs(c)
		if err != nil {
			continue
		}
		if fileExists(filepath.Join(abs, "sprites", "catalog.json")) {
			return abs
		}
	}
	return filepath.Join(".", "assets")
}

// SkinRegistry holds discovered built-in & external skins and multi-skin packs.
type SkinRegistry struct {
	AssetsDir        string
	ExternalSkinsDir string
	BuiltInSkins     []*SkinSpec
	ExternalSkins    []*SkinSpec
	ExternalPacks    []ExternalSkinPackMeta
	ByID             map[string]*SkinSpec
}

// AllSkins returns built-in skins followed by external skins.
func (r *SkinRegistry) AllSkins() []*SkinSpec {
	out := make([]*SkinSpec, 0, len(r.BuiltInSkins)+len(r.ExternalSkins))
	out = append(out, r.BuiltInSkins...)
	out = append(out, r.ExternalSkins...)
	return out
}

// DefaultSoundsDir returns <AssetsDir>/sounds.
func (r *SkinRegistry) DefaultSoundsDir() string {
	return filepath.Join(r.AssetsDir, "sounds")
}

// LoadRegistry loads built-in catalog and scans the external skins directory.
func LoadRegistry(assetsDir, externalSkinsDir string) (*SkinRegistry, error) {
	if assetsDir == "" {
		assetsDir = ResolveAssetsDir()
	}
	if externalSkinsDir == "" {
		externalSkinsDir = DefaultExternalSkinsDir()
	}
	reg := &SkinRegistry{
		AssetsDir:        assetsDir,
		ExternalSkinsDir: externalSkinsDir,
		ByID:             make(map[string]*SkinSpec),
	}

	if err := reg.loadBuiltInCatalog(); err != nil {
		return nil, err
	}
	reg.ScanExternalSkins()
	return reg, nil
}

func (r *SkinRegistry) loadBuiltInCatalog() error {
	catalogPath := filepath.Join(r.AssetsDir, "sprites", "catalog.json")
	data, err := os.ReadFile(catalogPath)
	if err != nil {
		return fmt.Errorf("read built-in catalog %s: %w", catalogPath, err)
	}
	var cat BuiltInCatalog
	if err := json.Unmarshal(data, &cat); err != nil {
		return fmt.Errorf("parse built-in catalog %s: %w", catalogPath, err)
	}
	if len(cat.Skins) == 0 {
		return errors.New("built-in catalog has no skins")
	}

	baseDir := filepath.Dir(catalogPath)
	loaded := make([]*SkinSpec, 0, len(cat.Skins))
	for _, entry := range cat.Skins {
		imgName := entry.ID + ".png"
		if entry.Image != nil && strings.TrimSpace(*entry.Image) != "" {
			imgName = strings.TrimSpace(*entry.Image)
		}
		imgPath := filepath.Join(baseDir, imgName)
		if !fileExists(imgPath) {
			continue
		}
		cellSize := cat.CellSize
		if entry.CellSize != nil {
			cellSize = *entry.CellSize
		}
		if cellSize < 32 {
			cellSize = 32
		}
		cols := cat.Cols
		if entry.Cols != nil {
			cols = *entry.Cols
		}
		if cols < 1 {
			cols = 1
		}
		rows := cat.Rows
		if entry.Rows != nil {
			rows = *entry.Rows
		}
		if rows < 1 {
			rows = 1
		}
		rowNames := cat.RowNames
		if len(entry.RowNames) > 0 {
			rowNames = entry.RowNames
		}
		scaleFactor := 1.0
		if entry.ScaleFactor != nil {
			scaleFactor = *entry.ScaleFactor
		}
		var fps float64
		if entry.FPS != nil && *entry.FPS > 0 {
			fps = *entry.FPS
		} else if cat.FPS != nil && *cat.FPS > 0 {
			fps = *cat.FPS
		}
		stripShadow := false
		if entry.StripGroundShadow != nil {
			stripShadow = *entry.StripGroundShadow
		}
		spec := &SkinSpec{
			ID:                entry.ID,
			Name:              entry.Name,
			IsBuiltIn:         true,
			ImagePath:         imgPath,
			CellSize:          cellSize,
			Cols:              cols,
			Rows:              rows,
			RowNames:          append([]string(nil), rowNames...),
			ScaleFactor:       clampFloat(scaleFactor, 0.2, 3.0),
			FPS:               fps,
			StripGroundShadow: stripShadow,
			Dialogue:          entry.Dialogue,
		}
		loaded = append(loaded, spec)
	}
	if len(loaded) == 0 {
		return fmt.Errorf("no valid built-in skin images found under %s", baseDir)
	}
	r.BuiltInSkins = loaded
	r.rebuildMap()
	return nil
}

// ScanExternalSkins rescans ExternalSkinsDir for pack.json and standalone skin.json folders.
func (r *SkinRegistry) ScanExternalSkins() {
	r.ExternalSkins = nil
	r.ExternalPacks = nil

	seenIDs := make(map[string]bool, len(r.BuiltInSkins))
	for _, s := range r.BuiltInSkins {
		seenIDs[s.ID] = true
	}

	reserveUniqueID := func(preferred, fallbackPrefix string) string {
		cand := strings.TrimSpace(preferred)
		if cand == "" {
			cand = fallbackPrefix
		}
		if !seenIDs[cand] {
			seenIDs[cand] = true
			return cand
		}
		prefixed := fallbackPrefix + "_" + cand
		if !seenIDs[prefixed] {
			seenIDs[prefixed] = true
			return prefixed
		}
		for suffix := 2; ; suffix++ {
			next := fmt.Sprintf("%s_%d", prefixed, suffix)
			if !seenIDs[next] {
				seenIDs[next] = true
				return next
			}
		}
	}

	entries, err := os.ReadDir(r.ExternalSkinsDir)
	if err != nil {
		r.rebuildMap()
		return
	}

	var dirNames []string
	for _, e := range entries {
		if strings.HasPrefix(e.Name(), ".") {
			continue
		}
		full := filepath.Join(r.ExternalSkinsDir, e.Name())
		if info, err := os.Stat(full); err == nil && info.IsDir() {
			dirNames = append(dirNames, e.Name())
		}
	}
	sort.Slice(dirNames, func(i, j int) bool {
		return strings.ToLower(dirNames[i]) < strings.ToLower(dirNames[j])
	})

	for _, folderName := range dirNames {
		dirPath := filepath.Join(r.ExternalSkinsDir, folderName)
		packPath := filepath.Join(dirPath, "pack.json")
		skinPath := filepath.Join(dirPath, "skin.json")

		if fileExists(packPath) {
			data, err := os.ReadFile(packPath)
			if err != nil {
				continue
			}
			var pack SkinPackManifest
			if err := json.Unmarshal(data, &pack); err != nil || len(pack.Skins) == 0 {
				continue
			}

			packName := folderName
			if pack.PackName != nil && strings.TrimSpace(*pack.PackName) != "" {
				packName = strings.TrimSpace(*pack.PackName)
			}

			spritesBase := dirPath
			if pack.SpritesDir != nil {
				rel := strings.TrimSpace(*pack.SpritesDir)
				if rel != "" && rel != "." {
					spritesBase = filepath.Join(dirPath, rel)
				}
			}

			soundsRel := "sounds"
			if pack.SoundsDir != nil && strings.TrimSpace(*pack.SoundsDir) != "" {
				soundsRel = strings.TrimSpace(*pack.SoundsDir)
			}
			packSoundsDir := ""
			soundsCandidate := filepath.Join(dirPath, soundsRel)
			if dirExists(soundsCandidate) {
				packSoundsDir = soundsCandidate
			}

			var packSkinIDs []string
			for _, entry := range pack.Skins {
				trimmedID := strings.TrimSpace(entry.ID)
				imgFile := trimmedID + ".png"
				if entry.Image != nil && strings.TrimSpace(*entry.Image) != "" {
					imgFile = strings.TrimSpace(*entry.Image)
				}
				imgPath := filepath.Join(spritesBase, imgFile)
				if !fileExists(imgPath) {
					continue
				}
				uniqueID := reserveUniqueID(trimmedID, folderName)
				groupID := ""
				if entry.Group != nil {
					groupID = strings.TrimSpace(*entry.Group)
				}
				mergedDlg := MergeDialogues(pack.Dialogue, entry.Dialogue)

				spec := makeExternalSkinSpec(
					uniqueID,
					entry.Name,
					folderName,
					packName,
					groupID,
					imgPath,
					packSoundsDir,
					coalesceInt(entry.CellSize, pack.CellSize),
					coalesceInt(entry.Cols, pack.Cols),
					coalesceInt(entry.Rows, pack.Rows),
					coalesceStrings(entry.RowNames, pack.RowNames),
					entry.ScaleFactor,
					coalesceFloat(entry.FPS, pack.FPS),
					coalesceBool(entry.StripGroundShadow, pack.StripGroundShadow),
					mergedDlg,
				)
				if spec != nil {
					r.ExternalSkins = append(r.ExternalSkins, spec)
					packSkinIDs = append(packSkinIDs, spec.ID)
				}
			}

			if len(packSkinIDs) > 0 {
				r.ExternalPacks = append(r.ExternalPacks, ExternalSkinPackMeta{
					ID:      folderName,
					Name:    packName,
					Groups:  append([]SkinGroupEntry(nil), pack.Groups...),
					SkinIDs: packSkinIDs,
				})
			}
			continue
		}

		if fileExists(skinPath) {
			data, err := os.ReadFile(skinPath)
			if err != nil {
				continue
			}
			var manifest ExternalSkinManifest
			if err := json.Unmarshal(data, &manifest); err != nil {
				continue
			}
			imgFile := "spritesheet.png"
			if manifest.Image != nil && strings.TrimSpace(*manifest.Image) != "" {
				imgFile = strings.TrimSpace(*manifest.Image)
			}
			imgPath := filepath.Join(dirPath, imgFile)
			if !fileExists(imgPath) {
				continue
			}

			preferredID := folderName
			if manifest.ID != nil && strings.TrimSpace(*manifest.ID) != "" {
				preferredID = strings.TrimSpace(*manifest.ID)
			}
			uniqueID := reserveUniqueID(preferredID, "ext_"+folderName)

			displayName := uniqueID
			if manifest.Name != nil && strings.TrimSpace(*manifest.Name) != "" {
				displayName = strings.TrimSpace(*manifest.Name)
			}
			groupID := ""
			if manifest.Group != nil {
				groupID = strings.TrimSpace(*manifest.Group)
			}
			soundsDir := ""
			soundsCandidate := filepath.Join(dirPath, "sounds")
			if dirExists(soundsCandidate) {
				soundsDir = soundsCandidate
			}

			spec := makeExternalSkinSpec(
				uniqueID,
				displayName,
				"",
				"",
				groupID,
				imgPath,
				soundsDir,
				manifest.CellSize,
				manifest.Cols,
				manifest.Rows,
				manifest.RowNames,
				manifest.ScaleFactor,
				manifest.FPS,
				manifest.StripGroundShadow,
				manifest.Dialogue,
			)
			if spec != nil {
				r.ExternalSkins = append(r.ExternalSkins, spec)
			}
		}
	}

	r.rebuildMap()
}

func (r *SkinRegistry) rebuildMap() {
	m := make(map[string]*SkinSpec, len(r.BuiltInSkins)+len(r.ExternalSkins))
	for _, s := range r.BuiltInSkins {
		m[s.ID] = s
	}
	for _, s := range r.ExternalSkins {
		m[s.ID] = s
	}
	r.ByID = m
}

func makeExternalSkinSpec(
	id, name, packID, packName, groupID, imagePath, soundsDir string,
	cellSizeOpt, colsOpt, rowsOpt *int,
	rowNamesOpt []string,
	scaleFactorOpt, fpsOpt *float64,
	stripShadowOpt *bool,
	dialogue *SkinDialogue,
) *SkinSpec {
	w, h, err := readImageDimensions(imagePath)
	if err != nil || w <= 0 || h <= 0 {
		return nil
	}

	rowsCount := 1
	if rowsOpt != nil && *rowsOpt > 0 {
		rowsCount = *rowsOpt
	}
	inferredCell := h / rowsCount
	if cellSizeOpt != nil && *cellSizeOpt > 0 {
		inferredCell = *cellSizeOpt
	}
	if inferredCell < 32 {
		inferredCell = 32
	}
	minDim := w
	if h < minDim {
		minDim = h
	}
	safeCell := inferredCell
	if safeCell > minDim {
		safeCell = minDim
	}
	if safeCell < 1 {
		safeCell = 1
	}

	maxCols := w / safeCell
	if maxCols < 1 {
		maxCols = 1
	}
	inferredCols := maxCols
	if colsOpt != nil && *colsOpt > 0 {
		inferredCols = *colsOpt
	}
	safeCols := inferredCols
	if safeCols > maxCols {
		safeCols = maxCols
	}
	if safeCols < 1 {
		safeCols = 1
	}

	maxRows := h / safeCell
	if maxRows < 1 {
		maxRows = 1
	}
	safeRows := rowsCount
	if safeRows > maxRows {
		safeRows = maxRows
	}
	if safeRows < 1 {
		safeRows = 1
	}

	defaultRowNames := []string{"idle"}
	if safeRows >= 6 {
		defaultRowNames = []string{"down", "rightdown", "rightup", "downWalk", "rightdownWalk", "rightupWalk"}
	} else if safeRows == 2 {
		defaultRowNames = []string{"idle", "walk"}
	}
	rowNames := defaultRowNames
	if len(rowNamesOpt) > 0 {
		rowNames = append([]string(nil), rowNamesOpt...)
	}

	scaleFactor := 1.0
	if scaleFactorOpt != nil {
		scaleFactor = *scaleFactorOpt
	}
	scaleFactor = clampFloat(scaleFactor, 0.2, 3.0)

	var validFPS float64
	if fpsOpt != nil && *fpsOpt > 0 {
		validFPS = clampFloat(*fpsOpt, 1.0, 60.0)
	}

	stripShadow := false
	if stripShadowOpt != nil {
		stripShadow = *stripShadowOpt
	}

	displayName := strings.TrimSpace(name)
	if displayName == "" {
		displayName = id
	}

	return &SkinSpec{
		ID:                id,
		Name:              displayName,
		IsBuiltIn:         false,
		PackID:            packID,
		PackName:          packName,
		GroupID:           groupID,
		ImagePath:         imagePath,
		SoundsDir:         soundsDir,
		CellSize:          safeCell,
		Cols:              safeCols,
		Rows:              safeRows,
		RowNames:          rowNames,
		ScaleFactor:       scaleFactor,
		FPS:               validFPS,
		StripGroundShadow: stripShadow,
		Dialogue:          dialogue,
	}
}

// ResolveSounds resolves each sound key to an absolute path, preferring per-skin sounds/ overrides.
func ResolveSounds(defaultSoundsDir, skinSoundsDir string) map[string]string {
	resolved := make(map[string]string, len(SoundKeys))
	for _, key := range SoundKeys {
		found := ""
		if skinSoundsDir != "" {
			for _, ext := range SoundOverrideExtensions {
				cand := filepath.Join(skinSoundsDir, key+"."+ext)
				if fileExists(cand) {
					found = cand
					break
				}
			}
		}
		if found == "" && defaultSoundsDir != "" {
			for _, ext := range SoundOverrideExtensions {
				cand := filepath.Join(defaultSoundsDir, key+"."+ext)
				if fileExists(cand) {
					found = cand
					break
				}
			}
		}
		if found != "" {
			resolved[key] = found
		}
	}
	return resolved
}

// LoadSpriteSheet decodes a PNG sprite sheet into a straight-alpha *image.NRGBA.
func LoadSpriteSheet(imagePath string) (*image.NRGBA, error) {
	f, err := os.Open(imagePath)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	img, _, err := image.Decode(f)
	if err != nil {
		return nil, err
	}
	if nrgba, ok := img.(*image.NRGBA); ok {
		return nrgba, nil
	}
	b := img.Bounds()
	dst := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	draw.Draw(dst, dst.Bounds(), img, b.Min, draw.Src)
	return dst, nil
}

// StripGroundShadow removes disconnected dark low-saturation shadow blobs in the bottom band (8-connected BFS).
func StripGroundShadow(img *image.NRGBA) {
	if img == nil {
		return
	}
	w := img.Bounds().Dx()
	h := img.Bounds().Dy()
	if w <= 0 || h <= 0 {
		return
	}
	total := w * h
	ratio := float64(w) / 192.0
	areaRatio := ratio * ratio
	minShadowY := int(math.Round(115.0 * ratio))
	if minShadowY >= h {
		minShadowY = h - 1
	}
	maxShadowH := int(math.Round(45.0 * ratio))
	minShadowPx := int(math.Round(32.0 * areaRatio))
	if minShadowPx < 16 {
		minShadowPx = 16
	}
	maxShadowPx := int(math.Round(2500.0 * areaRatio))

	seedRowFloor := minShadowY - 1
	if seedRowFloor < 0 {
		seedRowFloor = 0
	}

	vis := make([]uint8, total)
	queue := make([]int, 0, 512)
	px := img.Pix
	stride := img.Stride

	for start := minShadowY * w; start < total; start++ {
		sy := start / w
		sx := start % w
		if vis[start] != 0 || px[sy*stride+sx*4+3] == 0 {
			continue
		}
		queue = queue[:0]
		queue = append(queue, start)
		vis[start] = 1

		minX, maxX, minY, maxY := w, 0, h, 0
		lumaSum, satSum := 0, 0
		touchesUpper := false

		for head := 0; head < len(queue); head++ {
			cur := queue[head]
			cy := cur / w
			cx := cur % w
			if cy < minShadowY {
				touchesUpper = true
			}
			if cx < minX {
				minX = cx
			}
			if cx > maxX {
				maxX = cx
			}
			if cy < minY {
				minY = cy
			}
			if cy > maxY {
				maxY = cy
			}

			off := cy*stride + cx*4
			r := int(px[off])
			g := int(px[off+1])
			b := int(px[off+2])
			lumaSum += (r + g + b) / 3
			mx := r
			if g > mx {
				mx = g
			}
			if b > mx {
				mx = b
			}
			mn := r
			if g < mn {
				mn = g
			}
			if b < mn {
				mn = b
			}
			satSum += mx - mn

			yLo := cy - 1
			if yLo < seedRowFloor {
				yLo = seedRowFloor
			}
			yHi := cy + 1
			if yHi >= h {
				yHi = h - 1
			}
			xLo := cx - 1
			if xLo < 0 {
				xLo = 0
			}
			xHi := cx + 1
			if xHi >= w {
				xHi = w - 1
			}
			for ny := yLo; ny <= yHi; ny++ {
				rowIdx := ny * w
				rowOff := ny * stride
				for nx := xLo; nx <= xHi; nx++ {
					nidx := rowIdx + nx
					if vis[nidx] == 0 && px[rowOff+nx*4+3] > 0 {
						vis[nidx] = 1
						queue = append(queue, nidx)
					}
				}
			}
		}

		if touchesUpper {
			continue
		}
		count := len(queue)
		compW := maxX - minX + 1
		compH := maxY - minY + 1
		avgLuma := lumaSum / count
		avgSat := satSum / count

		if minY >= minShadowY && compH <= maxShadowH && compW >= compH &&
			count >= minShadowPx && count <= maxShadowPx &&
			avgLuma <= 65 && avgSat <= 18 {
			for _, idx := range queue {
				py := idx / w
				pxi := idx % w
				off := py*stride + pxi*4
				px[off] = 0
				px[off+1] = 0
				px[off+2] = 0
				px[off+3] = 0
			}
		}
	}
}

func readImageDimensions(path string) (int, int, error) {
	f, err := os.Open(path)
	if err != nil {
		return 0, 0, err
	}
	defer f.Close()
	cfg, _, err := image.DecodeConfig(f)
	if err != nil {
		return 0, 0, err
	}
	return cfg.Width, cfg.Height, nil
}

func fileExists(p string) bool {
	info, err := os.Stat(p)
	return err == nil && !info.IsDir()
}

func dirExists(p string) bool {
	info, err := os.Stat(p)
	return err == nil && info.IsDir()
}

func coalesceInt(a, b *int) *int {
	if a != nil {
		return a
	}
	return b
}

func coalesceFloat(a, b *float64) *float64 {
	if a != nil {
		return a
	}
	return b
}

func coalesceBool(a, b *bool) *bool {
	if a != nil {
		return a
	}
	return b
}

func coalesceStrings(a, b []string) []string {
	if len(a) > 0 {
		return a
	}
	return b
}

func clampFloat(v, lo, hi float64) float64 {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}
