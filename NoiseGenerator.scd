(
var module;

module = (
    registerSynthDefs: {
        SynthDef(\soundscapeMixer, {
            // Default arguments match the "Relax" preset
            arg ampBrown = 0.62, ampPink = 0.14, ampWhite = 0.0,
                ampRain = 0.0, ampWind = 0.0, ampUnderwater = 0.0,
                ampOcean = 0.18, ampUniverse = 0.0,
                masterTone = 2600, masterAmp = 0.75, muted = 0;

            var brown, pink, white;
            var rainMod, rainSheet, rainMist, rainPatter, rain;
            var gust1, gust2, windLow, w1, w2, windGusts, wind;
            var subMod, uwBed, bTrig, bDur, bFreq0, bEnv, bSweep, bFreq, bubbles, underwater;
            var wave1Lfo, wave2Lfo, wave1, wave2, oceanDeep, oceanFoam, ocean;
            var u1, u2, u3, u4, u5, nebula, spaceSub, uRaw, universe;
            var sig;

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

            // Global warmth filter + Master Volume + Safety Limiter
            sig = LPF.ar(LeakDC.ar(sig), masterTone.lag(0.35));
            sig = Limiter.ar(sig * masterAmp.lag(0.15) * (1 - muted).lag(0.08), 0.92);

            Out.ar(0, sig);
        }).add;
    },

    buildUI: { |parent, opts|
        var sliders, toneSlider, modeLabel, applyPreset, muteBtn;
        var isMuted, mixerSynth;

        isMuted = if(opts.notNil and: { opts[\startMuted].notNil }) {
            opts[\startMuted].booleanValue;
        } {
            false;
        };

        mixerSynth = Synth(\soundscapeMixer, [\muted, isMuted.asInteger]);

        parent.decorator = FlowLayout(parent.bounds.moveTo(0, 0), 16@14, 10@8);

        modeLabel = StaticText(parent, 458@22)
            .string_("Active Mode: Relax (Default)")
            .font_(Font("Arial", 12, true));

        sliders = IdentityDictionary.new;

        sliders[\brown] = EZSlider(parent, 458@26, "Brown Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.62),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampBrown, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\pink] = EZSlider(parent, 458@26, "Pink Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.14),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampPink, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\white] = EZSlider(parent, 458@26, "White Noise",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampWhite, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\rain] = EZSlider(parent, 458@26, "Rain",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampRain, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\wind] = EZSlider(parent, 458@26, "Wind",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampWind, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\underwater] = EZSlider(parent, 458@26, "Underwater",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampUnderwater, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\ocean] = EZSlider(parent, 458@26, "Ocean Waves",
            ControlSpec(0, 1.0, \lin, 0.01, 0.18),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampOcean, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        sliders[\universe] = EZSlider(parent, 458@26, "Universe",
            ControlSpec(0, 1.0, \lin, 0.01, 0.0),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\ampUniverse, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        // Master Controls
        StaticText(parent, 458@18)
            .string_("Master Controls")
            .font_(Font("Arial", 11, true));

        toneSlider = EZSlider(parent, 458@26, "Master Tone (Hz)",
            ControlSpec(400, 16000, \exp, 1, 2600),
            { |ez|
                if(mixerSynth.notNil) { mixerSynth.set(\masterTone, ez.value); };
                modeLabel.string = "Active Mode: Custom";
            },
            labelWidth: 145);

        EZSlider(parent, 458@26, "Master Volume",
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
            modeLabel.string = "Active Mode: " ++ name;
        };

        // Row 1: Relax, Focus, Underwater
        Button(parent, 146@32)
            .states_([["Relax"]])
            .action_({
                applyPreset.("Relax", (brown: 0.62, pink: 0.14, ocean: 0.18), 2600);
            });

        Button(parent, 146@32)
            .states_([["Focus"]])
            .action_({
                applyPreset.("Focus", (pink: 0.50, rain: 0.28, brown: 0.16, white: 0.08), 8500);
            });

        Button(parent, 146@32)
            .states_([["Underwater"]])
            .action_({
                applyPreset.("Underwater", (underwater: 0.72, brown: 0.30, ocean: 0.10), 1100);
            });

        // Row 2: Storm, Waves, Universe
        Button(parent, 146@32)
            .states_([["Storm"]])
            .action_({
                applyPreset.("Storm", (rain: 0.65, wind: 0.55, brown: 0.22, pink: 0.12), 5500);
            });

        Button(parent, 146@32)
            .states_([["Waves"]])
            .action_({
                applyPreset.("Waves", (ocean: 0.72, wind: 0.16, pink: 0.15, brown: 0.12), 4800);
            });

        Button(parent, 146@32)
            .states_([["Universe"]])
            .action_({
                applyPreset.("Universe", (universe: 0.68, brown: 0.24, underwater: 0.16, pink: 0.08), 3200);
            });

        // Utility Row
        Button(parent, 224@30)
            .states_([["Reset All"]])
            .action_({
                applyPreset.("Silent (Reset)", (), 14000);
            });

        muteBtn = Button(parent, 224@30)
            .states_([["Pause / Mute"], ["Resume Audio"]])
            .value_(isMuted.asInteger)
            .action_({ |btn|
                isMuted = (btn.value == 1);
                if(mixerSynth.notNil) { mixerSynth.set(\muted, isMuted.asInteger); };
            });

        (
            pause: {
                if(isMuted.not) {
                    isMuted = true;
                    if(mixerSynth.notNil) { mixerSynth.set(\muted, 1); };
                    muteBtn.value = 1;
                };
            },
            cleanup: {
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
            var win = Window("Soundscape Mixer (Pure Synthesis)", Rect(200, 120, 490, 565)).front;
            var ctrl = module[\buildUI].value(win.view, (startMuted: false));
            win.onClose = { ctrl[\cleanup].value; };
            CmdPeriod.doOnce({ if(win.isClosed.not) { win.close; }; });
        };
    });
};

module;
)
