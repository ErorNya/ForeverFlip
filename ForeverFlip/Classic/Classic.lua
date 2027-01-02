-- Saved variables only become available at ADDON_LOADED. At this point no window has
-- been attached yet. Keep one set of engine listeners, controller events and skin hooks.
local F = ForeverFlip
local UI = F.UI
local windows = {}
local listeners = {}
for event, list in pairs(F.Engine.listeners) do
    listeners[event] = #list
end

function F.classicWindow(create)
    windows[#windows + 1] = create
end

-- The setup window alone shows another language before a reload. Without `language` the one the other
-- windows were built in comes back.
function UI.common.previewLanguage(language)
    F.Locale.preview(language)
    UI.tipCache = nil
    if UI.theme and UI.theme.warcraft then
        -- The Warcraft look sets Ukrainian in other letters.
        UI.theme.applyPreferences()
    end
end

-- The language chosen for after the reload, nil when it is the one these windows were built in.
local function nextLanguage()
    local saved = F.db.settings.language
    return (saved == "en" or saved == "uk") and saved ~= F.Locale.current and saved or nil
end

-- The setup window opens in the language chosen last, also while its reload is still to come.
function UI.common.savedLanguage()
    if F.Locale.previewing() then
        UI.common.previewLanguage()
    end
    local chosen = nextLanguage()
    if chosen then
        UI.common.previewLanguage(chosen)
    end
    return F.Locale.current
end

-- The setup window closed: `picked`, the language chosen in it, is saved. Returns it when the other
-- windows need a reload to follow.
function UI.common.settleLanguage(picked)
    if picked then
        F.db.settings.language = picked
    end
    if F.Locale.previewing() then
        UI.common.previewLanguage()
        if UI.syncAppearance then
            UI.syncAppearance()
        end
        UI.refresh()
    end
    return picked ~= F.Locale.current and picked or nil
end

-- `language`: a language that waits for the reload too, and the one to ask in.
function UI.common.askReload(language)
    local L = F.Locale.text
    if language then
        UI.common.previewLanguage(language)
    end
    local look = UI.common.interfaceStyle() ~= UI.loadedInterface
    local note = not language and "The new look is saved. It applies to every Forever Flip window after a reload."
        or look and "The new look and the language are saved. They apply to every Forever Flip window after a reload."
        or "The language is saved. It applies to every Forever Flip window after a reload."
    local asked = ReloadUI
        and UI.common.ask("FOREVERFLIP_INTERFACE", {
            title = L("Reload the interface?"),
            note = L(note),
            glyph = "monitor",
            accept = "Reload now",
            cancel = "Later",
            onAccept = UI.common.reload,
        })
    if not asked then
        F.Engine.notify(L("Applies after /reload"))
    end
    if language then
        UI.common.previewLanguage()
    end
end

-- The saved interface: Modern, the same window in the Warcraft look (settings.look), or the
-- Classic 3.5 window (settings.classicUI).
function UI.common.interfaceStyle()
    if F.db.settings.classicUI == true then
        return "classic"
    end
    return F.db.settings.look == "warcraft" and "warcraft" or "modern"
end

-- What was chosen and differs from what this session loaded asks for its reload; back at what is
-- loaded, a question still on screen goes. `language` as in askReload.
local function offerReload(language)
    language = language or nextLanguage()
    if language or UI.common.interfaceStyle() ~= UI.loadedInterface then
        UI.common.askReload(language)
    else
        UI.common.unask("FOREVERFLIP_INTERFACE")
    end
end

-- Save the choice immediately, but never interrupt a trade or scan by silently reloading.
function UI.common.setLanguage(language)
    F.db.settings.language = language
    offerReload()
end

function UI.common.setInterface(style, language)
    F.db.settings.classicUI = style == "classic" or nil
    if style ~= "classic" then
        F.db.settings.look = style == "warcraft" and "warcraft" or nil
    end
    offerReload(language)
end

UI.common.CLASSIC_TIP =
    "The earlier window: a Forever Flip tab in the game's own auction house, with the game's frames and colours"

function F.interfaceOptions(parent, button)
    local function sync()
        local now = UI.common.interfaceStyle()
        for name, b in pairs({ modern = UI.modernButton, warcraft = UI.warcraftButton, classic = UI.classicButton }) do
            b:SetEnabled(name ~= now)
            if UI.theme then
                UI.theme.variant(b, name == now and "cell-on" or "cell", true)
            end
        end
    end
    local function selectStyle(style)
        UI.common.setInterface(style)
        sync()
    end
    UI.modernButton = button(parent, "Modern", 72, function()
        selectStyle("modern")
    end)
    UI.warcraftButton = button(parent, "Warcraft", 76, function()
        selectStyle("warcraft")
    end)
    UI.classicButton = button(parent, "Classic 3.5", 88, function()
        selectStyle("classic")
    end)
    UI.warcraftButton:SetPoint("RIGHT", UI.classicButton, "LEFT", -4, 0)
    UI.modernButton:SetPoint("RIGHT", UI.warcraftButton, "LEFT", -4, 0)
    UI.tip(UI.classicButton, nil, UI.common.CLASSIC_TIP)
    UI.tip(
        UI.warcraftButton,
        nil,
        "The Modern window in the stone, bronze and gold of the game's own frames, with the game's fonts"
    )
    sync()
    return sync
end

function F.selectInterface()
    F.selectInterface, F.classicWindow = nil, nil
    if F.db.settings.classicUI ~= true then
        UI.loadedInterface = UI.common.interfaceStyle()
        return
    end
    F.Util.closeCoins = true
    for event, count in pairs(listeners) do
        local list = F.Engine.listeners[event]
        for i = count, 1, -1 do
            table.remove(list, i)
        end
    end
    -- Keep the controller, skin hooks and item tooltip layout. Classic supplies
    -- its own colours, section contents and separators on the shared renderer.
    local keep = {
        pad = true,
        padWindow = true,
        padList = true,
        padBox = true,
        skin = true,
        tipRecorder = true,
        tipTextWidth = true,
        tipBlock = true,
        tipSkew = true,
        learnTipSkew = true,
        TIP_SKEW_MAX = true,
        TIP_WIDTH_MAX = true,
        -- Both interfaces buy from the same selected rule and quote.
        startMaterialRun = true,
        materialRunStep = true,
        materialRunCurrent = true,
        stopMaterialRun = true,
        craftStartRun = true,
        -- The material confirmation window is created by UIShopping and is
        -- shared by Modern and Classic. Keep its entry point when Classic
        -- trims the Modern-only UI functions.
        showMaterialPopup = true,
        refreshMaterialPopup = true,
        closeControl = true,
        -- The shared tooltip hook writes them at the end of either interface's own lines.
        keepLines = true,
        keepState = true,
        readKeep = true,
        writeKeep = true,
        -- Keep the shared item action so Classic detail panes can open the
        -- same shopping rule without sending the player through another tab.
        shopLink = true,
        openShopping = true,
        selectShopping = true,
        revealShoppingRow = true,
        buyShopping = true,
        openItemPicker = true,
        shopSuggest = true,
        shopSuggestChoose = true,
        shopSuggestPick = true,
        shopSuggestKeys = true,
        refreshShoppingActions = true,
        purchaseSummary = true,
        quoteText = true,
        averageCost = true,
        saleLine = true,
        TIP_PAIR_GAP = true,
        TIP_SPACE = true,
        -- The same code serves both windows: these read only shared state and helpers.
        dragBy = true,
        common = true,
        -- The guide is plain text in the shared text window (UI.showText of either interface).
        GUIDE = true,
        guideText = true,
        showGuide = true,
        sentence = true,
        slotName = true, -- the cheapest and dearest hours, as the Modern window names them
        PRESETS = true,
        PRESET_ORDER = true,
        PRESET_LABELS = true,
        presetTip = true,
        loadSettings = true,
        saveSettings = true,
        settingsChanged = true,
        optionSet = true,
        showWhy = true,
        shiftPressed = true,
        exportSettings = true,
        importSettings = true,
        exportScan = true,
        importScan = true,
        resetSettings = true,
        confirmResetSettings = true,
        applyPreset = true,
        currentPreset = true,
        personalProfile = true,
        rememberProfile = true,
        profileSlot = true,
        useMyProfile = true,
        discardChanges = true,
        buyState = true,
        selectDeal = true,
        showDealNotice = true,
        openNoticeDeal = true,
        allRoute = true,
        matchesAll = true,
        dealsForView = true,
        dealExpected = true,
        dealTotals = true,
        dealSaleChance = true,
        sortStep = true,
        dealSaleChanceText = true,
        dealStateText = true,
        dealDetail = true,
        merchantFloor = true,
        medianDetail = true,
        saleChanceSentence = true,
        saleChanceText = true,
        saleChanceEstimateText = true,
        qualityReason = true,
        noReliable = true,
        warNote = true,
        dailyCell = true,
        siteDemandNote = true,
        estimateLimits = true,
        saleChanceLabel = true,
        shopWaitText = true,
        expectedLine = true,
        FALLBACK_TEXT = true,
        STRATEGY_NOTE = true,
        statusTargets = true,
        hasStatusTargets = true,
        checkStatuses = true,
        checkBatch = true,
        captureOrder = true,
        batchRows = true,
        choiceLines = true,
        referenceRows = true,
        neverAuctioned = true,
        craftTooltip = true,
        lowestFor = true,
        craftRoute = true,
        craftRoutes = true,
        chainFor = true,
        chainCache = true,
        CHAIN_KEEP = true,
        referenceFor = true,
        referenceCache = true,
        REFERENCE_KEEP = true,
        STALE_AFTER = true,
        scanDataAt = true,
        staleData = true,
        cancelCapture = true,
        highlightBrowse = true,
        markRows = true,
        markOf = true,
        hideMarks = true,
        simpleScreen = true,
        tooltips = true,
        aimDisenchant = true,
        buyDeal = true,
        captureKey = true,
        compactMoney = true,
        disenchantLow = true,
        duration = true,
        exitWhy = true,
        fitText = true,
        hoverOnly = true,
        BUTTON_HEIGHT = true,
        fitButton = true,
        keepLabelInside = true,
        labelWidth = true,
        mail = true,
        minimapWanted = true,
        noDisenchantText = true,
        onCapturedKey = true,
        openOptions = true,
        optionChecked = true,
        order = true,
        perDay = true,
        scanStep = true,
        estimateSource = true,
        fightStep = true,
        fightPaused = true,
        fightElsewhere = true,
        fightClick = true,
        fightCancelClick = true,
        FIGHT_PAUSE = true,
        perDayText = true,
        placeTab = true,
        quoteWhy = true,
        rateSource = true,
        refreshKeys = true,
        refreshDeferred = true,
        preparing = true,
        PREPARE_MS = true,
        PREPARE_OPEN_MS = true,
        PREPARE_WAIT = true,
        preparePage = true,
        prepare = true,
        prepareRedraw = true,
        rivalLine = true,
        routeLabel = true,
        routeLines = true,
        bestLines = true,
        bestTooltip = true,
        refreshPostAll = true,
        saleEvidenceLine = true,
        sampleLine = true,
        sellStock = true,
        setBinding = true,
        sniperSummary = true,
        tabFirst = true,
        tabSlot = true,
        textWidth = true,
        tipPair = true,
        updateDisenchantButton = true,
        verdictReason = true,
        warningLines = true,
        noMedianText = true,
        chainSummary = true,
        lotHistory = true,
        lotRow = true,
        lotKind = true,
        postTimeText = true,
        confirmAdvisorDelete = true,
        advisorRightClick = true,
        advisorHint = true,
    }
    for k in pairs(UI) do
        if not keep[k] then
            UI[k] = nil
        end
    end
    UI.classic, UI.loadedInterface = true, "classic"
    function UI.tipShow(tip)
        tip:Show()
    end
    for _, create in ipairs(windows) do
        create()
    end
    F.Engine.listen("dealNotice", UI.showDealNotice)
end
