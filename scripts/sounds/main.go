// Command sounds synthesizes the board's sounds into a folder of WAV files:
//
//	go run ./scripts/sounds app/Sounds
//
// Every sound is built here from noise, sine partials and filters, so the
// app ships no recorded audio and the files can always be regenerated.
package main

import (
	"encoding/binary"
	"fmt"
	"math"
	"math/rand/v2"
	"os"
	"path/filepath"
)

// sampleRate is CD rate: AVAudioPlayer plays it everywhere without resampling.
const sampleRate = 44100

// track is one mono sound being mixed, in samples of -1…1.
type track []float64

func newTrack(seconds float64) track { return make(track, int(seconds*sampleRate)) }

// mix adds other into t starting at `at` seconds, scaled by gain.
func (t track) mix(other track, at, gain float64) {
	start := int(at * sampleRate)
	for i, v := range other {
		if start+i < len(t) {
			t[start+i] += v * gain
		}
	}
}

// noise is seeded so every regeneration writes identical files.
var noise = rand.New(rand.NewPCG(7, 11))

// bandNoise is a burst of white noise through a band-pass filter whose
// centre slides from `from` to `to` Hz, shaped by env.
func bandNoise(seconds, from, to, q float64, env func(t float64) float64) track {
	out := newTrack(seconds)
	var x1, x2, y1, y2 float64
	for i := range out {
		t := float64(i) / sampleRate
		f := from * math.Pow(to/from, t/seconds)
		w := 2 * math.Pi * f / sampleRate
		alpha := math.Sin(w) / (2 * q)
		a0 := 1 + alpha
		x := noise.Float64()*2 - 1
		y := (alpha*x - alpha*x2 + 2*math.Cos(w)*y1 - (1-alpha)*y2) / a0
		x2, x1, y2, y1 = x1, x, y1, y
		out[i] = y * env(t)
	}
	return out
}

// tone is a sine whose pitch glides exponentially from `from` to `to` Hz.
func tone(seconds, from, to float64, env func(t float64) float64) track {
	out := newTrack(seconds)
	phase := 0.0
	for i := range out {
		t := float64(i) / sampleRate
		phase += 2 * math.Pi * from * math.Pow(to/from, t/seconds) / sampleRate
		out[i] = math.Sin(phase) * env(t)
	}
	return out
}

// bell is a struck tone: a few inharmonic partials, the high ones dying first.
func bell(freq, decay float64) track {
	out := newTrack(decay * 4)
	for _, p := range []struct{ ratio, gain, life float64 }{{1, 1, 1}, {2.01, 0.45, 0.6}, {3.02, 0.2, 0.35}, {4.17, 0.12, 0.2}} {
		out.mix(tone(decay*4, freq*p.ratio, freq*p.ratio, fade(0.004, decay*p.life)), 0, p.gain)
	}
	return out
}

// fade is an envelope with a short linear attack and an exponential decay.
func fade(attack, decay float64) func(float64) float64 {
	return func(t float64) float64 {
		if t < attack {
			return t / attack
		}
		return math.Exp(-(t - attack) / decay)
	}
}

// swell rises as a power curve to full at `seconds`.
func swell(seconds, power float64) func(float64) float64 {
	return func(t float64) float64 { return math.Pow(math.Min(t/seconds, 1), power) }
}

// knock is a piece set down on a wooden board: a woody resonance, a bright
// tick on top and a short low thump. brightness scales the tick's pitch.
func knock(brightness float64) track {
	out := newTrack(0.18)
	out.mix(bandNoise(0.18, 1900*brightness, 1700*brightness, 5, fade(0.0008, 0.010)), 0, 2.2)
	out.mix(bandNoise(0.18, 720, 680, 8, fade(0.001, 0.028)), 0, 3.2)
	out.mix(tone(0.18, 230, 130, fade(0.002, 0.030)), 0, 0.5)
	return out
}

func move() track { return knock(1) }

// capture: a harder knock with a second, lower bounce right behind it.
func capture() track {
	out := newTrack(0.25)
	out.mix(knock(1.35), 0, 1.1)
	out.mix(knock(0.85), 0.022, 0.7)
	return out
}

// castle: king and rook landing one after the other.
func castle() track {
	out := newTrack(0.32)
	out.mix(knock(1), 0, 1)
	out.mix(knock(0.9), 0.11, 0.85)
	return out
}

func check() track {
	out := newTrack(0.7)
	out.mix(knock(1.1), 0, 1)
	out.mix(bell(1046.5, 0.12), 0.01, 0.35)
	return out
}

// checkmate: the knock, then a low minor chord that rings out.
func checkmate() track {
	out := newTrack(1.8)
	out.mix(knock(0.9), 0, 1)
	for i, f := range []float64{110, 164.8, 220, 261.6} {
		out.mix(bell(f, 0.45), 0.02+float64(i)*0.012, 0.32)
	}
	return out
}

// promotion: a quick rising arpeggio.
func promotion() track {
	out := newTrack(0.9)
	out.mix(knock(1.1), 0, 1)
	for i, f := range []float64{1046.5, 1318.5, 1568, 2093} {
		out.mix(bell(f, 0.09), 0.05+float64(i)*0.055, 0.22)
	}
	return out
}

func gameStart() track {
	out := newTrack(1.2)
	out.mix(bell(784, 0.18), 0, 0.4)
	out.mix(bell(1046.5, 0.22), 0.14, 0.4)
	return out
}

// lowOnTime: three short ticks, like a clock nagging.
func lowOnTime() track {
	out := newTrack(0.75)
	for i := range 3 {
		out.mix(tone(0.12, 1480, 1480, fade(0.002, 0.025)), float64(i)*0.2, 0.5)
		out.mix(bandNoise(0.05, 4000, 4000, 3, fade(0.0005, 0.004)), float64(i)*0.2, 0.8)
	}
	return out
}

// riser builds up to a landing `seconds` away (the app stops it there):
// a tone gliding up an octave pair under a widening hiss.
func riser(seconds, low, high float64) track {
	out := newTrack(seconds + 0.3)
	out.mix(tone(seconds+0.3, low, high, swell(seconds, 2.2)), 0, 0.45)
	out.mix(tone(seconds+0.3, low*1.5, high*1.5, swell(seconds, 3)), 0, 0.2)
	out.mix(bandNoise(seconds+0.3, low*2, high*5, 1.4, swell(seconds, 2.5)), 0, 1.6)
	return out
}

// impact: a deep thump with a burst of low noise.
func impact(depth float64) track {
	out := newTrack(0.9)
	out.mix(tone(0.9, 140*depth, 42*depth, fade(0.002, 0.18)), 0, 1)
	out.mix(bandNoise(0.9, 500, 120, 1.2, fade(0.001, 0.07)), 0, 1.6)
	return out
}

// brilliant: the landing — impact, then a bright major-seventh shimmer.
func brilliant() track {
	out := newTrack(2.4)
	out.mix(impact(1), 0, 0.9)
	for i, f := range []float64{1318.5, 1661.2, 1975.5, 2489, 2637} {
		out.mix(bell(f, 0.35), 0.03+float64(i)*0.05, 0.16)
	}
	out.mix(bandNoise(1.4, 9000, 6000, 1, fade(0.02, 0.35)), 0.03, 0.25)
	return out
}

// cinematicLand: a heavier landing with a low open fifth ringing under it.
func cinematicLand() track {
	out := newTrack(2)
	out.mix(impact(0.8), 0, 1)
	for _, f := range []float64{73.4, 110, 146.8} {
		out.mix(bell(f, 0.4), 0.01, 0.3)
	}
	return out
}

// sounds maps each file the app loads (see Sound in Sounds.swift) to its
// synthesizer and its loudness relative to full scale.
var sounds = map[string]struct {
	make func() track
	peak float64
}{
	"move":                 {move, 0.6},
	"capture":              {capture, 0.75},
	"castle":               {castle, 0.65},
	"check":                {check, 0.7},
	"checkmate":            {checkmate, 0.8},
	"promotion":            {promotion, 0.7},
	"game-start":           {gameStart, 0.55},
	"low-on-time":          {lowOnTime, 0.55},
	"brilliant-move-start": {func() track { return riser(0.62, 220, 880) }, 0.55},
	"brilliant":            {brilliant, 0.85},
	"cinematic-move-start": {func() track { return riser(0.62, 110, 440) }, 0.55},
	"cinematic-move-land":  {cinematicLand, 0.85},
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: go run ./scripts/sounds <folder>")
		os.Exit(2)
	}
	for name, s := range sounds {
		path := filepath.Join(os.Args[1], name+".wav")
		if err := os.WriteFile(path, wav(finish(s.make(), s.peak)), 0o644); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	}
}

// finish scales a sound to its peak and fades its last 20 ms so it never clicks.
func finish(t track, peak float64) track {
	loudest := 0.0
	for _, v := range t {
		loudest = math.Max(loudest, math.Abs(v))
	}
	tail := int(0.02 * sampleRate)
	for i := range t {
		t[i] *= peak / loudest
		if left := len(t) - i; left < tail {
			t[i] *= float64(left) / float64(tail)
		}
	}
	return t
}

// wav encodes a track as 16-bit mono PCM.
func wav(t track) []byte {
	data := make([]byte, 0, 44+2*len(t))
	data = append(data, "RIFF"...)
	data = binary.LittleEndian.AppendUint32(data, uint32(36+2*len(t)))
	data = append(data, "WAVEfmt "...)
	data = binary.LittleEndian.AppendUint32(data, 16)
	data = binary.LittleEndian.AppendUint16(data, 1) // PCM
	data = binary.LittleEndian.AppendUint16(data, 1) // mono
	data = binary.LittleEndian.AppendUint32(data, sampleRate)
	data = binary.LittleEndian.AppendUint32(data, sampleRate*2)
	data = binary.LittleEndian.AppendUint16(data, 2)
	data = binary.LittleEndian.AppendUint16(data, 16)
	data = append(data, "data"...)
	data = binary.LittleEndian.AppendUint32(data, uint32(2*len(t)))
	for _, v := range t {
		data = binary.LittleEndian.AppendUint16(data, uint16(int16(math.Round(v*math.MaxInt16))))
	}
	return data
}
