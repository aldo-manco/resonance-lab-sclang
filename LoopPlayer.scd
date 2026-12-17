(
var moduleDir, makeAppTitle, module;

moduleDir = if(thisProcess.nowExecutingPath.notNil) {
    PathName(thisProcess.nowExecutingPath).pathOnly;
} {
    File.getcwd;
};

makeAppTitle = { |rawName|
    var cleanName = rawName.replace("_", " ").replace("-", " ");
    var title = "";
    cleanName.do { |ch, idx|
        if((idx > 0) and: { ch.isUpper } and: { cleanName[idx - 1].isLower }) {
            title = title ++ " ";
        };
        title = title ++ ch;
    };
    title;
};

module = (
    registerSynthDefs: {
        [1, 2].do { |ch|
            SynthDef(("loopTrack" ++ ch).asSymbol, {
                arg buf = 0, amp = 0.75, tone = 16000,
                    useXfade = 1, xfade = 1.5,
                    runGate = 1, pauseGate = 1, fadeLevel = 1.0;

                var dur, xf, step, trig, trigA, trigB, hold;
                var envA, envB, voiceA, voiceB, xfadeSig, gaplessSig;
                var sig, startEnv, pauseEnv, timerGain;

                gaplessSig = PlayBuf.ar(ch, buf, BufRateScale.kr(buf), loop: 1);

                dur   = BufDur.kr(buf).max(0.2);
                xf    = xfade.clip(0.05, dur * 0.45);
                step  = (dur - xf).max(0.1);
                trig  = Impulse.ar(1.0 / step);
                trigA = PulseDivider.ar(trig, 2, 1);
                trigB = PulseDivider.ar(trig, 2, 0);
                hold  = (dur - (2 * xf)).max(0.001);

                envA     = EnvGen.ar(Env([0, 1, 1, 0], [xf, hold, xf], \lin), trigA).max(0).sqrt;
                envB     = EnvGen.ar(Env([0, 1, 1, 0], [xf, hold, xf], \lin), trigB).max(0).sqrt;
                voiceA   = PlayBuf.ar(ch, buf, BufRateScale.kr(buf), trigA, 0, 0) * envA;
                voiceB   = PlayBuf.ar(ch, buf, BufRateScale.kr(buf), trigB, 0, 0) * envB;
                xfadeSig = voiceA + voiceB;

                sig = SelectX.ar(useXfade.lag(0.1), [gaplessSig, xfadeSig]);
                if(ch == 1) { sig = sig ! 2; };

                startEnv  = EnvGen.kr(Env.asr(0.06, 1.0, 0.12), runGate, doneAction: 2);
                pauseEnv  = EnvGen.kr(Env.asr(0.04, 1.0, 0.04), pauseGate);
                timerGain = Lag.kr(fadeLevel.clip(0.0, 1.0), 0.6);

                sig = LPF.ar(LeakDC.ar(sig), tone.lag(0.15));
                sig = Limiter.ar(sig * amp.lag(0.1) * startEnv * pauseEnv * timerGain, 0.92);

                Out.ar(0, sig);
            }).add;
        };
    },

    buildUI: { |parent, opts|
        // Percorso iniziale della cartella Sounds su Google Drive
        // (viene salvato automaticamente in "sounds_folder_absolute_path.txt" accanto allo script)
        var defaultSoundsPath = "G:/My Drive/Documents/Assets/Collections/Sounds";
        var scriptDir, configFilePath, initialPath;
        var categories, filesByCat, currentCatIdx, currentFiles;
        var statusLabel, pathField, catPopup, soundList, minDisplay, timeLabel;
        var btnPlayResume, btnStartStop;
        var durationMin, remainingSec, timerTask, isRunning, isPaused;
        var currentSynth, currentBuf, ampVal, toneVal, useXfadeVal;
        var playingCat, playingTitle;
        var quoteChar, bslashChar, fslashChar;
        var sanitizePath, getBaseName, getFileTitle, isDirEntry;
        var readConfig, writeConfig, formatRemaining, computeFadeLevel;
        var updateTransportButtons, refreshDurationLabel, populateSounds, loadLibrary;
        var stopPlayback, tickTimer, startNewSession, handleStartStop, handlePlayResume;

        categories    = [];
        filesByCat    = Dictionary.new;
        currentCatIdx = 0;
        currentFiles  = [];

        durationMin   = 60;
        remainingSec  = durationMin * 60.0;
        isRunning     = false;
        isPaused      = false;
        currentSynth  = nil;
        currentBuf    = nil;
        ampVal        = 0.75;
        toneVal       = 16000;
        useXfadeVal   = 1;
        playingCat    = "";
        playingTitle  = "";

        quoteChar  = 34.asAscii;
        bslashChar = 92.asAscii;
        fslashChar = 47.asAscii;

        scriptDir = if(opts.notNil and: { opts[\configDir].notNil }) {
            opts[\configDir];
        } {
            moduleDir;
        };
        configFilePath = scriptDir +/+ "sounds_folder_absolute_path.txt";

        sanitizePath = { |str|
            var p = (str ? "").asString.stripWhiteSpace;
            if((p.size >= 2) and: { p.first == quoteChar } and: { p.last == quoteChar }) {
                p = p.copyRange(1, p.size - 2);
            };
            while { (p.size > 3) and: { (p.last == bslashChar) or: { p.last == fslashChar } } } {
                p = p.copyRange(0, p.size - 2);
            };
            p;
        };

        isDirEntry = { |p|
            if(p.isEmpty) {
                false;
            } {
                (p.last == bslashChar) or: { p.last == fslashChar } or: { PathName(p).isFolder };
            };
        };

        getBaseName = { |p|
            var s = sanitizePath.value(p);
            var lastSep = -1;
            s.do { |c, i|
                if((c == bslashChar) or: { c == fslashChar }) { lastSep = i; };
            };
            if((lastSep >= 0) and: { lastSep < (s.size - 1) }) {
                s.copyRange(lastSep + 1, s.size - 1);
            } {
                s;
            };
        };

        getFileTitle = { |p|
            var name = getBaseName.value(p);
            var lastDot = -1;
            name.do { |c, i|
                if(c == $.) { lastDot = i; };
            };
            if(lastDot > 0) {
                name.copyRange(0, lastDot - 1);
            } {
                name;
            };
        };

        readConfig = {
            var txt = "";
            if(File.exists(configFilePath)) {
                var f = File(configFilePath, "r");
                if(f.isOpen) {
                    txt = f.readAllString;
                    f.close;
                };
            };
            sanitizePath.value(txt);
        };

        writeConfig = { |str|
            var f = File(configFilePath, "w");
            if(f.isOpen) {
                f.write(str);
                f.close;
            };
        };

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

        updateTransportButtons = {
            if(isRunning.not) {
                btnPlayResume.states = [["Play / Resume", Color.black, Color(0.82, 0.95, 0.85)]];
                btnStartStop.states  = [["Start", Color.white, Color(0.22, 0.52, 0.28)]];
            } {
                if(isPaused) {
                    btnPlayResume.states = [["Resume", Color.black, Color(0.82, 0.95, 0.85)]];
                } {
                    btnPlayResume.states = [["Pause", Color.black, Color(0.98, 0.92, 0.72)]];
                };
                btnStartStop.states = [["Stop", Color.white, Color(0.68, 0.22, 0.22)]];
            };
            btnPlayResume.value = 0;
            btnStartStop.value  = 0;
        };

        refreshDurationLabel = {
            minDisplay.string = durationMin.asString ++ " min";
            if(isRunning.not) { remainingSec = durationMin * 60.0; };
            timeLabel.string = "Left: " ++ formatRemaining.value(remainingSec)
                ++ if(isRunning and: { remainingSec <= 120.0 }) { " [FADING]" } { " (fade 2m)" };
            if(isRunning and: { currentSynth.notNil }) {
                currentSynth.set(\fadeLevel, computeFadeLevel.value(remainingSec));
            };
        };

        populateSounds = {
            if(categories.isEmpty) {
                currentFiles = [];
                soundList.items = ["(no sounds)"];
                soundList.value = 0;
            } {
                var catName = categories[currentCatIdx.clip(0, categories.size - 1)];
                currentFiles = filesByCat.at(catName) ? [];
                if(currentFiles.isEmpty) {
                    soundList.items = ["(no .ogg or .flac files)"];
                    soundList.value = 0;
                } {
                    soundList.items = currentFiles.collect { |item| item[\title] };
                    soundList.value = 0;
                };
            };
        };

        loadLibrary = { |pathStr, saveToFile = false|
            try {
                var clean = sanitizePath.value(pathStr);
                var rootEntries;
                pathField.string = clean;
                categories = [];
                filesByCat = Dictionary.new;
                currentCatIdx = 0;

                rootEntries = if(clean.isEmpty) { [] } { (clean +/+ "*").pathMatch };

                if(clean.isEmpty or: { File.exists(clean).not and: { rootEntries.isEmpty } }) {
                    catPopup.items = ["(folder not found)"];
                    catPopup.value = 0;
                    populateSounds.value;
                    statusLabel.string = if(clean.isEmpty) {
                        "Set the Sounds folder path above (or click Browse)";
                    } {
                        "Folder not found: " ++ clean;
                    };
                } {
                    var subDirs;
                    if(saveToFile) {
                        writeConfig.value(clean);
                    };

                    subDirs = rootEntries.select { |entry|
                        isDirEntry.value(entry) and: { getBaseName.value(entry).beginsWith(".").not };
                    }.sort { |a, b|
                        getBaseName.value(a).toLower < getBaseName.value(b).toLower;
                    };

                    subDirs.do { |dirEntry|
                        var dirClean = sanitizePath.value(dirEntry);
                        var catName = getBaseName.value(dirClean);
                        var items = (dirClean +/+ "*").pathMatch;
                        var audioFiles = items.select { |fp|
                            if(isDirEntry.value(fp)) {
                                false;
                            } {
                                var low = fp.toLower;
                                low.endsWith(".ogg") or: { low.endsWith(".flac") };
                            };
                        }.collect { |fp|
                            (path: fp, title: getFileTitle.value(fp));
                        }.sort { |a, b|
                            a[\title].toLower < b[\title].toLower;
                        };
                        categories = categories.add(catName);
                        filesByCat.put(catName, audioFiles);
                    };

                    if(categories.isEmpty) {
                        catPopup.items = ["(no subfolders)"];
                        catPopup.value = 0;
                        statusLabel.string = "No subfolders found in: " ++ clean;
                    } {
                        catPopup.items = categories;
                        catPopup.value = 0;
                        statusLabel.string = "Loaded " ++ categories.size ++ " categories (.ogg / .flac)";
                    };
                    populateSounds.value;
                };
            } { |err|
                statusLabel.string = "Load error: " ++ err.errorString;
                err.reportError;
            };
        };

        stopPlayback = { |statusMsg = "Stopped"|
            if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
            isRunning = false;
            isPaused  = false;
            if(currentSynth.notNil) {
                currentSynth.set(\runGate, 0);
                currentSynth = nil;
            };
            if(currentBuf.notNil) {
                var b = currentBuf;
                currentBuf = nil;
                SystemClock.sched(0.25, { b.free; nil });
            };
            remainingSec = durationMin * 60.0;
            statusLabel.string = statusMsg;
            updateTransportButtons.value;
            refreshDurationLabel.value;
        };

        tickTimer = {
            if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
            timerTask = Task({
                while { isRunning } {
                    1.0.wait;
                    if(isRunning and: { isPaused.not }) {
                        remainingSec = (remainingSec - 1.0).max(0.0);
                        defer {
                            if(currentSynth.notNil) {
                                currentSynth.set(\fadeLevel, computeFadeLevel.value(remainingSec));
                            };
                            timeLabel.string = "Left: " ++ formatRemaining.value(remainingSec)
                                ++ if(remainingSec <= 120.0) { " [FADING]" } { " (fade 2m)" };
                        };
                        if(remainingSec <= 0.0) {
                            defer { stopPlayback.value("Completed (" ++ durationMin ++ " min)"); };
                        };
                    };
                };
            }).start;
        };

        startNewSession = {
            if(categories.isEmpty) {
                statusLabel.string = "No category available. Check Sounds folder path.";
                updateTransportButtons.value;
            } {
                var catName = categories[currentCatIdx.clip(0, categories.size - 1)];
                currentFiles = filesByCat.at(catName) ? [];

                if(currentFiles.isEmpty) {
                    statusLabel.string = "No .ogg or .flac files in '" ++ catName ++ "'";
                    updateTransportButtons.value;
                } {
                    var selected = currentFiles[soundList.value.clip(0, currentFiles.size - 1)];
                    stopPlayback.value("Loading: " ++ selected[\title] ++ "...");

                    Buffer.read(s, selected[\path], action: { |buf|
                        var defName;
                        defer {
                            if(parent.isClosed) {
                                buf.free;
                            } {
                                var totalSec = durationMin * 60.0;
                                currentBuf = buf;
                                defName = ("loopTrack" ++ buf.numChannels.clip(1, 2)).asSymbol;

                                currentSynth = Synth(defName, [
                                    \buf,       buf.bufnum,
                                    \amp,       ampVal,
                                    \tone,      toneVal,
                                    \useXfade,  useXfadeVal,
                                    \runGate,   1,
                                    \pauseGate, 1,
                                    \fadeLevel, computeFadeLevel.value(totalSec)
                                ]);

                                remainingSec = totalSec;
                                isRunning    = true;
                                isPaused     = false;
                                playingCat   = catName;
                                playingTitle = selected[\title];

                                statusLabel.string = "Playing [" ++ playingCat ++ "]: " ++ playingTitle;
                                updateTransportButtons.value;
                                refreshDurationLabel.value;
                                tickTimer.value;
                            };
                        };
                    });
                };
            };
        };

        handleStartStop = {
            if(isRunning.not) { startNewSession.value; } { stopPlayback.value("Stopped"); };
        };

        handlePlayResume = {
            if(isRunning.not) {
                startNewSession.value;
            } {
                if(isPaused) {
                    isPaused = false;
                    if(currentSynth.notNil) { currentSynth.set(\pauseGate, 1); };
                    statusLabel.string = "Resumed [" ++ playingCat ++ "]: " ++ playingTitle;
                    updateTransportButtons.value;
                } {
                    isPaused = true;
                    if(currentSynth.notNil) { currentSynth.set(\pauseGate, 0); };
                    statusLabel.string = "Paused [" ++ playingCat ++ "]: " ++ playingTitle;
                    updateTransportButtons.value;
                };
            };
        };

        // Interfaccia grafica (larghezza utile 462 px)
        parent.decorator = FlowLayout(parent.bounds.moveTo(0, 0), 14@12, 10@8);

        statusLabel = StaticText(parent, 462@24)
            .string_("Initializing...")
            .font_(Font("Arial", 11, true));

        // 0. Percorso cartella Sounds (salvato in sounds_folder_absolute_path.txt)
        StaticText(parent, 78@24).string_("Sounds Dir:").font_(Font("Arial", 10, true));
        pathField = TextField(parent, 234@24)
            .font_(Font("Arial", 10))
            .action_({ |tf| loadLibrary.value(tf.string, true); });
        Button(parent, 65@24).states_([["Browse"]]).font_(Font("Arial", 10)).action_({
            FileDialog({ |res|
                var picked = if(res.isKindOf(Array)) { res[0] } { res };
                if(picked.notNil) { defer { loadLibrary.value(picked, true); }; };
            }, nil, 2, 0, true);
        });
        Button(parent, 55@24).states_([["Save"]]).font_(Font("Arial", 10, true)).action_({
            loadLibrary.value(pathField.string, true);
        });

        // 1. Categorie dinamiche
        StaticText(parent, 110@24).string_("1. Category:").font_(Font("Arial", 11, true));
        catPopup = PopUpMenu(parent, 342@24)
            .items_(["(loading...)"])
            .value_(0)
            .font_(Font("Arial", 11))
            .action_({ |menu|
                currentCatIdx = menu.value;
                populateSounds.value;
            });

        // 2. Suoni (.ogg e .flac)
        StaticText(parent, 462@20).string_("2. Sound (.ogg / .flac):").font_(Font("Arial", 11, true));
        soundList = ListView(parent, 462@185)
            .font_(Font("Arial", 11))
            .enterKeyAction_({ startNewSession.value; })
            .mouseDownAction_({ |view, x, y, mod, btn, clickCount|
                if(clickCount == 2) { startNewSession.value; };
            });

        // 3. Durata (-5 / +5 min, default 60, minimo 5, fade-out ultimi 2 min)
        StaticText(parent, 90@26).string_("3. Duration:").font_(Font("Arial", 11, true));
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

        // 4. Pulsanti affiancati e allineati (226 + 10 + 226 = 462 px)
        btnPlayResume = Button(parent, 226@36)
            .states_([["Play / Resume", Color.black, Color(0.82, 0.95, 0.85)]])
            .font_(Font("Arial", 11, true))
            .action_(handlePlayResume);

        btnStartStop = Button(parent, 226@36)
            .states_([["Start", Color.white, Color(0.22, 0.52, 0.28)]])
            .font_(Font("Arial", 11, true))
            .action_(handleStartStop);

        // Controlli audio
        EZSlider(parent, 462@24, "Volume",
            ControlSpec(0, 1.0, \lin, 0.01, ampVal),
            { |ez|
                ampVal = ez.value;
                if(currentSynth.notNil) { currentSynth.set(\amp, ampVal); };
            }, labelWidth: 95);

        EZSlider(parent, 462@24, "Tone (Hz)",
            ControlSpec(400, 16000, \exp, 1, toneVal),
            { |ez|
                toneVal = ez.value;
                if(currentSynth.notNil) { currentSynth.set(\tone, toneVal); };
            }, labelWidth: 95);

        CheckBox(parent, 462@22, "Equal-power crossfade on loop boundary (1.5s)")
            .value_(true)
            .action_({ |cb|
                useXfadeVal = cb.value.asInteger;
                if(currentSynth.notNil) { currentSynth.set(\useXfade, useXfadeVal); };
            });

        // Caricamento iniziale del percorso
        initialPath = readConfig.value;
        if(initialPath.isEmpty) {
            initialPath = sanitizePath.value(defaultSoundsPath);
            if(initialPath.isEmpty.not) {
                writeConfig.value(initialPath);
            };
        };

        updateTransportButtons.value;
        refreshDurationLabel.value;
        loadLibrary.value(initialPath, false);

        (
            pause: {
                if(isRunning and: { isPaused.not }) {
                    isPaused = true;
                    if(currentSynth.notNil) { currentSynth.set(\pauseGate, 0); };
                    statusLabel.string = "Paused [" ++ playingCat ++ "]: " ++ playingTitle;
                    updateTransportButtons.value;
                };
            },
            cleanup: {
                stopPlayback.value("Closed");
            }
        );
    }
);

if(~resonanceLabLoading.isNil) {
    // Configurazione WASAPI Windows: 48 kHz, ingresso microfono disabilitato
    s.options.numInputBusChannels = 0;
    s.options.sampleRate = 48000;

    s.waitForBoot({
        module[\registerSynthDefs].value;
        s.sync;

        defer {
            var rawName = if(thisProcess.nowExecutingPath.notNil) {
                PathName(thisProcess.nowExecutingPath).fileNameWithoutExtension;
            } {
                "Loop Player";
            };
            var win = Window(makeAppTitle.value(rawName), Rect(200, 120, 490, 535)).front;
            var ctrl = module[\buildUI].value(win.view, (configDir: moduleDir));
            win.onClose = { ctrl[\cleanup].value; };
            CmdPeriod.doOnce({ if(win.isClosed.not) { win.close; }; });
        };
    });
};

module;
)
