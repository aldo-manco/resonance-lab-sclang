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
                    runGate = 1, pauseGate = 1, fadeLevel = 1.0,
                    fadeTime = 1.0,
                    seekPos = 0.0, t_seek = 0;

                var numFrames, bufSR, dur, xf, step, ft, slewRate;
                var startEnv, pauseEnv, timerGain, playOn, rate, seekRate;
                var seekDip, seekTrig, seekMask;
                var gaplessTargetSec, gaplessTargetFrame, gaplessSig, gaplessPos;
                var xfTargetSec, xfTargetFrame, xfPos, wrapTrig, curVoice, hasTail;
                var voiceStartFrame, trigA, trigB, voiceA, voiceB;
                var xfFrac, curGain, tailGain, gainA, gainB, xfadeSig;
                var sig, activePos, activeDur;

                numFrames = BufFrames.kr(buf).max(2);
                bufSR     = BufSampleRate.kr(buf).max(1);
                dur       = (numFrames / bufSR).max(0.2);
                xf        = xfade.clip(0.05, dur * 0.45);
                step      = (dur - xf).max(0.1);

                ft        = fadeTime.max(0.02);
                slewRate  = 1.0 / ft;
                startEnv  = EnvGen.kr(Env.asr(ft, 1.0, ft, \lin), runGate, doneAction: 2);
                pauseEnv  = Slew.kr(pauseGate.clip(0.0, 1.0), slewRate, slewRate);
                timerGain = Lag.kr(fadeLevel.clip(0.0, 1.0), 0.6);

                // De-click dip on seek: fade to 0 in 8ms, jump playhead, fade back in 12ms
                seekDip  = EnvGen.kr(Env([1, 0, 1], [0.008, 0.012], \lin), t_seek);
                seekTrig = TDelay.kr(t_seek, 0.008);
                seekMask = 1 - Trig1.kr(seekTrig, ControlDur.ir * 2.5);

                playOn   = (pauseEnv > 0.0001);
                seekRate = (playOn + seekTrig).clip(0, 1);
                rate     = BufRateScale.kr(buf) * seekRate;

                // 1. Gapless loop
                gaplessTargetSec   = seekPos.clip(0.0, 1.0) * (dur - 0.02).max(0.0);
                gaplessTargetFrame = (gaplessTargetSec * bufSR).clip(0, numFrames - 1);
                gaplessSig = PlayBuf.ar(ch, buf, rate, seekTrig, gaplessTargetFrame, loop: 1);
                gaplessPos = Phasor.kr(seekTrig, playOn * ControlDur.ir, 0, dur, gaplessTargetSec);

                // 2. Equal-power crossfade loop (pause- & seek-aware)
                xfTargetSec   = seekPos.clip(0.0, 1.0) * (step - 0.02).max(0.0);
                xfTargetFrame = (xfTargetSec * bufSR).clip(0, numFrames - 1);
                xfPos         = Phasor.kr(seekTrig, playOn * ControlDur.ir, 0, step, xfTargetSec);

                wrapTrig = (HPZ1.kr(xfPos) < -0.02) * seekMask;
                curVoice = ToggleFF.kr(wrapTrig);
                hasTail  = SetResetFF.kr(wrapTrig, seekTrig + Impulse.kr(0));

                voiceStartFrame = Select.kr(wrapTrig > 0, [xfTargetFrame, 0]);
                trigA = (wrapTrig * (1 - curVoice)) + (seekTrig * (1 - curVoice));
                trigB = (wrapTrig * curVoice) + (seekTrig * curVoice);

                voiceA = PlayBuf.ar(ch, buf, rate, trigA, voiceStartFrame, loop: 0);
                voiceB = PlayBuf.ar(ch, buf, rate, trigB, voiceStartFrame, loop: 0);

                xfFrac   = (xfPos / xf).clip(0.0, 1.0);
                curGain  = Select.kr(hasTail, [1.0, sin(xfFrac * 0.5pi)]);
                tailGain = Select.kr(hasTail, [0.0, cos(xfFrac * 0.5pi)]);
                gainA    = Select.kr(curVoice, [curGain, tailGain]);
                gainB    = Select.kr(curVoice, [tailGain, curGain]);

                xfadeSig = (voiceA * K2A.ar(gainA)) + (voiceB * K2A.ar(gainB));

                sig = SelectX.ar(useXfade.lag(0.1), [gaplessSig, xfadeSig]);
                if(ch == 1) { sig = sig ! 2; };

                sig = LPF.ar(LeakDC.ar(sig), tone.lag(0.15));
                sig = Limiter.ar(sig * amp.lag(0.1) * startEnv * pauseEnv * timerGain * seekDip, 0.92);

                activePos = Select.kr(useXfade > 0.5, [gaplessPos, xfPos]);
                activeDur = Select.kr(useXfade > 0.5, [dur, step]);
                SendReply.kr(Impulse.kr(10), '/loopPlayerPos', [activePos, activeDur]);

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
        var btnStart, btnPauseResume, btnStop;
        var seekRow, seekSlider, trackTimeLabel, volSlider, toneSlider;
        var durationMin, remainingSec, timerTask, isRunning, isPaused;
        var currentSynth, currentBuf, activeSynths, activeBufs, loadToken;
        var ampVal, toneVal, useXfadeVal;
        var trackDurSec, trackPosSec, isScrubbing, lastSeekTime, posOscFunc;
        var playingCat, playingTitle;
        var onStateChange, onStopAll;
        var quoteChar, bslashChar, fslashChar;
        var sanitizePath, getBaseName, getFileTitle, isDirEntry;
        var readConfig, writeConfig, formatRemaining, formatTrackTime, computeFadeLevel;
        var updateSeekDisplay, sendSeekToSynth, notifyStateChange;
        var updateTransportButtons, refreshDurationLabel, populateSounds, loadLibrary;
        var stopPlayback, tickTimer, restartCurrentTrack, startNewSession;
        var handleStart, handleStop, handlePauseResume;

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
        activeSynths  = List.new;
        activeBufs    = List.new;
        loadToken     = 0;
        ampVal        = 0.75;
        toneVal       = 16000;
        useXfadeVal   = 1;
        trackDurSec   = 0.0;
        trackPosSec   = 0.0;
        isScrubbing   = false;
        lastSeekTime  = 0.0;
        posOscFunc    = nil;
        playingCat    = "";
        playingTitle  = "";

        onStateChange = if(opts.notNil) { opts[\onStateChange] } { nil };
        onStopAll     = if(opts.notNil) { opts[\onStopAll] } { nil };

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

        formatTrackTime = { |sec|
            var s = sec.max(0).floor.asInteger;
            var hrs = s.div(3600);
            var mins = s.div(60).mod(60);
            var secs = s.mod(60);
            var mStr = if(mins < 10) { "0" ++ mins } { mins.asString };
            var sStr = if(secs < 10) { "0" ++ secs } { secs.asString };
            if(hrs > 0) {
                hrs.asString ++ ":" ++ mStr ++ ":" ++ sStr;
            } {
                mStr ++ ":" ++ sStr;
            };
        };

        computeFadeLevel = { |secLeft|
            if(secLeft > 120.0) { 1.0 } { (secLeft / 120.0).clip(0.0, 1.0) };
        };

        updateSeekDisplay = { |posSec, durSec|
            if(durSec > 0.0) {
                var norm = (posSec / durSec).clip(0.0, 1.0);
                if(isScrubbing.not) { seekSlider.value = norm; };
                trackTimeLabel.string = formatTrackTime.value(posSec) ++ " / " ++ formatTrackTime.value(durSec);
            } {
                seekSlider.value = 0.0;
                trackTimeLabel.string = "00:00 / --:--";
            };
        };

        sendSeekToSynth = { |normPos|
            var clamped = normPos.clip(0.0, 1.0);
            if(isRunning and: { currentSynth.notNil }) {
                lastSeekTime = Main.elapsedTime;
                trackPosSec  = clamped * trackDurSec;
                currentSynth.set(\seekPos, clamped, \t_seek, 1);
                if(trackDurSec > 0.0) {
                    trackTimeLabel.string = formatTrackTime.value(trackPosSec) ++ " / " ++ formatTrackTime.value(trackDurSec);
                };
            };
        };

        notifyStateChange = {
            if(onStateChange.notNil) { onStateChange.value; };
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

        stopPlayback = { |statusMsg = "Stopped", notifyAll = false, fastFade = false|
            var synthsToStop, bufsToFree, relTime;
            loadToken = loadToken + 1;
            if(timerTask.notNil) { timerTask.stop; timerTask = nil; };
            isRunning   = false;
            isPaused    = false;
            isScrubbing = false;
            trackDurSec = 0.0;
            trackPosSec = 0.0;

            relTime = if(fastFade) { 0.08 } { 1.0 };

            synthsToStop = activeSynths.copy;
            if(currentSynth.notNil and: { synthsToStop.includes(currentSynth).not }) {
                synthsToStop.add(currentSynth);
            };
            activeSynths.clear;
            currentSynth = nil;
            synthsToStop.do { |syn|
                try { syn.set(\fadeTime, relTime, \runGate, 0); };
            };

            bufsToFree = activeBufs.copy;
            if(currentBuf.notNil and: { bufsToFree.includes(currentBuf).not }) {
                bufsToFree.add(currentBuf);
            };
            activeBufs.clear;
            currentBuf = nil;
            if(bufsToFree.notEmpty) {
                SystemClock.sched(relTime + 0.35, {
                    bufsToFree.do { |b| try { b.free; }; };
                    nil;
                });
            };

            remainingSec = durationMin * 60.0;
            if(parent.isClosed.not) {
                statusLabel.string = statusMsg;
                seekSlider.enabled = false;
                updateSeekDisplay.value(0.0, 0.0);
                updateTransportButtons.value;
                refreshDurationLabel.value;
            };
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
                                if(currentSynth.notNil) {
                                    currentSynth.set(\fadeLevel, computeFadeLevel.value(remainingSec));
                                };
                                timeLabel.string = "Left: " ++ formatRemaining.value(remainingSec)
                                    ++ if(remainingSec <= 120.0) { " [FADING]" } { " (fade 2m)" };
                            };
                        };
                        if(remainingSec <= 0.0) {
                            defer {
                                if(parent.isClosed.not) {
                                    stopPlayback.value("Completed (" ++ durationMin ++ " min)");
                                };
                            };
                        };
                    };
                };
            }).start;
        };

        restartCurrentTrack = {
            if(isRunning and: { currentBuf.notNil }) {
                var totalSec = durationMin * 60.0;
                var defName = ("loopTrack" ++ currentBuf.numChannels.clip(1, 2)).asSymbol;
                var oldSynths = activeSynths.copy;
                var syn;

                if(currentSynth.notNil and: { oldSynths.includes(currentSynth).not }) {
                    oldSynths.add(currentSynth);
                };
                activeSynths.clear;
                oldSynths.do { |oldSyn|
                    try { oldSyn.set(\fadeTime, 0.06, \runGate, 0); };
                };

                syn = Synth(defName, [
                    \buf,       currentBuf.bufnum,
                    \amp,       ampVal,
                    \tone,      toneVal,
                    \useXfade,  useXfadeVal,
                    \runGate,   1,
                    \pauseGate, 1,
                    \fadeLevel, computeFadeLevel.value(totalSec),
                    \fadeTime,  1.0,
                    \seekPos,   0.0
                ]);
                currentSynth = syn;
                activeSynths.add(syn);

                remainingSec = totalSec;
                trackPosSec  = 0.0;
                isPaused     = false;
                isScrubbing  = false;
                lastSeekTime = Main.elapsedTime;

                updateSeekDisplay.value(0.0, trackDurSec);
                statusLabel.string = "Playing [" ++ playingCat ++ "]: " ++ playingTitle;
                updateTransportButtons.value;
                refreshDurationLabel.value;
                tickTimer.value;
                notifyStateChange.value;
            };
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
                    var myToken;
                    stopPlayback.value("Loading: " ++ selected[\title] ++ "...", false);
                    myToken = loadToken;

                    Buffer.read(s, selected[\path], action: { |buf|
                        var defName;
                        defer {
                            if(parent.isClosed or: { myToken != loadToken }) {
                                buf.free;
                            } {
                                var totalSec = durationMin * 60.0;
                                var rawDur = (buf.numFrames / (buf.sampleRate.max(1))).max(0.2);
                                var xfSec  = 1.5.clip(0.05, rawDur * 0.45);
                                var syn;
                                currentBuf = buf;
                                activeBufs.add(buf);
                                defName = ("loopTrack" ++ buf.numChannels.clip(1, 2)).asSymbol;

                                syn = Synth(defName, [
                                    \buf,       buf.bufnum,
                                    \amp,       ampVal,
                                    \tone,      toneVal,
                                    \useXfade,  useXfadeVal,
                                    \runGate,   1,
                                    \pauseGate, 1,
                                    \fadeLevel, computeFadeLevel.value(totalSec),
                                    \fadeTime,  1.0,
                                    \seekPos,   0.0
                                ]);
                                currentSynth = syn;
                                activeSynths.add(syn);

                                remainingSec = totalSec;
                                trackDurSec  = if(useXfadeVal == 1) { (rawDur - xfSec).max(0.1) } { rawDur };
                                trackPosSec  = 0.0;
                                isRunning    = true;
                                isPaused     = false;
                                isScrubbing  = false;
                                playingCat   = catName;
                                playingTitle = selected[\title];

                                seekSlider.enabled = true;
                                updateSeekDisplay.value(0.0, trackDurSec);
                                statusLabel.string = "Playing [" ++ playingCat ++ "]: " ++ playingTitle;
                                updateTransportButtons.value;
                                refreshDurationLabel.value;
                                tickTimer.value;
                                notifyStateChange.value;
                            };
                        };
                    });
                };
            };
        };

        handleStart = {
            if(isRunning) {
                restartCurrentTrack.value;
            } {
                startNewSession.value;
            };
        };

        handleStop = {
            stopPlayback.value("Stopped", true);
        };

        handlePauseResume = {
            if(isRunning) {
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
                notifyStateChange.value;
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
            .enterKeyAction_({
                if(isRunning) {
                    statusLabel.string = "Press Stop before changing track (current: " ++ playingTitle ++ ")";
                } {
                    startNewSession.value;
                };
            })
            .mouseDownAction_({ |view, x, y, mod, btn, clickCount|
                if(clickCount == 2) {
                    if(isRunning) {
                        statusLabel.string = "Press Stop before changing track (current: " ++ playingTitle ++ ")";
                    } {
                        startNewSession.value;
                    };
                };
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

        // 4. Pulsanti di trasporto (147 + 10 + 148 + 10 + 147 = 462 px)
        btnStart = Button(parent, 147@36)
            .states_([["Start", Color.white, Color(0.22, 0.52, 0.28)]])
            .font_(Font("Arial", 11, true))
            .action_(handleStart);

        btnPauseResume = Button(parent, 148@36)
            .states_([["Pause / Resume", Color(0.45, 0.45, 0.45), Color(0.86, 0.86, 0.86)]])
            .font_(Font("Arial", 11, true))
            .enabled_(false)
            .action_(handlePauseResume);

        btnStop = Button(parent, 147@36)
            .states_([["Stop", Color.white, Color(0.58, 0.34, 0.34)]])
            .font_(Font("Arial", 11, true))
            .action_(handleStop);

        // Barra di scorrimento riproduzione audio (allineata a Volume e Tone: 76 | 6 | 282 | 6 | 92 = 462 px)
        seekRow = CompositeView(parent, 462@24);
        StaticText(seekRow, Rect(0, 0, 76, 24))
            .string_("Position")
            .align_(\right);

        seekSlider = Slider(seekRow, Rect(82, 0, 282, 24))
            .value_(0.0)
            .enabled_(false)
            .mouseDownAction_({ |sl|
                if(isRunning) { isScrubbing = true; };
            })
            .mouseUpAction_({ |sl|
                if(isRunning) {
                    isScrubbing = false;
                    sendSeekToSynth.value(sl.value);
                };
            })
            .action_({ |sl|
                if(isRunning) {
                    if(isScrubbing) {
                        var previewSec = sl.value * trackDurSec;
                        if(trackDurSec > 0.0) {
                            trackTimeLabel.string = formatTrackTime.value(previewSec) ++ " / " ++ formatTrackTime.value(trackDurSec);
                        };
                        if((Main.elapsedTime - lastSeekTime) >= 0.10) {
                            sendSeekToSynth.value(sl.value);
                        };
                    } {
                        sendSeekToSynth.value(sl.value);
                    };
                };
            });

        trackTimeLabel = StaticText(seekRow, Rect(370, 0, 92, 24))
            .string_("00:00 / --:--")
            .align_(\center)
            .font_(Font("Arial", 10));

        // Controlli audio (stessa geometria: labelWidth 76, gap 6, slider 282, gap 6, numberWidth 92)
        volSlider = EZSlider(parent, 462@24, "Volume",
            ControlSpec(0, 1.0, \lin, 0.01, ampVal),
            { |ez|
                ampVal = ez.value;
                if(currentSynth.notNil) { currentSynth.set(\amp, ampVal); };
            },
            labelWidth: 76, numberWidth: 92, gap: 6@0, margin: 0@0);

        toneSlider = EZSlider(parent, 462@24, "Tone (Hz)",
            ControlSpec(400, 16000, \exp, 1, toneVal),
            { |ez|
                toneVal = ez.value;
                if(currentSynth.notNil) { currentSynth.set(\tone, toneVal); };
            },
            labelWidth: 76, numberWidth: 92, gap: 6@0, margin: 0@0);

        CheckBox(parent, 462@22, "Equal-power crossfade on loop boundary (1.5s)")
            .value_(true)
            .action_({ |cb|
                useXfadeVal = cb.value.asInteger;
                if(currentSynth.notNil) {
                    var normPos = if(trackDurSec > 0.0) { (trackPosSec / trackDurSec).clip(0.0, 1.0) } { 0.0 };
                    currentSynth.set(\useXfade, useXfadeVal);
                    if(isRunning) { sendSeekToSynth.value(normPos); };
                };
            });

        posOscFunc = OSCFunc({ |msg|
            if(currentSynth.notNil and: { msg[1] == currentSynth.nodeID }) {
                var pos = msg[3];
                var dur = msg[4];
                if((Main.elapsedTime - lastSeekTime) >= 0.15) {
                    defer {
                        if(parent.isClosed.not and: { isRunning } and: { isScrubbing.not }) {
                            trackPosSec = pos;
                            trackDurSec = dur;
                            updateSeekDisplay.value(pos, dur);
                        };
                    };
                };
            };
        }, '/loopPlayerPos', s.addr);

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
            isRunning: { isRunning },
            stop: {
                stopPlayback.value("Stopped", false);
            },
            pause: {
                if(isRunning and: { isPaused.not }) {
                    isPaused = true;
                    if(currentSynth.notNil) { currentSynth.set(\pauseGate, 0); };
                    statusLabel.string = "Paused [" ++ playingCat ++ "]: " ++ playingTitle;
                    updateTransportButtons.value;
                    notifyStateChange.value;
                };
            },
            cleanup: {
                if(posOscFunc.notNil) { posOscFunc.free; posOscFunc = nil; };
                stopPlayback.value("Closed", false, true);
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
            var win = Window(makeAppTitle.value(rawName), Rect(200, 120, 490, 545)).front;
            var ctrl = module[\buildUI].value(win.view, (configDir: moduleDir));
            win.onClose = { ctrl[\cleanup].value; };
            CmdPeriod.doOnce({ if(win.isClosed.not) { win.close; }; });
        };
    });
};

module;
)
