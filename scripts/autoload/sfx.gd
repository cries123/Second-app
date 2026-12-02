extends Node
## Procedural sound effects. Registered as the "Sfx" autoload.
##
## Every sound is synthesised in code into a 16-bit mono AudioStreamWAV at
## 22050 Hz, so the game ships without audio files. Streams are cached; a
## background thread warms the whole cache right after startup, and any sound
## requested before the thread reaches it is generated on the spot.
##
##   Sfx.play("cash")                         one-shot, non-positional
##   Sfx.play_at("crash", pos)                one-shot, positional
##   var rain := Sfx.loop("rain", -8.0)       looping AudioStreamPlayer
##   var siren := Sfx.loop_3d("siren", car)   looping AudioStreamPlayer3D
##   my_player.stream = Sfx.stream("engine")  raw cached stream

const SR := 22050
const TAB := 2048
const LOOPS: Array[String] = ["rain", "city", "siren", "alarm", "engine", "rob", "heartbeat"]
const ONE_SHOTS: Array[String] = [
	"step", "cash", "stash", "buy", "deny", "click", "hover", "busted",
	"escape", "star", "door", "crash", "win", "radio",
]
const STEP_VARIANTS := 4
const AMBIENCE: Array[String] = ["rain", "city"]
const POOL_SIZE := 8
const POOL_3D_SIZE := 12

var _cache := {}
var _mutex := Mutex.new()
var _warned := {}
var _thread: Thread = null
var _quit := false
var _warm_done := false
var _warm_ms := 0.0
var _pool: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_i := 0
var _pool_3d_i := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("SFX")
	_ensure_bus("Ambience")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in POOL_3D_SIZE:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 8.0
		p3.max_distance = 70.0
		add_child(p3)
		_pool_3d.append(p3)
	set_master_volume(float(Game.settings.get("volume", 0.8)))
	Game.settings_changed.connect(_on_settings_changed)
	_thread = Thread.new()
	_thread.start(_warm_all)


func _exit_tree() -> void:
	_quit = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# ---------------------------------------------------------------- public API

## All sound names accepted by the functions below.
func names() -> Array[String]:
	var out: Array[String] = []
	out.append_array(LOOPS)
	out.append_array(ONE_SHOTS)
	return out


func has(sound: String) -> bool:
	return _is_known(sound)


## Cached stream for a sound, generating it if needed. "step" returns one of
## its variants at random. Unknown names return null.
func stream(sound: String) -> AudioStream:
	var key := sound
	if sound == "step":
		key = "step#%d" % (randi() % STEP_VARIANTS)
	_mutex.lock()
	var s: AudioStream = _cache.get(key)
	_mutex.unlock()
	if s != null:
		return s
	if not _is_known(key):
		if not _warned.has(sound):
			_warned[sound] = true
			push_warning("Sfx: unknown sound '%s'" % sound)
		return null
	s = _generate(key)
	_mutex.lock()
	if _cache.has(key):
		s = _cache[key]
	else:
		_cache[key] = s
	_mutex.unlock()
	return s


## Non-positional one-shot.
func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := stream(sound)
	if s == null:
		return
	var p := _pool[_pool_i]
	for i in POOL_SIZE:
		var c := _pool[(_pool_i + i) % POOL_SIZE]
		if not c.playing:
			p = c
			break
	_pool_i = (_pool_i + 1) % POOL_SIZE
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.01, pitch)
	p.play()


## Positional one-shot at a world position.
func play_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := stream(sound)
	if s == null:
		return
	var p := _pool_3d[_pool_3d_i]
	for i in POOL_3D_SIZE:
		var c := _pool_3d[(_pool_3d_i + i) % POOL_3D_SIZE]
		if not c.playing:
			p = c
			break
	_pool_3d_i = (_pool_3d_i + 1) % POOL_3D_SIZE
	p.stream = s
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.01, pitch)
	p.play()


## Starts and returns a non-positional looping player parented to Sfx. The
## caller owns it: adjust volume_db / pitch_scale, queue_free() when done.
func loop(sound: String, volume_db: float = 0.0) -> AudioStreamPlayer:
	var s := stream(sound)
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = volume_db
	p.bus = "Ambience" if sound in AMBIENCE else "SFX"
	add_child(p)
	p.play()
	return p


## Starts and returns a looping positional player added as a child of `parent`.
func loop_3d(sound: String, parent: Node3D, volume_db: float = 0.0, max_distance: float = 80.0) -> AudioStreamPlayer3D:
	var s := stream(sound)
	if s == null or parent == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db
	p.unit_size = 10.0
	p.max_distance = max_distance
	p.bus = "SFX"
	if parent.is_inside_tree():
		parent.add_child(p)
		p.play()
	else:
		p.autoplay = true
		parent.add_child(p)
	return p


## Master volume, 0..1 linear.
func set_master_volume(v: float) -> void:
	var master := AudioServer.get_bus_index("Master")
	v = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_mute(master, v <= 0.001)
	AudioServer.set_bus_volume_db(master, linear_to_db(maxf(v, 0.001)))


## True once the background thread has generated every sound.
func is_warm() -> bool:
	return _warm_done


## Blocks until every sound is generated (optional, e.g. behind a loading screen).
func wait_until_warm() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# ---------------------------------------------------------------- internals

func _on_settings_changed() -> void:
	set_master_volume(float(Game.settings.get("volume", 0.8)))


func _ensure_bus(bus: String) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus)
	AudioServer.set_bus_send(idx, "Master")


func _is_known(key: String) -> bool:
	if key.begins_with("step#"):
		var v := key.substr(5)
		return v.is_valid_int() and int(v) >= 0 and int(v) < STEP_VARIANTS
	return key in LOOPS or key in ONE_SHOTS


func _all_keys() -> Array[String]:
	var keys: Array[String] = ["click", "hover", "rain", "city"]
	for i in STEP_VARIANTS:
		keys.append("step#%d" % i)
	keys.append_array(["rob", "cash", "alarm", "siren", "star", "heartbeat", "radio", "engine",
		"door", "stash", "buy", "deny", "busted", "escape", "crash", "win"])
	return keys


func _warm_all() -> void:
	var t0 := Time.get_ticks_usec()
	for key in _all_keys():
		if _quit:
			return
		_mutex.lock()
		var cached := _cache.has(key)
		_mutex.unlock()
		if cached:
			continue
		var s := _generate(key)
		_mutex.lock()
		if not _cache.has(key):
			_cache[key] = s
		_mutex.unlock()
	_warm_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_warm_done = true


func _generate(key: String) -> AudioStreamWAV:
	if key.begins_with("step#"):
		return _to_stream(_g_step(int(key.substr(5))), 0.5, false)
	match key:
		"rain":
			return _to_stream(_g_rain(), 0.6, true)
		"city":
			return _to_stream(_g_city(), 0.55, true)
		"siren":
			return _to_stream(_g_siren(), 0.8, true)
		"alarm":
			return _to_stream(_g_alarm(), 0.8, true)
		"engine":
			return _to_stream(_g_engine(), 0.8, true)
		"rob":
			return _to_stream(_g_rob(), 0.7, true)
		"heartbeat":
			return _to_stream(_g_heartbeat(), 0.85, true)
		"cash":
			return _to_stream(_g_cash(), 0.85, false)
		"stash":
			return _to_stream(_g_stash(), 0.85, false)
		"buy":
			return _to_stream(_g_buy(), 0.7, false)
		"deny":
			return _to_stream(_g_deny(), 0.7, false)
		"click":
			return _to_stream(_g_click(), 0.5, false)
		"hover":
			return _to_stream(_g_hover(), 0.22, false)
		"busted":
			return _to_stream(_g_busted(), 0.95, false)
		"escape":
			return _to_stream(_g_escape(), 0.75, false)
		"star":
			return _to_stream(_g_star(), 0.85, false)
		"door":
			return _to_stream(_g_door(), 0.8, false)
		"crash":
			return _to_stream(_g_crash(), 0.95, false)
		"win":
			return _to_stream(_g_win(), 0.85, false)
		"radio":
			return _to_stream(_g_radio(), 0.6, false)
	return null


## Normalises to `peak` and packs into a 16-bit mono AudioStreamWAV.
static func _to_stream(b: PackedFloat32Array, peak: float, looped: bool) -> AudioStreamWAV:
	var n := b.size()
	if not looped:
		var fade := mini(n, int(0.004 * SR))
		for i in fade:
			b[n - 1 - i] *= float(i) / fade
	var sorted := b.duplicate()
	sorted.sort()
	var mx := maxf(absf(sorted[0]), absf(sorted[n - 1]))
	var k := 32767.0 * peak / maxf(mx, 0.000001)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(b[i] * k))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.stereo = false
	s.data = bytes
	if looped:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = n
	return s


# ---------------------------------------------------------------- synthesis helpers

static func _zeros(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * SR))
	b.fill(0.0)
	return b


static func _rng(rng_seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = rng_seed
	return r


## One-pole filter coefficient for a cutoff in Hz.
static func _coef(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / SR)


## Adds a decaying sine, optionally sweeping to `f_end`.
static func _tone(b: PackedFloat32Array, t0: float, freq: float, amp: float, tau: float,
		dur: float, f_end: float = 0.0, attack: float = 0.003) -> void:
	var i0 := int(t0 * SR)
	var n := mini(int(dur * SR), b.size() - i0)
	if n <= 0:
		return
	var w := TAU * freq / SR
	var wr := 1.0
	if f_end > 0.0:
		wr = pow(f_end / freq, 1.0 / n)
	var k := exp(-1.0 / (tau * SR))
	var att := maxi(1, int(attack * SR))
	var rel := maxi(1, mini(n / 4, int(0.005 * SR)))
	var rel_start := n - rel
	var env := amp
	var ph := 0.0
	for i in n:
		var a := env
		if i < att:
			a = env * i / att
		elif i >= rel_start:
			a = env * (n - i) / rel
		b[i0 + i] += a * sin(ph)
		ph += w
		w *= wr
		env *= k


## One cycle of a waveform built from harmonic amplitudes (index 0 = fundamental).
static func _table(amps: Array, phases: Array = []) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	t.resize(TAB)
	t.fill(0.0)
	for h in amps.size():
		var a: float = amps[h]
		if a == 0.0:
			continue
		var ph: float = phases[h] if h < phases.size() else 0.0
		var w := TAU * (h + 1) / TAB
		for i in TAB:
			t[i] += a * sin(w * i + ph)
	return t


## Adds a decaying wavetable oscillator.
static func _wave(b: PackedFloat32Array, tab: PackedFloat32Array, t0: float, freq: float,
		amp: float, tau: float, dur: float, attack: float = 0.004) -> void:
	var i0 := int(t0 * SR)
	var n := mini(int(dur * SR), b.size() - i0)
	if n <= 0:
		return
	var step := freq * TAB / SR
	var k := exp(-1.0 / (tau * SR))
	var att := maxi(1, int(attack * SR))
	var rel := maxi(1, mini(n / 4, int(0.006 * SR)))
	var rel_start := n - rel
	var mask := TAB - 1
	var env := amp
	var ph := 0.0
	for i in n:
		var a := env
		if i < att:
			a = env * i / att
		elif i >= rel_start:
			a = env * (n - i) / rel
		b[i0 + i] += a * tab[int(ph) & mask]
		ph += step
		env *= k


## Adds a decaying burst of one-pole filtered noise (low-pass, or high-pass
## when `hp`). Gain is compensated so `amp` is roughly the burst's peak level.
static func _noise(b: PackedFloat32Array, rng: RandomNumberGenerator, t0: float, amp: float,
		tau: float, dur: float, fc: float, hp: bool = false) -> void:
	var i0 := int(t0 * SR)
	var n := mini(int(dur * SR), b.size() - i0)
	if n <= 0:
		return
	var a := minf(_coef(fc), 0.98)
	var gain := amp * (sqrt((2.0 - a) / (2.0 * (1.0 - a))) if hp else sqrt((2.0 - a) / a))
	var k := exp(-1.0 / (tau * SR))
	var att := maxi(1, mini(n / 4, int(0.0007 * SR)))
	var rel := maxi(1, mini(n / 4, int(0.004 * SR)))
	var rel_start := n - rel
	var env := gain
	var y := 0.0
	for i in n:
		var x := rng.randf() - 0.5
		y += a * (x - y)
		var v := (x - y) if hp else y
		if i < att:
			v *= float(i) / att
		elif i >= rel_start:
			v *= float(n - i) / rel
		b[i0 + i] += v * env
		env *= k


## Turns n + x samples of noise-like signal into a seamless n-sample loop by
## cross-fading the extra tail into the head.
static func _xfade(g: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var x := g.size() - n
	var out := g.slice(0, n)
	for i in x:
		var t := float(i) / x * PI * 0.5
		out[i] = g[i] * sin(t) + g[n + i] * cos(t)
	return out


# ---------------------------------------------------------------- loops

func _g_rain() -> PackedFloat32Array:
	var rng := _rng(11)
	var n := int(2.8 * SR)
	var total := n + int(0.3 * SR)
	var g := PackedFloat32Array()
	g.resize(total)
	var a_hi := _coef(3800.0)
	var a_lo := _coef(450.0)
	var a_body := _coef(240.0)
	var lp1 := 0.0
	var lp2 := 0.0
	var low := 0.0
	var body := 0.0
	for i in total:
		var w := rng.randf() - 0.5
		lp1 += a_hi * (w - lp1)
		lp2 += a_hi * (lp1 - lp2)
		low += a_lo * (lp2 - low)
		body += a_body * (w - body)
		g[i] = (lp2 - low) + body * 1.5
	# Individual drops hitting the pavement.
	for d in 150:
		var t := rng.randf() * (float(total) / SR - 0.03)
		var f := rng.randf_range(1400.0, 4200.0)
		_tone(g, t, f, rng.randf_range(0.05, 0.22), rng.randf_range(0.002, 0.005), 0.02, f * 0.8, 0.0005)
	return _xfade(g, n)


func _g_city() -> PackedFloat32Array:
	var rng := _rng(23)
	var n := int(3.0 * SR)
	var total := n + int(0.4 * SR)
	var g := PackedFloat32Array()
	g.resize(total)
	var a_r := _coef(110.0)
	var a_m1 := _coef(650.0)
	var a_m2 := _coef(180.0)
	var r1 := 0.0
	var r2 := 0.0
	var m1 := 0.0
	var m2 := 0.0
	for i in total:
		var w := rng.randf() - 0.5
		r1 += a_r * (w - r1)
		r2 += a_r * (r1 - r2)
		m1 += a_m1 * (w - m1)
		m2 += a_m2 * (m1 - m2)
		g[i] = r2 * 9.0 + (m1 - m2) * 0.55
	var out := _xfade(g, n)
	# Faint mains / ventilation hum; whole cycles per loop keep it seamless.
	var w1 := TAU * 50.0 / SR
	var w2 := TAU * 100.0 / SR
	var w3 := TAU * 73.0 / SR
	for i in n:
		out[i] += 0.05 * sin(w1 * i) + 0.03 * sin(w2 * i) + 0.02 * sin(w3 * i)
	return out


func _g_siren() -> PackedFloat32Array:
	var n := int(2.4 * SR)
	var b := PackedFloat32Array()
	b.resize(n)
	var tab := _table([1.0, 0.5, 0.32, 0.16, 0.08])
	var mask := TAB - 1
	var scale := float(TAB) / SR
	var wn := TAU / n
	var ph := 0.0
	# Wail between 650 and 1350 Hz; the mean of 1000 Hz gives 2400 whole cycles.
	for i in n:
		b[i] = tab[int(ph) & mask]
		ph += (1000.0 - 350.0 * cos(wn * i)) * scale
	return b


func _g_alarm() -> PackedFloat32Array:
	var n := int(1.5 * SR)
	var b := PackedFloat32Array()
	b.resize(n)
	# Bell ringer: 20 hammer strikes per second on an inharmonic bell.
	var w1 := TAU * 2000.0 / SR
	var w2 := TAU * 2960.0 / SR
	var w3 := TAU * 4120.0 / SR
	var rate := 20.0 / SR
	for i in n:
		var fr := rate * i
		fr -= floorf(fr)
		var d := 1.0 - fr
		var env := d * d * minf(1.0, fr * 25.0)
		var v := sin(w1 * i) + 0.7 * sin(w2 * i) + 0.45 * sin(w3 * i)
		b[i] = clampf(v * env * 1.15, -1.0, 1.0)
	return b


func _g_engine() -> PackedFloat32Array:
	var rng := _rng(37)
	var period := 1050  # two crank revolutions at idle: 21 Hz, firing at 42 Hz
	var cycles := 32
	var n := period * cycles
	var cyc := PackedFloat32Array()
	cyc.resize(period)
	cyc.fill(0.0)
	for k in range(1, 41):
		var order := k * 0.5
		var a := order / (1.0 + order * order / 9.0)
		if k % 2 == 1:
			a *= 0.35
		var phs := fmod(k * k * 0.37, TAU)
		var w := TAU * k / period
		for i in period:
			cyc[i] += a * sin(w * i + phs)
	var sorted := cyc.duplicate()
	sorted.sort()
	var norm := 1.0 / maxf(absf(sorted[0]), absf(sorted[period - 1]))
	# Induction / exhaust noise, looped separately.
	var total := n + int(0.2 * SR)
	var g := PackedFloat32Array()
	g.resize(total)
	var a_n := _coef(900.0)
	var y := 0.0
	for i in total:
		y += a_n * ((rng.randf() - 0.5) - y)
		g[i] = y
	var b := _xfade(g, n)
	var wn := TAU * 3.0 / n
	for i in n:
		var c := cyc[i % period] * norm
		b[i] = c * (1.0 + 0.07 * sin(wn * i)) + b[i] * (0.9 + 0.9 * absf(c))
	return b


func _g_rob() -> PackedFloat32Array:
	var rng := _rng(41)
	var n := int(2.0 * SR)
	var total := n + int(0.25 * SR)
	var g := PackedFloat32Array()
	g.resize(total)
	var a1 := _coef(1700.0)
	var a2 := _coef(6000.0)
	var lp := 0.0
	var lp2 := 0.0
	var env := 0.0
	var target := 0.0
	for i in total:
		if i % 620 == 0:
			var r := rng.randf()
			target = r * r if rng.randf() < 0.75 else 0.05
		env += 0.006 * (target - env)
		var w := rng.randf() - 0.5
		lp += a1 * (w - lp)
		lp2 += a2 * ((w - lp) - lp2)
		g[i] = lp2 * (0.08 + env)
	# Coins and clips.
	for c in 9:
		var t := rng.randf() * (float(total) / SR - 0.08)
		var f := rng.randf_range(3200.0, 5200.0)
		_tone(g, t, f, rng.randf_range(0.04, 0.1), 0.012, 0.06, 0.0, 0.0005)
	return _xfade(g, n)


func _g_heartbeat() -> PackedFloat32Array:
	var b := _zeros(1.6)
	for beat in 2:
		var t := beat * 0.8 + 0.01
		_tone(b, t, 62.0, 1.0, 0.07, 0.32, 42.0, 0.006)
		_tone(b, t, 124.0, 0.4, 0.05, 0.25, 84.0, 0.006)
		_tone(b, t + 0.26, 78.0, 0.72, 0.05, 0.26, 52.0, 0.006)
		_tone(b, t + 0.26, 156.0, 0.3, 0.04, 0.2, 104.0, 0.006)
	return b


# ---------------------------------------------------------------- one-shots

func _g_step(variant: int) -> PackedFloat32Array:
	var rng := _rng(100 + variant)
	var b := _zeros(0.17)
	_noise(b, rng, 0.0, 1.0, 0.016 + 0.004 * variant, 0.1, 420.0 + 90.0 * variant)
	_tone(b, 0.0, 112.0 - 8.0 * variant, 0.5, 0.02, 0.08, 70.0, 0.002)
	_noise(b, rng, 0.004, 0.2 + 0.03 * variant, 0.035, 0.15, 2400.0, true)
	return b


func _g_cash() -> PackedFloat32Array:
	var rng := _rng(51)
	var b := _zeros(0.8)
	# "Ka": drawer mechanism.
	_noise(b, rng, 0.0, 0.6, 0.012, 0.06, 3000.0)
	_tone(b, 0.0, 180.0, 0.5, 0.02, 0.09, 120.0, 0.001)
	_noise(b, rng, 0.05, 0.22, 0.03, 0.14, 1500.0, true)
	# "Ching": the bell.
	var t := 0.09
	_tone(b, t, 2217.0, 1.0, 0.2, 0.7, 0.0, 0.001)
	_tone(b, t, 2224.0, 0.4, 0.18, 0.7, 0.0, 0.001)
	_tone(b, t, 3322.0, 0.6, 0.15, 0.6, 0.0, 0.001)
	_tone(b, t, 4480.0, 0.35, 0.11, 0.5, 0.0, 0.001)
	_tone(b, t, 5919.0, 0.2, 0.07, 0.35, 0.0, 0.001)
	return b


func _g_stash() -> PackedFloat32Array:
	var rng := _rng(53)
	var b := _zeros(0.8)
	# Heavy bag hits the floor.
	_tone(b, 0.0, 85.0, 1.0, 0.06, 0.3, 45.0, 0.002)
	_noise(b, rng, 0.0, 0.7, 0.03, 0.18, 350.0)
	_noise(b, rng, 0.01, 0.2, 0.06, 0.25, 1500.0, true)
	# Zipper: a rising run of tiny clicks.
	var i0 := int(0.3 * SR)
	var m := int(0.42 * SR)
	var ph := 0.0
	var lp := 0.0
	for i in m:
		var t := float(i) / m
		ph += (55.0 + 110.0 * t) / SR
		var fr := ph - floorf(ph)
		var pulse := maxf(0.0, 1.0 - fr * 4.0)
		var w := rng.randf() - 0.5
		lp += 0.5 * (w - lp)
		b[i0 + i] += (w - lp) * pulse * 4.0 * t * (1.0 - t) * 0.9
	return b


func _g_buy() -> PackedFloat32Array:
	var b := _zeros(0.36)
	_tone(b, 0.0, 880.0, 0.8, 0.09, 0.16)
	_tone(b, 0.0, 1760.0, 0.25, 0.06, 0.16)
	_tone(b, 0.11, 1318.5, 0.9, 0.12, 0.25)
	_tone(b, 0.11, 2637.0, 0.25, 0.07, 0.25)
	return b


func _g_deny() -> PackedFloat32Array:
	var b := _zeros(0.3)
	var tab := _table([1.0, 0.5, 0.33, 0.25, 0.2, 0.16, 0.14, 0.12, 0.1, 0.08])
	for pulse in 2:
		var t := pulse * 0.15
		_wave(b, tab, t, 150.0, 0.6, 2.0, 0.11)
		_wave(b, tab, t, 156.0, 0.5, 2.0, 0.11)
	return b


func _g_click() -> PackedFloat32Array:
	var rng := _rng(57)
	var b := _zeros(0.05)
	_tone(b, 0.0, 1900.0, 1.0, 0.008, 0.045, 1500.0, 0.0005)
	_noise(b, rng, 0.0, 0.4, 0.002, 0.01, 5000.0, true)
	return b


func _g_hover() -> PackedFloat32Array:
	var b := _zeros(0.035)
	_tone(b, 0.0, 2700.0, 1.0, 0.006, 0.034, 0.0, 0.001)
	return b


func _g_busted() -> PackedFloat32Array:
	var rng := _rng(61)
	var b := _zeros(1.5)
	# Heavy low hit.
	_tone(b, 0.0, 70.0, 1.0, 0.25, 0.9, 34.0, 0.002)
	_tone(b, 0.0, 140.0, 0.4, 0.1, 0.4, 70.0, 0.002)
	_noise(b, rng, 0.0, 0.8, 0.05, 0.3, 500.0)
	# Cell door clang.
	var t := 0.38
	var partials := [[311.0, 0.7, 0.5], [527.0, 0.6, 0.45], [853.0, 0.5, 0.4], [1217.0, 0.45, 0.33],
		[1693.0, 0.35, 0.27], [2339.0, 0.3, 0.2], [3120.0, 0.2, 0.14]]
	for p in partials:
		_tone(b, t, p[0], p[1], p[2], 1.1, 0.0, 0.001)
	_noise(b, rng, t, 0.5, 0.015, 0.08, 2500.0, true)
	# Lock.
	_noise(b, rng, 0.62, 0.3, 0.006, 0.03, 2000.0)
	_tone(b, 0.62, 240.0, 0.3, 0.03, 0.12, 0.0, 0.001)
	return b


func _g_escape() -> PackedFloat32Array:
	var b := _zeros(1.05)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in notes.size():
		var f: float = notes[i]
		var last := i == notes.size() - 1
		var tau := 0.3 if last else 0.2
		var dur := 0.72 if last else 0.6
		_tone(b, i * 0.1, f, 0.7, tau, dur)
		_tone(b, i * 0.1, f * 2.0, 0.2, tau * 0.6, dur * 0.7)
		_tone(b, i * 0.1, f * 3.0, 0.07, tau * 0.4, dur * 0.5)
	return b


func _g_star() -> PackedFloat32Array:
	var b := _zeros(0.62)
	var tab := _table([1.0, 0.6, 0.45, 0.33, 0.24, 0.17, 0.12, 0.08])
	# Tense diminished stab plus a two-note alert.
	_wave(b, tab, 0.0, 196.0, 0.5, 0.16, 0.58)
	_wave(b, tab, 0.0, 233.08, 0.5, 0.16, 0.58)
	_wave(b, tab, 0.0, 277.18, 0.5, 0.16, 0.58)
	_tone(b, 0.0, 932.3, 0.3, 0.09, 0.3)
	_tone(b, 0.1, 1108.7, 0.35, 0.12, 0.45)
	return b


func _g_door() -> PackedFloat32Array:
	var rng := _rng(67)
	var b := _zeros(0.3)
	_tone(b, 0.0, 95.0, 1.0, 0.035, 0.2, 55.0, 0.002)
	_noise(b, rng, 0.0, 0.7, 0.02, 0.12, 600.0)
	_noise(b, rng, 0.02, 0.35, 0.004, 0.02, 3000.0)
	_tone(b, 0.02, 420.0, 0.2, 0.012, 0.06, 0.0, 0.001)
	return b


func _g_crash() -> PackedFloat32Array:
	var rng := _rng(71)
	var b := _zeros(0.7)
	_noise(b, rng, 0.0, 1.0, 0.07, 0.5, 1800.0)
	_noise(b, rng, 0.0, 0.5, 0.03, 0.25, 3000.0, true)
	_tone(b, 0.0, 60.0, 0.9, 0.09, 0.45, 38.0, 0.002)
	var partials := [[397.0, 0.3, 0.08], [731.0, 0.25, 0.07], [1153.0, 0.2, 0.05], [1877.0, 0.15, 0.04]]
	for p in partials:
		_tone(b, 0.0, p[0], p[1], p[2], 0.3, 0.0, 0.001)
	# Crunch and scattering debris.
	for c in 26:
		var t := rng.randf_range(0.04, 0.5)
		_noise(b, rng, t, rng.randf_range(0.15, 0.4) * (1.0 - t), 0.003, 0.015, 4000.0, true)
	return b


func _g_win() -> PackedFloat32Array:
	var b := _zeros(1.85)
	var tab := _table([1.0, 0.6, 0.45, 0.3, 0.2, 0.12, 0.08])
	# Rising fanfare into a held C major chord.
	_wave(b, tab, 0.0, 392.0, 0.6, 0.12, 0.3, 0.01)
	_wave(b, tab, 0.12, 523.25, 0.6, 0.12, 0.3, 0.01)
	_wave(b, tab, 0.24, 659.25, 0.6, 0.12, 0.3, 0.01)
	for f in [523.25, 659.25, 783.99, 1046.5]:
		_wave(b, tab, 0.36, f, 0.45, 0.55, 1.45, 0.012)
	return b


func _g_radio() -> PackedFloat32Array:
	var rng := _rng(73)
	var b := _zeros(0.3)
	# Squelch burst of band-limited static, then a roger beep.
	var m := int(0.13 * SR)
	var ramp := int(0.002 * SR)
	var a1 := _coef(3000.0)
	var a2 := _coef(700.0)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in m:
		var w := rng.randf() - 0.5
		lp1 += a1 * (w - lp1)
		lp2 += a2 * (lp1 - lp2)
		var gate := minf(1.0, minf(float(i) / ramp, float(m - i) / ramp))
		b[i] = (lp1 - lp2) * gate * 2.2
	_tone(b, 0.15, 1050.0, 0.5, 5.0, 0.07, 0.0, 0.003)
	_tone(b, 0.15, 2100.0, 0.12, 5.0, 0.07, 0.0, 0.003)
	return b
