(
var scriptDir, rawName, cleanName, appTitle;
var loopPlayerMod, noiseGenMod;

scriptDir = if(thisProcess.nowExecutingPath.notNil) {
    PathName(thisProcess.nowExecutingPath).pathOnly;
} {
    File.getcwd;
};

rawName = if(thisProcess.nowExecutingPath.notNil) {
    PathName(thisProcess.nowExecutingPath).fileNameWithoutExtension;
} {
    "ResonanceLab";
};
cleanName = rawName.replace("_", " ").replace("-", " ");
appTitle = "";
cleanName.do { |ch, idx|
    if((idx > 0) and: { ch.isUpper } and: { cleanName[idx - 1].isLower }) {
        appTitle = appTitle ++ " ";
    };
    appTitle = appTitle ++ ch;
};

~resonanceLabLoading = true;
protect {
    loopPlayerMod = (scriptDir +/+ "LoopPlayer.scd").load;
    noiseGenMod   = (scriptDir +/+ "NoiseGenerator.scd").load;
} {
    ~resonanceLabLoading = nil;
};

// Configurazione WASAPI Windows: 48 kHz, ingresso microfono disabilitato
s.options.numInputBusChannels = 0;
s.options.sampleRate = 48000;

s.waitForBoot({
    loopPlayerMod[\registerSynthDefs].value;
    noiseGenMod[\registerSynthDefs].value;

    s.sync;

    defer {
        var win, tabBar, btnTabLoop, btnTabNoise;
        var loopContainer, noiseContainer;
        var loopCtrl, noiseCtrl;
        var currentTab = -1, stoppingAll = false;
        var updateTabStyles, updateTabLocks, stopAllModules, selectTab;

        win = Window(appTitle, Rect(200, 70, 490, 640)).front;

        tabBar = CompositeView(win, Rect(0, 0, 490, 44));
        tabBar.background = Color(0.86, 0.88, 0.90);

        btnTabLoop = Button(tabBar, Rect(14, 7, 226, 30))
            .action_({ selectTab.value(0); });

        btnTabNoise = Button(tabBar, Rect(250, 7, 226, 30))
            .action_({ selectTab.value(1); });

        loopContainer  = CompositeView(win, Rect(0, 44, 490, 596));
        noiseContainer = CompositeView(win, Rect(0, 44, 490, 596));

        updateTabStyles = { |activeIdx|
            var activeBg   = Color(0.22, 0.42, 0.62);
            var inactiveBg = Color(0.78, 0.80, 0.84);
            var lockedBg   = Color(0.86, 0.87, 0.89);
            var activeFg   = Color.white;
            var inactiveFg = Color(0.2, 0.2, 0.2);
            var lockedFg   = Color(0.55, 0.55, 0.55);
            var loopActive  = (loopCtrl.notNil and: { loopCtrl[\isRunning].value });
            var noiseActive = (noiseCtrl.notNil and: { noiseCtrl[\isRunning].value });

            if(activeIdx == 0) {
                btnTabLoop.states_([["Loop Player", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).enabled_(true).value_(0);
                btnTabNoise.states_([["Sound Generator",
                    if(loopActive) { lockedFg } { inactiveFg },
                    if(loopActive) { lockedBg } { inactiveBg }]])
                    .font_(Font("Arial", 11, false)).enabled_(loopActive.not).value_(0);
            } {
                btnTabLoop.states_([["Loop Player",
                    if(noiseActive) { lockedFg } { inactiveFg },
                    if(noiseActive) { lockedBg } { inactiveBg }]])
                    .font_(Font("Arial", 11, false)).enabled_(noiseActive.not).value_(0);
                btnTabNoise.states_([["Sound Generator", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).enabled_(true).value_(0);
            };
        };

        updateTabLocks = {
            if(win.isClosed.not and: { currentTab >= 0 }) {
                updateTabStyles.value(currentTab);
            };
        };

        stopAllModules = {
            if(stoppingAll.not) {
                stoppingAll = true;
                protect {
                    if(loopCtrl.notNil)  { loopCtrl[\stop].value; };
                    if(noiseCtrl.notNil) { noiseCtrl[\stop].value; };
                } {
                    stoppingAll = false;
                };
                updateTabLocks.value;
            };
        };

        loopCtrl = loopPlayerMod[\buildUI].value(loopContainer, (
            configDir: scriptDir,
            onStateChange: updateTabLocks,
            onStopAll: stopAllModules
        ));
        noiseCtrl = noiseGenMod[\buildUI].value(noiseContainer, (
            startMuted: true,
            onStateChange: updateTabLocks,
            onStopAll: stopAllModules
        ));

        selectTab = { |idx|
            if(currentTab != idx) {
                var activeRunning = false;
                if(currentTab == 0 and: { loopCtrl.notNil })  { activeRunning = loopCtrl[\isRunning].value; };
                if(currentTab == 1 and: { noiseCtrl.notNil }) { activeRunning = noiseCtrl[\isRunning].value; };

                if(activeRunning.not) {
                    currentTab = idx;
                    loopContainer.visible  = (idx == 0);
                    noiseContainer.visible = (idx == 1);
                    updateTabStyles.value(idx);
                };
            };
        };

        selectTab.value(0);

        win.onClose = {
            loopCtrl[\cleanup].value;
            noiseCtrl[\cleanup].value;
        };

        CmdPeriod.doOnce({ if(win.isClosed.not) { win.close; }; });
    };
});
)
