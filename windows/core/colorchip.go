package core

import (
	"image"
	"math"
)

var (
	snowWhiteLumaLUT     [256]float32
	obsidianBlackLumaLUT [256]float32
)

func init() {
	for i := 0; i < 256; i++ {
		luma := float64(i) / 255.0
		snowWhiteLumaLUT[i] = float32(0.22 + 0.78*math.Pow(luma, 0.72))
		obsidianBlackLumaLUT[i] = float32(0.12 + 0.27*math.Pow(luma, 1.55))
	}
}

// ApplyColorChip mutates an NRGBA cell image in place using the exact macOS color chip formulas.
func ApplyColorChip(img *image.NRGBA, chip ColorChip) {
	if img == nil || chip == ChipOriginal {
		return
	}
	w := img.Bounds().Dx()
	h := img.Bounds().Dy()
	px := img.Pix
	stride := img.Stride

	for y := 0; y < h; y++ {
		rowOff := y * stride
		for x := 0; x < w; x++ {
			p := rowOff + x*4
			a8 := px[p+3]
			if a8 == 0 {
				continue
			}
			r := float32(px[p]) / 255.0
			g := float32(px[p+1]) / 255.0
			b := float32(px[p+2]) / 255.0

			maxC := r
			if g > maxC {
				maxC = g
			}
			if b > maxC {
				maxC = b
			}
			if maxC < 0.21 {
				continue
			}

			minC := r
			if g < minC {
				minC = g
			}
			if b < minC {
				minC = b
			}
			var sat float32
			if maxC > 0.001 {
				sat = (maxC - minC) / maxC
			}
			luma := 0.299*r + 0.587*g + 0.114*b
			lumaIdx := int(math.Round(float64(luma * 255.0)))
			if lumaIdx < 0 {
				lumaIdx = 0
			} else if lumaIdx > 255 {
				lumaIdx = 255
			}

			nr, ng, nb := r, g, b
			switch chip {
			case ChipSnowWhite:
				lifted := snowWhiteLumaLUT[lumaIdx]
				tr := minF32(1.0, lifted*0.96+0.03)
				tg := minF32(1.0, lifted*0.98+0.03)
				tb := minF32(1.0, lifted*1.02+0.05)
				nr = r*0.16 + tr*0.84
				ng = g*0.16 + tg*0.84
				nb = b*0.18 + tb*0.82
			case ChipObsidianBlack:
				if sat < 0.22 {
					v := obsidianBlackLumaLUT[lumaIdx]
					nr = v * 0.94
					ng = v * 0.97
					nb = minF32(1.0, v*1.06)
				} else if luma < 0.74 {
					v := 0.15 + 0.36*luma
					nr = r*0.32 + v*0.62
					ng = g*0.36 + v*0.64
					nb = minF32(1.0, b*0.42+v*0.68)
				} else {
					nr = minF32(1.0, luma*0.76)
					ng = minF32(1.0, luma*0.96+0.03)
					nb = minF32(1.0, luma*1.04+0.05)
				}
			case ChipAuroraBlue:
				if sat < 0.22 {
					nr = luma * 0.44
					ng = luma * 0.76
					nb = minF32(1.0, luma*0.98+0.04)
				} else if luma > 0.80 {
					nr = minF32(1.0, maxC*0.65)
					ng = minF32(1.0, maxC*0.95+0.03)
					nb = minF32(1.0, maxC*1.04+0.04)
				} else {
					nr = maxC * 0.15
					ng = minF32(1.0, maxC*0.76)
					nb = minF32(1.0, maxC*1.04+0.03)
				}
			case ChipCrimson:
				if sat < 0.22 {
					nr = minF32(1.0, luma*0.94+0.05)
					ng = luma * 0.23
					nb = luma * 0.27
				} else if luma > 0.78 {
					nr = minF32(1.0, maxC*1.04+0.04)
					ng = minF32(1.0, maxC*0.50)
					nb = minF32(1.0, maxC*0.44)
				} else {
					nr = minF32(1.0, maxC*1.02+0.04)
					ng = maxC * 0.16
					nb = maxC * 0.21
				}
			}

			px[p] = clampU8(nr * 255.0)
			px[p+1] = clampU8(ng * 255.0)
			px[p+2] = clampU8(nb * 255.0)
		}
	}
}

type cellKey struct {
	row   int
	frame int
}

// SpriteRenderer caches extracted & color-filtered cells and produces premultiplied BGRA frames.
type SpriteRenderer struct {
	skinID string
	chip   ColorChip
	cache  map[cellKey]*image.NRGBA
	buf    []byte
}

func NewSpriteRenderer() *SpriteRenderer {
	return &SpriteRenderer{
		cache: make(map[cellKey]*image.NRGBA, 64),
	}
}

func (sr *SpriteRenderer) Clear() {
	sr.cache = make(map[cellKey]*image.NRGBA, 64)
}

// ExtractCell extracts a cell from sheet, applies optional StripGroundShadow and ColorChip, and caches it.
func (sr *SpriteRenderer) ExtractCell(sheet *image.NRGBA, spec *SkinSpec, row, frame int, chip ColorChip) *image.NRGBA {
	if sheet == nil || spec == nil {
		return nil
	}
	if sr.skinID != spec.ID || sr.chip != chip {
		sr.skinID = spec.ID
		sr.chip = chip
		sr.cache = make(map[cellKey]*image.NRGBA, 64)
	}
	safeRows := spec.Rows
	if safeRows < 1 {
		safeRows = 1
	}
	safeCols := spec.Cols
	if safeCols < 1 {
		safeCols = 1
	}
	if row < 0 {
		row = 0
	} else if row >= safeRows {
		row = safeRows - 1
	}
	frame = ((frame % safeCols) + safeCols) % safeCols

	key := cellKey{row: row, frame: frame}
	if hit, ok := sr.cache[key]; ok {
		return hit
	}

	cellSize := spec.CellSize
	if cellSize < 1 {
		cellSize = 1
	}
	b := sheet.Bounds()
	srcX := frame * cellSize
	srcY := row * cellSize
	if srcX+cellSize > b.Dx() {
		srcX = b.Dx() - cellSize
		if srcX < 0 {
			srcX = 0
		}
	}
	if srcY+cellSize > b.Dy() {
		srcY = b.Dy() - cellSize
		if srcY < 0 {
			srcY = 0
		}
	}
	cw := cellSize
	if srcX+cw > b.Dx() {
		cw = b.Dx() - srcX
	}
	ch := cellSize
	if srcY+ch > b.Dy() {
		ch = b.Dy() - srcY
	}
	cell := image.NewNRGBA(image.Rect(0, 0, cw, ch))
	for y := 0; y < ch; y++ {
		sOff := (srcY+y)*sheet.Stride + srcX*4
		dOff := y * cell.Stride
		copy(cell.Pix[dOff:dOff+cw*4], sheet.Pix[sOff:sOff+cw*4])
	}

	if spec.StripGroundShadow {
		StripGroundShadow(cell)
	}
	if chip != ChipOriginal {
		ApplyColorChip(cell, chip)
	}

	if len(sr.cache) > 256 {
		sr.cache = make(map[cellKey]*image.NRGBA, 64)
	}
	sr.cache[key] = cell
	return cell
}

// RenderFrameBGRA renders hover aura, energy rings, aspect-fit sprite (optionally mirrored), and particles
// into a top-down premultiplied BGRA byte slice ready for Win32 UpdateLayeredWindow.
// The returned slice is backed by SpriteRenderer's reusable internal buffer and is overwritten on the next call.
func (sr *SpriteRenderer) RenderFrameBGRA(
	sheet *image.NRGBA,
	spec *SkinSpec,
	row, frame int,
	mirrored bool,
	chip ColorChip,
	canvasW, canvasH, spriteW, spriteH int,
	hoverOffsetY float64,
	auraAlpha float64,
	sparks []Spark,
	rings []EnergyRing,
) []byte {
	if canvasW < 1 {
		canvasW = 1
	}
	if canvasH < 1 {
		canvasH = 1
	}
	need := canvasW * canvasH * 4
	if cap(sr.buf) < need {
		sr.buf = make([]byte, need)
	} else {
		sr.buf = sr.buf[:need]
		clear(sr.buf)
	}
	buf := sr.buf

	cell := sr.ExtractCell(sheet, spec, row, frame, chip)
	if cell == nil {
		return buf
	}

	cx := float64(canvasW) * 0.5
	cy := float64(canvasH)*0.5 + hoverOffsetY

	// 1. Subtle hover aura underneath sprite
	if auraAlpha > 0.01 {
		ar, ag, ab := chipAuraRGB(chip)
		radius := float64(spriteW) * 0.44
		drawSoftGlowBGRA(buf, canvasW, canvasH, cx, cy+float64(spriteH)*0.08, radius, ar, ag, ab, auraAlpha*0.30)
	}

	// 2. Expanding energy rings
	for _, ring := range rings {
		if ring.Life <= 0 {
			continue
		}
		rr, rg, rb := uint8(130), uint8(220), uint8(255)
		if ring.Warm {
			rr, rg, rb = 255, 190, 120
		}
		drawRingBGRA(buf, canvasW, canvasH, cx, cy, ring.Radius, 2.2, rr, rg, rb, ring.Life*0.75)
	}

	// 3. Aspect-fit bilinear-scaled sprite cell (with optional horizontal mirror)
	if spriteW < 1 {
		spriteW = 1
	}
	if spriteH < 1 {
		spriteH = 1
	}
	cw := cell.Bounds().Dx()
	ch := cell.Bounds().Dy()
	fitScale := math.Min(float64(spriteW)/float64(cw), float64(spriteH)/float64(ch))
	dstW := int(math.Round(float64(cw) * fitScale))
	dstH := int(math.Round(float64(ch) * fitScale))
	if dstW < 1 {
		dstW = 1
	}
	if dstH < 1 {
		dstH = 1
	}
	dstX0 := int(math.Round(cx - float64(dstW)*0.5))
	dstY0 := int(math.Round(cy - float64(dstH)*0.5))

	blitScaledBilinearBGRA(buf, canvasW, canvasH, cell, dstX0, dstY0, dstW, dstH, mirrored)

	// 4. Spark / Star / Heart particles on top
	for _, sp := range sparks {
		if sp.Life <= 0 {
			continue
		}
		px := cx + sp.X
		py := cy + sp.Y
		var srC, sgC, sbC uint8
		switch sp.Kind {
		case SparkHeart:
			srC, sgC, sbC = 255, 115, 165
		case SparkStar:
			srC, sgC, sbC = 255, 232, 130
		default:
			srC, sgC, sbC = 145, 230, 255
		}
		drawSoftGlowBGRA(buf, canvasW, canvasH, px, py, sp.Size*1.6, srC, sgC, sbC, sp.Life*0.95)
	}

	return buf
}

// MakeTrayIconBGRA renders a clean square icon (e.g. 32x32) from row 0, frame 0 for Windows tray icon creation.
func MakeTrayIconBGRA(sheet *image.NRGBA, spec *SkinSpec, size int) []byte {
	if size < 16 {
		size = 32
	}
	sr := NewSpriteRenderer()
	return sr.RenderFrameBGRA(sheet, spec, 0, 0, false, ChipOriginal, size, size, size-2, size-2, 0, 0.25, nil, nil)
}

func chipAuraRGB(chip ColorChip) (uint8, uint8, uint8) {
	switch chip {
	case ChipSnowWhite:
		return 235, 245, 255
	case ChipObsidianBlack:
		return 125, 185, 255
	case ChipAuroraBlue:
		return 95, 210, 255
	case ChipCrimson:
		return 255, 110, 125
	default:
		return 135, 220, 255
	}
}

func blitScaledBilinearBGRA(dst []byte, dstStrideW, dstH int, src *image.NRGBA, x0, y0, outW, outH int, mirrored bool) {
	sw := src.Bounds().Dx()
	sh := src.Bounds().Dy()
	if sw <= 0 || sh <= 0 || outW <= 0 || outH <= 0 {
		return
	}
	scaleX := float64(sw) / float64(outW)
	scaleY := float64(sh) / float64(outH)

	for dy := 0; dy < outH; dy++ {
		ty := y0 + dy
		if ty < 0 || ty >= dstH {
			continue
		}
		syF := (float64(dy)+0.5)*scaleY - 0.5
		if syF < 0 {
			syF = 0
		} else if syF > float64(sh-1) {
			syF = float64(sh - 1)
		}
		y1 := int(syF)
		y2 := y1 + 1
		if y2 >= sh {
			y2 = sh - 1
		}
		wy := syF - float64(y1)
		wy0 := 1.0 - wy

		for dx := 0; dx < outW; dx++ {
			tx := x0 + dx
			if tx < 0 || tx >= dstStrideW {
				continue
			}
			sampleDX := dx
			if mirrored {
				sampleDX = outW - 1 - dx
			}
			sxF := (float64(sampleDX)+0.5)*scaleX - 0.5
			if sxF < 0 {
				sxF = 0
			} else if sxF > float64(sw-1) {
				sxF = float64(sw - 1)
			}
			x1 := int(sxF)
			x2 := x1 + 1
			if x2 >= sw {
				x2 = sw - 1
			}
			wx := sxF - float64(x1)
			wx0 := 1.0 - wx

			w00 := wx0 * wy0
			w10 := wx * wy0
			w01 := wx0 * wy
			w11 := wx * wy

			p00 := y1*src.Stride + x1*4
			p10 := y1*src.Stride + x2*4
			p01 := y2*src.Stride + x1*4
			p11 := y2*src.Stride + x2*4

			a00 := float64(src.Pix[p00+3]) / 255.0
			a10 := float64(src.Pix[p10+3]) / 255.0
			a01 := float64(src.Pix[p01+3]) / 255.0
			a11 := float64(src.Pix[p11+3]) / 255.0

			sa := a00*w00 + a10*w10 + a01*w01 + a11*w11
			if sa <= 0.002 {
				continue
			}
			// Premultiplied interpolation avoids dark fringes along transparent edges
			srP := (float64(src.Pix[p00])*a00*w00 + float64(src.Pix[p10])*a10*w10 + float64(src.Pix[p01])*a01*w01 + float64(src.Pix[p11])*a11*w11)
			sgP := (float64(src.Pix[p00+1])*a00*w00 + float64(src.Pix[p10+1])*a10*w10 + float64(src.Pix[p01+1])*a01*w01 + float64(src.Pix[p11+1])*a11*w11)
			sbP := (float64(src.Pix[p00+2])*a00*w00 + float64(src.Pix[p10+2])*a10*w10 + float64(src.Pix[p01+2])*a01*w01 + float64(src.Pix[p11+2])*a11*w11)

			blendPremulOverBGRA(dst, (ty*dstStrideW+tx)*4, sbP, sgP, srP, sa)
		}
	}
}

func drawSoftGlowBGRA(dst []byte, w, h int, cx, cy, radius float64, r, g, b uint8, alpha float64) {
	if radius <= 0.5 || alpha <= 0.004 {
		return
	}
	minX := int(math.Floor(cx - radius))
	maxX := int(math.Ceil(cx + radius))
	minY := int(math.Floor(cy - radius))
	maxY := int(math.Ceil(cy + radius))
	if minX < 0 {
		minX = 0
	}
	if minY < 0 {
		minY = 0
	}
	if maxX >= w {
		maxX = w - 1
	}
	if maxY >= h {
		maxY = h - 1
	}
	invR := 1.0 / radius
	for y := minY; y <= maxY; y++ {
		dy := (float64(y) + 0.5 - cy) * invR
		dy2 := dy * dy
		for x := minX; x <= maxX; x++ {
			dx := (float64(x) + 0.5 - cx) * invR
			d2 := dx*dx + dy2
			if d2 >= 1.0 {
				continue
			}
			falloff := 1.0 - math.Sqrt(d2)
			a := alpha * falloff * falloff
			if a <= 0.002 {
				continue
			}
			blendPremulOverBGRA(dst, (y*w+x)*4, float64(b)*a, float64(g)*a, float64(r)*a, a)
		}
	}
}

func drawRingBGRA(dst []byte, w, h int, cx, cy, radius, thickness float64, r, g, b uint8, alpha float64) {
	if radius <= 1 || alpha <= 0.004 {
		return
	}
	outer := radius + thickness
	minX := int(math.Floor(cx - outer))
	maxX := int(math.Ceil(cx + outer))
	minY := int(math.Floor(cy - outer))
	maxY := int(math.Ceil(cy + outer))
	if minX < 0 {
		minX = 0
	}
	if minY < 0 {
		minY = 0
	}
	if maxX >= w {
		maxX = w - 1
	}
	if maxY >= h {
		maxY = h - 1
	}
	for y := minY; y <= maxY; y++ {
		dy := float64(y) + 0.5 - cy
		for x := minX; x <= maxX; x++ {
			dx := float64(x) + 0.5 - cx
			dist := math.Sqrt(dx*dx + dy*dy)
			diff := math.Abs(dist - radius)
			if diff >= thickness {
				continue
			}
			a := alpha * (1.0 - diff/thickness)
			blendPremulOverBGRA(dst, (y*w+x)*4, float64(b)*a, float64(g)*a, float64(r)*a, a)
		}
	}
}

func blendPremulOverBGRA(dst []byte, off int, sbP, sgP, srP, sa float64) {
	inv := 1.0 - sa
	outB := sbP + float64(dst[off])*inv
	outG := sgP + float64(dst[off+1])*inv
	outR := srP + float64(dst[off+2])*inv
	outA := sa*255.0 + float64(dst[off+3])*inv
	if outA > 255.0 {
		outA = 255.0
	}
	if outB > outA {
		outB = outA
	}
	if outG > outA {
		outG = outA
	}
	if outR > outA {
		outR = outA
	}
	dst[off] = clampU8(float32(outB))
	dst[off+1] = clampU8(float32(outG))
	dst[off+2] = clampU8(float32(outR))
	dst[off+3] = clampU8(float32(outA))
}

func minF32(a, b float32) float32 {
	if a < b {
		return a
	}
	return b
}

func clampU8(v float32) uint8 {
	if v <= 0 {
		return 0
	}
	if v >= 255 {
		return 255
	}
	return uint8(math.Round(float64(v)))
}
