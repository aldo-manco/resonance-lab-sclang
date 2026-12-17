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
        var currentTab = -1;
        var updateTabStyles, selectTab;

        win = Window(appTitle, Rect(200, 90, 490, 610)).front;

        tabBar = CompositeView(win, Rect(0, 0, 490, 44));
        tabBar.background = Color(0.86, 0.88, 0.90);

        btnTabLoop = Button(tabBar, Rect(14, 7, 226, 30))
            .action_({ selectTab.value(0); });

        btnTabNoise = Button(tabBar, Rect(250, 7, 226, 30))
            .action_({ selectTab.value(1); });

        loopContainer  = CompositeView(win, Rect(0, 44, 490, 566));
        noiseContainer = CompositeView(win, Rect(0, 44, 490, 566));

        loopCtrl  = loopPlayerMod[\buildUI].value(loopContainer, (configDir: scriptDir));
        noiseCtrl = noiseGenMod[\buildUI].value(noiseContainer, (startMuted: true));

        updateTabStyles = { |activeIdx|
            var activeBg   = Color(0.22, 0.42, 0.62);
            var inactiveBg = Color(0.78, 0.80, 0.84);
            var activeFg   = Color.white;
            var inactiveFg = Color(0.2, 0.2, 0.2);

            if(activeIdx == 0) {
                btnTabLoop.states_([["Loop Player", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).value_(0);
                btnTabNoise.states_([["Sound Generator", inactiveFg, inactiveBg]])
                    .font_(Font("Arial", 11, false)).value_(0);
            } {
                btnTabLoop.states_([["Loop Player", inactiveFg, inactiveBg]])
                    .font_(Font("Arial", 11, false)).value_(0);
                btnTabNoise.states_([["Sound Generator", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).value_(0);
            };
        };

        selectTab = { |idx|
            if(currentTab != idx) {
                if(currentTab == 0) { loopCtrl[\pause].value; };
                if(currentTab == 1) { noiseCtrl[\pause].value; };

                currentTab = idx;
                loopContainer.visible  = (idx == 0);
                noiseContainer.visible = (idx == 1);
                updateTabStyles.value(idx);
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
