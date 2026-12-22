(
var module;

module = (
    registerSynthDefs: {
        SynthDef(\soundscapeMixer, {
            // Default arguments match the "Relax" preset
            arg ampBrown = 0.62, ampPink = 0.14, ampWhite = 0.0,
                ampRain = 0.0, ampWind = 0.0, ampUnderwater = 0.0,
                ampOcean = 0.18, ampUniverse = 0.0,
                masterTone = 2600, masterAmp = 0.75, muted = 0, fadeLevel = 1.0, fadeTime = 1.0;

            var brown, pink, white;
            var rainMod, rainSheet, rainMist, rainPatter, rain;
            var gust1, gust2, windLow, w1, w2, windGusts, wind;
            var subMod, uwBed, bTrig, bDur, bFreq0, bEnv, bSweep, bFreq, bubbles, underwater;
            var wave1Lfo, wave2Lfo, wave1, wave2, oceanDeep, oceanFoam, ocean;
            var u1, u2, u3, u4, u5, nebula, spaceSub, uRaw, universe;
            var sig, timerGain, slewRate, playEnv;

            // 1. BROWN NOISE (deep -6 dB/oct warmth, DC-free)
            brown = LPF.ar(LeakDC.ar(BrownNoise.ar([1, 1])), 1400) * 0.85;

            // 2. PINK NOISE (decorrelated stereo 1/f spectrum, smoothed top end)
            pink = LPF.ar(PinkNoise.ar([1, 1]), 7500) * 0.65;

            // 3. WHITE NOISE (level-matched broadband masking)
            white = LPF.ar(WhiteNoise.ar([1, 1]), 11000) * 0.25;

            // 4. RAIN (continuous soft rainfall texture, no hard impact drops)
            rainMod    = LFNoise1.kr([0.10, 0.13]).range(0.84, 1.08);
            rainSheet  = LPF.ar(HPF.ar(PinkNoise.ar([1, 1]), 230), 3800) * rainMod;
            rainMist   = BPF.ar(PinkNoise.ar([1, 1]), 2100, 1.5) * 0.40;
            rainPatter = HPF.ar(LPF.ar(Dust2.ar([110, 110]), 3000), 900) * 0.14;
            rain       = (rainSheet + rainMist + rainPatter) * 0.55;

            // 5. WIND (low air body + slow stereo-drifting gusts)
            gust1     = LFNoise2.kr(0.08).range(0.0, 1.0).pow(1.8);
            gust2     = LFNoise2.kr(0.12).range(0.0, 1.0).pow(2.0);
            windLow   = LPF.ar(PinkNoise.ar([1, 1]), LFNoise2.kr([0.07, 0.09]).exprange(120, 360)) * 0.50;
            w1        = BPF.ar(PinkNoise.ar, gust1.linexp(0, 1, 220, 820), 0.28) * (0.20 + (gust1 * 0.85));
            w2        = BPF.ar(PinkNoise.ar, gust2.linexp(0, 1, 280, 980), 0.32) * (0.18 + (gust2 * 0.80));
            windGusts = Pan2.ar(w1, LFNoise2.kr(0.06).range(-0.75, 0.75))
                      + Pan2.ar(w2, LFNoise2.kr(0.08).range(-0.75, 0.75));
            wind      = (windLow + windGusts) * 0.65;

            // 6. UNDERWATER (muffled sub-aquatic pressure + sparse gentle bubbles)
            subMod     = SinOsc.kr([0.09, 0.11]).range(0.72, 1.0);
            uwBed      = LPF.ar(LPF.ar(LeakDC.ar(BrownNoise.ar([1, 1])), 260), 210) * subMod * 1.1;
            bTrig      = Dust.ar(1.6);
            bDur       = TRand.ar(0.05, 0.11, bTrig);
            bFreq0     = TExpRand.ar(140, 320, bTrig);
            bEnv       = EnvGen.ar(Env.perc(0.1, 0.9, 1, -3), bTrig, timeScale: bDur);
            bSweep     = Sweep.ar(bTrig, 1.0 / bDur.max(0.02)).clip(0, 1);
            bFreq      = bFreq0 * (1.0 + (bSweep * 0.7));
            bubbles    = LPF.ar(SinOsc.ar(bFreq) * bEnv * TRand.ar(0.05, 0.14, bTrig), 520);
            bubbles    = Pan2.ar(bubbles, TRand.ar(-0.7, 0.7, bTrig));
            underwater = uwBed + bubbles;

            // 7. OCEAN WAVES (dual staggered surf cycles ~0.08-0.11 Hz + soft foam)
            wave1Lfo  = SinOsc.kr(LFNoise1.kr(0.04).range(0.075, 0.115)).range(0, 1).pow(2.2);
            wave2Lfo  = SinOsc.kr(LFNoise1.kr(0.03).range(0.055, 0.085), pi).range(0, 1).pow(2.6);
            wave1     = LPF.ar(PinkNoise.ar([1, 1]), wave1Lfo.linexp(0, 1, 210, 3000)) * (0.16 + (wave1Lfo * 0.84));
            wave2     = LPF.ar(PinkNoise.ar([1, 1]), wave2Lfo.linexp(0, 1, 180, 2100)) * (0.12 + (wave2Lfo * 0.68));
            oceanDeep = LPF.ar(LeakDC.ar(BrownNoise.ar([1, 1])), 250) * 0.35;
            oceanFoam = HPF.ar(LPF.ar(WhiteNoise.ar([1, 1]), 4800), 1200) * (wave1Lfo.pow(2) * 0.07);
            ocean     = (wave1 * 0.48) + (wave2 * 0.36) + oceanDeep + oceanFoam;

            // 8. UNIVERSE (harmonic space drone, filtered nebula sweep & deep reverb)
            u1       = SinOsc.ar([55.0, 55.22]) * 0.24;
            u2       = SinOsc.ar([82.41, 82.18]) * 0.16 * SinOsc.kr(0.04).range(0.6, 1.0);
            u3       = SinOsc.ar([110.0, 110.30]) * 0.12 * SinOsc.kr(0.055, 1.2).range(0.5, 1.0);
            u4       = SinOsc.ar([164.81, 165.10]) * 0.07 * LFNoise2.kr(0.06).range(0.2, 1.0);
            u5       = SinOsc.ar([220.0, 219.65]) * 0.035 * LFNoise2.kr(0.04).range(0.0, 1.0);
            nebula   = BPF.ar(PinkNoise.ar([1, 1]), LFNoise2.kr([0.05, 0.06]).exprange(180, 720), 0.18) * 0.42;
            spaceSub = LPF.ar(LeakDC.ar(BrownNoise.ar([1, 1])), 110) * 0.35;
            uRaw     = u1 + u2 + u3 + u4 + u5 + nebula + spaceSub;
            universe = FreeVerb2.ar(uRaw[0], uRaw[1], 0.58, 0.92, 0.55) * 0.65;

            // Smooth mix with lag to prevent clicks during preset transitions
            sig = (brown      * ampBrown.lag(0.35))
                + (pink       * ampPink.lag(0.35))
                + (white      * ampWhite.lag(0.35))
                + (rain       * ampRain.lag(0.35))
                + (wind       * ampWind.lag(0.35))
                + (underwater * ampUnderwater.lag(0.35))
                + (ocean      * ampOcean.lag(0.35))
                + (universe   * ampUniverse.lag(0.35));

            // Global warmth filter + Master Volume + 1s Start/Stop/Pause/Resume Fade + Timer Fade + Safety Limiter
            timerGain = Lag.kr(fadeLevel.clip(0.0, 1.0), 0.6);
            slewRate  = 1.0 / fadeTime.max(0.02);
            playEnv   = Slew.kr((1 - muted).clip(0.0, 1.0), slewRate, slewRate);
            sig = LPF.ar(LeakDC.ar(sig), masterTone.lag(0.35));
            sig = Limiter.ar(sig * masterAmp.lag(0.15) * playEnv * timerGain, 0.92);

            Out.ar(0, sig);
        }).add;
    },

    buildUI: { |parent, opts|
        var sliders, toneSlider, volSlider, modeLabel, applyPreset;
        var minDisplay, timeLabel, btnStart, btnPauseResume, btnStop;
        var startMuted, mixerSynth, onStateChange, onStopAll;
        var durationMin, remainingSec, timerTask, isRunning, isPaused;
        var activeModeName, statusSuffix;
        var createMixerSynth, formatRemaining, computeFadeLevel, refreshModeLabel, notifyStateChange;
        var updateTransportButtons, refreshDurationLabel, tickTimer;
        var stopSession, startNewSession, handleStart, handleStop, handlePauseResume;

        startMuted = if(opts.notNil and: { opts[\startMuted].notNil }) {
            opts[\startMuted].booleanValue;
        } {
            false;
        };
        onStateChange = if(opts.notNil) { opts[\onStateChange] } { nil };
        onStopAll     = if(opts.notNil) { opts[\onStopAll] } { nil };

        durationMin    = 60;
        remainingSec   = durationMin * 60.0;
        timerTask      = nil;
        isRunning      = false;
        isPaused       = false;
        activeModeName = "Relax (Default)";
        statusSuffix   = "";

        createMixerSynth = {
            var args = [
                \muted,     1,
                \fadeLevel, 1.0,
                \fadeTime,  1.0
            ];
            if(sliders.notNil) {
                args = args ++ [
                    \ampBrown,      sliders[\brown].value,
                    \ampPink,       sliders[\pink].value,
                    \ampWhite,      sliders[\white].value,
                    \ampRain,       sliders[\rain].value,
                    \ampWind,       sliders[\wind].value,
                    \ampUnderwater, sliders[\underwater].value,
                    \ampOcean,      sliders[\ocean].value,
                    \ampUniverse,   sliders[\universe].value
                ];
            };
            if(toneSlider.notNil) { args = args ++ [\masterTone, toneSlider.value]; };
            if(volSlider.notNil)  { args = args ++ [\masterAmp, volSlider.value]; };
            mixerSynth = Synth(\soundscapeMixer, args);
        };

        createMixerSynth.value;

        formatRemaining = { |sec|
            var s = sec.max(0).round(1).asInteger;
            var mins = s.div(60);
            var secs = s.mod(60);
            var mStr = if(mins < 10) { "0" ++ mins } { mins.asString };
            var sStr = if(secs < 10) { "0" ++ secs } { secs.asString };
            mStr ++ ":" ++ sStr;
        };

        computeFadeLevel = { |secLeft|
            if(secLeft > 120.0) { 1.0 } { (secLeft / 120.0).clip(0.0, 1.0) };
        };

        notifyStateChange = {
            if(onStateChange.notNil) { onStateChange.value; };
        };

        refreshModeLabel = {
            if(parent.isClosed.not) {
                modeLabel.string = "Active Mode: " ++ activeModeName ++ statusSuffix;
            };
        };

        updateTransportButtons = {
            if(parent.isClosed.not) {
                btnStart.states = [["Start", Color.white, Color(0.22, 0.52, 0.28)]];
                btnStart.enabled = true;
                btnStart.value = 0;

                if(isRunning.not) {
                    btnPauseResume.states = [["Pause / Resume", Color(0.45, 0.45, 0.45), Color(0.86, 0.86, 0.86)]];
                    btnPauseResume.enabled = false;
                    btnStop.states = [["Stop", Color.white, Color(0.58, 0.34, 0.34)]];
                } {
                    if(isPaused) {
                        btnPauseResume.states = [["Resume", Color.black, Color(0.82, 0.95, 0.85)]];
                    } {
                        btnPauseResume.states = [["Pause", Color.black, Color(0.98, 0.92, 0.72)]];
                    };
                    btnPauseResume.enabled = true;
                    btnStop.states = [["Stop", Color.white, Color(0.68, 0.22, 0.22)]];
                };
                btnPauseResume.value = 0;
                btnStop.enabled = true;
                btnStop.value = 0;
            };
        };

        refreshDurationLabel = {
            if(parent.isClosed.not) {
                minDisplay.string = durationMin.asString ++ " min";
                if(isRunning.not) { remainingSec = durationMin * 60.0; };
                timeLabel.string = "Left: " ++ formatRemaining.value(remainingSec)
                    ++ if(isRunning and: { remainingSec <= 120.0 }) { " [FADING]" } { " (fade 2m)" };
            };
            if(isRunning and: { mixerSynth.notNil }) {
                mixerSynth.set(\fadeLevel, computeFadeLevel.value(remainingSec));
            };
        };

        stopSession = { |suffix = " [Stopped]", notifyAll = false|
            if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
            isRunning = false;
            isPaused  = false;
            if(mixerSynth.notNil) {
                mixerSynth.set(\fadeTime, 1.0, \muted, 1);
            };
            remainingSec = durationMin * 60.0;
            statusSuffix = suffix;
            refreshModeLabel.value;
            updateTransportButtons.value;
            refreshDurationLabel.value;
            if(notifyAll and: { onStopAll.notNil }) { onStopAll.value; };
            notifyStateChange.value;
        };

        tickTimer = {
            if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
            timerTask = Task({
                while { isRunning } {
                    1.0.wait;
                    if(isRunning and: { isPaused.not }) {
                        remainingSec = (remainingSec - 1.0).max(0.0);
                        defer {
                            if(parent.isClosed.not) {
                                if(mixerSynth.notNil) {
                                    mixerSynth.set(\fadeLevel, computeFadeLevel.value(remainingSec));
                                };
                                timeLabel.string = "Left: " ++ formatRemaining.value(remainingSec)
                                    ++ if(remainingSec <= 120.0) { " [FADING]" } { " (fade 2m)" };
                            };
                        };
                        if(remainingSec <= 0.0) {
                            defer {
                                if(parent.isClosed.not) {
                                    stopSession.value(" [Completed (" ++ durationMin ++ " min)]", false);
                                };
                            };
                        };
                    };
                };
            }).start;
        };

        startNewSession = {
            var totalSec = durationMin * 60.0;
            remainingSec = totalSec;
            isRunning    = true;
            isPaused     = false;
            statusSuffix = "";
            if(mixerSynth.notNil) {
                mixerSynth.set(\fadeTime, 1.0, \muted, 0, \fadeLevel, computeFadeLevel.value(totalSec));
            };
            refreshModeLabel.value;
            updateTransportButtons.value;
            refreshDurationLabel.value;
            tickTimer.value;
            notifyStateChange.value;
        };

        handleStart = {
            // Starts fresh or restarts from the beginning of the timer when paused/running
            startNewSession.value;
        };

        handleStop = {
            stopSession.value(" [Stopped]", true);
        };

        handlePauseResume = {
            if(isRunning) {
                if(isPaused) {
                    isPaused = false;
                    if(mixerSynth.notNil) { mixerSynth.set(\muted, 0); };
                    statusSuffix = "";
                    refreshModeLabel.value;
                    updateTransportButtons.value;
                } {
                    isPaused = true;
                    if(mixerSynth.notNil) { mixerSynth.set(\muted, 1); };
                    statusSuffix = " [Paused]";
                    refreshModeLabel.value;
                    updateTransportButtons.value;
                };
                notifyStateChange.value;
            };
        };

        parent.decorator = FlowLayout(parent.bounds.moveTo(0, 0), 16@12, 10@7);

        modeLabel = StaticText(parent, 458@22)
            .string_("Active Mode: Relax (Default)")
            .font_(Font("Arial", 12, true));

        sliders = IdentityDictionary.new;

        sliders[\brown] = EZSlider(parent, 458@24, "Brown Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.62),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampBrown, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\pink] = EZSlider(parent, 458@24, "Pink Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.14),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampPink, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\white] = EZSlider(parent, 458@24, "White Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampWhite, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\rain] = EZSlider(parent, 458@24, "Rain",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampRain, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\wind] = EZSlider(parent, 458@24, "Wind",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampWind, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\underwater] = EZSlider(parent, 458@24, "Underwater",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampUnderwater, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\ocean] = EZSlider(parent, 458@24, "Ocean Waves",
            ControlSpec(0, 1.0, \lin, 0.01, 0.18),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampOcean, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        sliders[\universe] = EZSlider(parent, 458@24, "Universe",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampUniverse, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        // Master Controls
        StaticText(parent, 458@18)
            .string_("Master Controls")
            .font_(Font("Arial", 11, true));

        toneSlider = EZSlider(parent, 458@24, "Master Tone (Hz)",
            ControlSpec(400, 16000, \exp, 1, 2600),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\masterTone, ez.value); };
                activeModeName = "Custom";
                refreshModeLabel.value;
            },
            labelWidth: 145);

        volSlider = EZSlider(parent, 458@24, "Master Volume",
            ControlSpec(0, 1.0, \lin, 0.01, 0.75),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\masterAmp, ez.value); };
            },
            labelWidth: 145);

        // Scientific Mode Presets
        StaticText(parent, 458@18)
            .string_("Modes")
            .font_(Font("Arial", 11, true));

        applyPreset = { |name, dict, tone|
            sliders.keysValuesDo { |k, sl| sl.valueAction_(dict[k] ? 0.0); };
            toneSlider.valueAction_(tone);
            activeModeName = name;
            refreshModeLabel.value;
        };

        // Row 1: Relax, Focus, Underwater
        Button(parent, 146@30)
            .states_([["Relax"]])
            .action_({
                applyPreset.("Relax", (brown: 0.62, pink: 0.14, ocean: 0.18), 2600);
            });

        Button(parent, 146@30)
            .states_([["Focus"]])
            .action_({
                applyPreset.("Focus", (pink: 0.50, rain: 0.28, brown: 0.16, white: 0.08), 8500);
            });

        Button(parent, 146@30)
            .states_([["Underwater"]])
            .action_({
                applyPreset.("Underwater", (underwater: 0.72, brown: 0.30, ocean: 0.10), 1100);
            });

        // Row 2: Storm, Waves, Universe
        Button(parent, 146@30)
            .states_([["Storm"]])
            .action_({
                applyPreset.("Storm", (rain: 0.65, wind: 0.55, brown: 0.22, pink: 0.12), 5500);
            });

        Button(parent, 146@30)
            .states_([["Waves"]])
            .action_({
                applyPreset.("Waves", (ocean: 0.72, wind: 0.16, pink: 0.15, brown: 0.12), 4800);
            });

        Button(parent, 146@30)
            .states_([["Universe"]])
            .action_({
                applyPreset.("Universe", (universe: 0.68, brown: 0.24, underwater: 0.16, pink: 0.08), 3200);
            });

        // Timer Duration (-5 / +5 min, default 60, min 5, fade-out last 2 min)
        // Width: 86 + 10 + 44 + 10 + 76 + 10 + 44 + 10 + 168 = 458 px
        StaticText(parent, 86@26).string_("Duration:").font_(Font("Arial", 11, true));
        Button(parent, 44@26).states_([["-5"]]).font_(Font("Arial", 11, true)).action_({
            durationMin = (durationMin - 5).max(5);
            if(isRunning) { remainingSec = (remainingSec - 300.0).max(5.0); };
            refreshDurationLabel.value;
        });
        minDisplay = StaticText(parent, 76@26)
            .string_("60 min")
            .align_(\center)
            .font_(Font("Arial", 12, true));
        Button(parent, 44@26).states_([["+5"]]).font_(Font("Arial", 11, true)).action_({
            durationMin = durationMin + 5;
            if(isRunning) { remainingSec = remainingSec + 300.0; };
            refreshDurationLabel.value;
        });
        timeLabel = StaticText(parent, 168@26)
            .string_("Left: 60:00 (fade 2m)")
            .align_(\right)
            .font_(Font("Arial", 10));

        // Transport Buttons (146 + 10 + 146 + 10 + 146 = 458 px)
        btnStart = Button(parent, 146@34)
            .states_([["Start", Color.white, Color(0.22, 0.52, 0.28)]])
            .font_(Font("Arial", 11, true))
            .action_(handleStart);

        btnPauseResume = Button(parent, 146@34)
            .states_([["Pause / Resume", Color(0.45, 0.45, 0.45), Color(0.86, 0.86, 0.86)]])
            .font_(Font("Arial", 11, true))
            .enabled_(false)
            .action_(handlePauseResume);

        btnStop = Button(parent, 146@34)
            .states_([["Stop", Color.white, Color(0.58, 0.34, 0.34)]])
            .font_(Font("Arial", 11, true))
            .action_(handleStop);

        // Reset Button
        Button(parent, 458@26)
            .states_([["Reset All"]])
            .action_({
                applyPreset.("Silent (Reset)", (), 14000);
            });

        if(startMuted) {
            statusSuffix = " [Stopped]";
            refreshModeLabel.value;
            updateTransportButtons.value;
            refreshDurationLabel.value;
        } {
            startNewSession.value;
        };

        (
            isRunning: { isRunning },
            onServerReady: {
                if(parent.isClosed.not) {
                    createMixerSynth.value;
                };
            },
            stop: {
                stopSession.value(" [Stopped]", false);
            },
            pause: {
                if(isRunning and: { isPaused.not }) {
                    isPaused = true;
                    if(mixerSynth.notNil) { mixerSynth.set(\muted, 1); };
                    statusSuffix = " [Paused]";
                    refreshModeLabel.value;
                    updateTransportButtons.value;
                    notifyStateChange.value;
                };
            },
            cleanup: {
                if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
                isRunning = false;
                isPaused  = false;
                if(mixerSynth.notNil) { mixerSynth.free; mixerSynth = nil; };
            }
        );
    }
);

if(~resonanceLabLoading.isNil) {
    // Windows WASAPI audio settings (disable mic input, lock 48 kHz)
    s.options.numInputBusChannels = 0;
    s.options.sampleRate = 48000;

    s.waitForBoot({
        module[\registerSynthDefs].value;
        s.sync;

        defer {
            var win = Window("Soundscape Mixer (Pure Synthesis)", Rect(200, 100, 490, 595)).front;
            var ctrl = module[\buildUI].value(win.view, (startMuted: false));
            win.onClose = { ctrl[\cleanup].value; };
            CmdPeriod.doOnce({ if(win.isClosed.not) { win.close; }; });
        };
    });
};

module;
)
