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

// Configurazione audio Windows: ingresso microfono disabilitato, sample rate nativo del device
s.options.numInputBusChannels = 0;
s.options.sampleRate = nil;

s.waitForBoot({
    loopPlayerMod[\registerSynthDefs].value;
    noiseGenMod[\registerSynthDefs].value;

    s.sync;

    defer {
        var win, tabBar, btnTabLoop, btnTabNoise;
        var outputBar, outDevicePopup, btnRefreshDev, btnApplyDev;
        var loopContainer, noiseContainer;
        var loopCtrl, noiseCtrl;
        var currentTab = -1, stoppingAll = false, isSwitchingDevice = false;
        var deviceValues, deviceLabels;
        var buildDeviceList, refreshDeviceList, setOutputControlsEnabled, switchOutputDevice;
        var updateTabStyles, updateTabLocks, stopAllModules, selectTab;

        win = Window(appTitle, Rect(200, 50, 490, 678)).front;

        // Barra tab (altezza 44 px)
        tabBar = CompositeView(win, Rect(0, 0, 490, 44));
        tabBar.background = Color(0.86, 0.88, 0.90);

        btnTabLoop = Button(tabBar, Rect(14, 7, 226, 30))
            .action_({ selectTab.value(0); });

        btnTabNoise = Button(tabBar, Rect(250, 7, 226, 30))
            .action_({ selectTab.value(1); });

        // Barra comune selezione periferica di output (altezza 38 px, condivisa da entrambi i tab)
        outputBar = CompositeView(win, Rect(0, 44, 490, 38));
        outputBar.background = Color(0.91, 0.92, 0.94);

        StaticText(outputBar, Rect(14, 7, 52, 24))
            .string_("Output:")
            .font_(Font("Arial", 10, true));

        outDevicePopup = PopUpMenu(outputBar, Rect(70, 7, 276, 24))
            .font_(Font("Arial", 10))
            .action_({ |menu|
                if(isSwitchingDevice.not and: { deviceValues.notNil }) {
                    var targetDev = deviceValues[menu.value.clip(0, deviceValues.size - 1)];
                    switchOutputDevice.value(targetDev);
                };
            });

        btnRefreshDev = Button(outputBar, Rect(354, 7, 60, 24))
            .states_([["Refresh"]])
            .font_(Font("Arial", 10))
            .action_({
                if(isSwitchingDevice.not) { refreshDeviceList.value; };
            });

        btnApplyDev = Button(outputBar, Rect(420, 7, 56, 24))
            .states_([["Apply"]])
            .font_(Font("Arial", 10, true))
            .action_({
                if(isSwitchingDevice.not and: { deviceValues.notNil }) {
                    var targetDev = deviceValues[outDevicePopup.value.clip(0, deviceValues.size - 1)];
                    switchOutputDevice.value(targetDev);
                };
            });

        loopContainer  = CompositeView(win, Rect(0, 82, 490, 596));
        noiseContainer = CompositeView(win, Rect(0, 82, 490, 596));

        buildDeviceList = {
            var raw = try { ServerOptions.outDevices } { [] };
            var wasapi = List.new, asio = List.new, ds = List.new, other = List.new;
            var ordered = List.new;
            raw.do { |dev|
                case
                { dev.beginsWith("Windows WASAPI :") }      { wasapi.add(dev); }
                { dev.beginsWith("ASIO :") }                { asio.add(dev); }
                { dev.beginsWith("Windows DirectSound :") } { ds.add(dev); }
                { other.add(dev); };
            };
            ordered.addAll(wasapi.sort);
            ordered.addAll(asio.sort);
            ordered.addAll(ds.sort);
            ordered.addAll(other.sort);
            ordered.asArray;
        };

        refreshDeviceList = {
            var prevDev = if(deviceValues.notNil and: { deviceValues.notEmpty }) {
                deviceValues[outDevicePopup.value.clip(0, deviceValues.size - 1)];
            } {
                s.options.outDevice;
            };
            var detected = buildDeviceList.value;
            var matchIdx = 0;

            deviceValues = [nil] ++ detected;
            deviceLabels = ["System Default"] ++ detected;

            if(prevDev.notNil) {
                var found = deviceValues.indexOfEqual(prevDev);
                if(found.notNil) { matchIdx = found; };
            };

            if(win.isClosed.not) {
                outDevicePopup.items = deviceLabels;
                outDevicePopup.value = matchIdx;
            };
        };

        setOutputControlsEnabled = { |enabled|
            if(win.isClosed.not) {
                outDevicePopup.enabled = enabled;
                btnRefreshDev.enabled  = enabled;
                btnApplyDev.enabled    = enabled;
                btnApplyDev.states_([[if(enabled) { "Apply" } { "..." }]]).value_(0);
            };
        };

        switchOutputDevice = { |targetDev|
            var finishReady, doBoot;
            if(isSwitchingDevice.not) {
                isSwitchingDevice = true;
                setOutputControlsEnabled.value(false);
                stopAllModules.value;

                if(win.isClosed.not) {
                    btnTabLoop.enabled  = false;
                    btnTabNoise.enabled = false;
                };

                finishReady = {
                    loopPlayerMod[\registerSynthDefs].value;
                    noiseGenMod[\registerSynthDefs].value;
                    s.sync;
                    defer {
                        if(win.isClosed.not) {
                            if(noiseCtrl.notNil and: { noiseCtrl[\onServerReady].notNil }) {
                                noiseCtrl[\onServerReady].value;
                            };
                            isSwitchingDevice = false;
                            setOutputControlsEnabled.value(true);
                            updateTabLocks.value;
                        };
                    };
                };

                doBoot = {
                    s.options.numInputBusChannels = 0;
                    s.options.outDevice = targetDev;
                    s.options.sampleRate = nil;
                    s.waitForBoot(
                        onComplete: finishReady,
                        limit: 40,
                        onFailure: {
                            // Se la periferica selezionata fallisce, torna su System Default
                            s.options.outDevice = nil;
                            s.options.sampleRate = nil;
                            s.waitForBoot(
                                onComplete: {
                                    defer {
                                        if(win.isClosed.not) { outDevicePopup.value = 0; };
                                    };
                                    finishReady.value;
                                },
                                limit: 40,
                                onFailure: {
                                    defer {
                                        if(win.isClosed.not) {
                                            isSwitchingDevice = false;
                                            setOutputControlsEnabled.value(true);
                                            updateTabLocks.value;
                                        };
                                    };
                                }
                            );
                            true;
                        }
                    );
                };

                if(s.serverRunning) {
                    s.quit(
                        onComplete: { SystemClock.sched(0.35, { doBoot.value; nil; }); },
                        onFailure:  { SystemClock.sched(0.35, { doBoot.value; nil; }); }
                    );
                } {
                    doBoot.value;
                };
            };
        };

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
                btnTabLoop.states_([["Sound Player", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).enabled_(isSwitchingDevice.not).value_(0);
                btnTabNoise.states_([["Noise Generator",
                    if(loopActive or: { isSwitchingDevice }) { lockedFg } { inactiveFg },
                    if(loopActive or: { isSwitchingDevice }) { lockedBg } { inactiveBg }]])
                    .font_(Font("Arial", 11, false)).enabled_(loopActive.not and: { isSwitchingDevice.not }).value_(0);
            } {
                btnTabLoop.states_([["Sound Player",
                    if(noiseActive or: { isSwitchingDevice }) { lockedFg } { inactiveFg },
                    if(noiseActive or: { isSwitchingDevice }) { lockedBg } { inactiveBg }]])
                    .font_(Font("Arial", 11, false)).enabled_(noiseActive.not and: { isSwitchingDevice.not }).value_(0);
                btnTabNoise.states_([["Noise Generator", activeFg, activeBg]])
                    .font_(Font("Arial", 11, true)).enabled_(isSwitchingDevice.not).value_(0);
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

        refreshDeviceList.value;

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
            if(isSwitchingDevice.not and: { currentTab != idx }) {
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
