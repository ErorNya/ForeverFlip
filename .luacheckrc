-- luacheck reads the addon's Lua without running it, in `devflow check` and in CI: a misspelt or new
-- game name, a value that is never used and a few error-prone forms. StyLua owns the layout.
std = "lua51"
max_line_length = false
self = false
exclude_files = { "ForeverFlip/Libs/**" }
ignore = {
    "4..", -- a name used again in an inner scope
}

-- What the addon writes: its own globals and the game's tables it registers in.
globals = {
    "ForeverFlip", "ForeverFlipData", "ForeverFlipRaw", "ForeverFlipAPI", "ForeverFlip_OnCompartmentClick",
    "ForeverFlip_OnCompartmentEnter", "ForeverFlip_OnCompartmentLeave", "SLASH_FOREVERFLIP1",
    "SLASH_FOREVERFLIP2", "SlashCmdList", "StaticPopupDialogs",
}

-- The game's and other addons' names the addon reads. Look a new one up for both clients before adding it.
read_globals = {
    -- Farm: loot, the way and the maps
    "C_FriendList", "C_Minimap", "C_TaxiMap", "GetInstanceInfo", "GetLootSourceInfo", "GetPlayerFacing", "GetUnitSpeed",
    "IsFishingLoot", "IsInInstance", "IsIndoors", "Menu", "UnitIsAFK", "UnitOnTaxi", "WorldMapFrame",
    "ATTACHMENTS_MAX_RECEIVE", "ATTACHMENTS_MAX_SEND", "AUCTIONATOR_PRICE_DATABASE",
    "AUCTIONATOR_SHOPPING_LISTS", "AddonCompartmentFrame", "Ambiguate", "AuctionHouseFrame", "Auctionator",
    "AutoLootMailItem", "AuxForeverAPI", "BANK_CONTAINER", "BackdropTemplateMixin", "BreakUpLargeNumbers",
    "BugGrabber", "BuyMerchantItem", "BuybackItem", "C_AddOnProfiler", "C_AddOns", "C_AuctionHouse",
    "C_CVar", "C_ChatInfo", "C_Container", "C_CraftingOrders", "C_CurrencyInfo", "C_DurationUtil", "C_EncodingUtil",
    "C_GameRules", "C_Intl", "C_Item", "C_Map", "C_MapExplorationInfo", "C_MerchantFrame", "C_PlayerInfo", "C_QuestLog",
    "C_RestrictedActions",
    "C_Spell", "C_SpellBook", "C_SuperTrack", "C_Texture", "C_Timer", "C_TooltipInfo", "C_TradeSkillUI",
    "CanAffordMerchantItem", "CanMerchantRepair", "ChatEdit_GetActiveWindow", "ChatEdit_InsertLink",
    "ChatFontNormal", "ChatFrame1", "ChatFrameUtil", "ChatFrame_AddMessageEventFilter", "ClearCursor",
    "ClearOverrideBindings", "ClickSendMailItemButton", "CloseMerchant", "CommunitiesFrame", "Constants",
    "ContainerFrameItemButton_OnClick", "CreateAtlasMarkup", "CreateColor", "CreateFont", "CreateFrame", "CreateVector2D",
    "CursorHasItem",
    "DEFAULT_CHAT_FRAME", "DressUpFrame", "ERR_CHAT_PLAYER_NOT_FOUND_S", "ERR_INV_FULL",
    "ERR_ITEM_MAX_COUNT", "ERR_VENDOR_NOT_INTERESTED", "EllesmereUI", "ElvUI", "Enum", "EventRegistry",
    "FCF_GetNextOpenChatWindowIndex", "FCF_OpenNewWindow", "FCF_SelectDockFrame", "FCF_SetWindowName",
    "FlashClientIcon", "ForeverFlipShared", "GameFontHighlight", "GameFontHighlightLarge",
    "GameFontHighlightSmall", "GameFontNormal", "GameFontNormalSmall", "GameLimitedMode_IsActive",
    "GameTooltip", "GamepadMode", "GetAddOnInfo", "GetAddOnMemoryUsage", "GetAddOnMetadata",
    "GetAutoCompleteRealms", "GetBindingKey", "GetBuildInfo", "GetBuybackItemInfo", "GetBuybackItemLink",
    "GetCVar", "GetCVarBool", "GetChannelList", "GetChannelName", "GetChatWindowInfo", "MenuUtil", "GetCurrentBindingSet",
    "GetCurrentKeyBoardFocus", "GetCurrentRegionName", "GetCursorInfo", "GetCursorPosition", "GetFramerate",
    "GetInboxHeaderInfo", "GetInboxInvoiceInfo", "GetInboxItem", "GetInboxItemLink", "GetInboxNumItems",
    "GetItemCount", "GetItemInfo", "GetLocale", "GetLootSlotInfo", "GetLootSlotLink",
    "GetMerchantFilter", "GetMerchantItemID", "GetMerchantItemInfo", "LE_LOOT_FILTER_ALL", "LE_LOOT_FILTER_CLASS",
    "GetMerchantItemLink", "GetMerchantItemMaxStack", "GetMerchantNumItems", "GetMinimapZoneText",
    "GetMoney", "GetMouseButtonClicked", "GetNormalizedRealmName", "GetNumAddOns", "GetNumBuybackItems",
    "GetNumGroupMembers", "GetNumLootItems", "GetNumTrainerServices", "GetPhysicalScreenSize",
    "GetProfessionInfo", "GetProfessions", "GetRealZoneText", "GetRealmName", "GetRepairAllCost",
    "GetSpellInfo", "GetSpellTexture", "GetSubZoneText", "GetTime", "GetTrainerServiceCost",
    "GetTrainerServiceInfo", "GetTrainerServiceItemLink", "GetTrainerServiceSkillReq", "GetZoneText",
    "HandleModifiedItemClick", "HasSendMailItem", "HideRepairCursor", "ITEM_ACCOUNTBOUND",
    "ITEM_BNETACCOUNTBOUND", "ITEM_QUALITY_COLORS", "ITEM_SOULBOUND", "ITEM_UNIQUE", "InCombatLockdown",
    "InRepairMode", "InboxFrame", "InputUtil", "IsAddOnLoaded", "IsAltKeyDown", "IsControlKeyDown",
    "IsInGroup", "IsInGuild", "IsInRaid", "IsModifiedClick", "IsModifierKeyDown",
    "IsMouseButtonDown", "IsPlayerSpell",
    "IsShiftKeyDown", "IsSpellKnown", "IsTradeskillTrainer", "ItemLocation", "ItemRefTooltip",
    "JoinChannelByName", "JoinTemporaryChannel", "LOCKED", "LeaveChannelByName", "LibStub",
    "MERCHANT_ITEMS_PER_PAGE", "MacroFrameText", "MailFrame", "MerchantFrame",
    "MerchantFrame_CloseStackSplitFrame", "MerchantMoneyInset", "MerchantRepairItemButton_OnClick",
    "Minimap", "NUM_BAG_SLOTS", "NUM_BANKBAGSLOTS", "NUM_CHAT_WINDOWS", "OKAY", "OpenMailFrame",
    "PanelTemplates_DeselectTab", "PanelTemplates_SelectTab", "PanelTemplates_TabResize", "PlaySound",
    "ProfessionsBookFrame", "ProfessionsFrame", "RegionalUniqueNamesEnabled", "ReloadUI",
    "RemoveChatWindowChannel", "RepairAllItems", "SELECTED_CHAT_FRAME", "SMART_NAV_INPUT_DIRECTION",
    "SOUNDKIT", "SPELL_FAILED_CANT_BE_DISENCHANTED", "SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL",
    "SaveBindings", "SendMailFrame", "SetBinding", "SetChatWindowName", "SetOverrideBindingClick",
    "Settings", "SmartNavigation_AddJumpNavigationOverride", "StackSplitFrame", "StaticPopup_Hide",
    "StaticPopup_Show", "StaticPopup_Visible", "TakeInboxMoney", "TooltipDataProcessor", "UIParent",
    "UISpecialFrames", "UNKNOWN", "UNKNOWNOBJECT", "UnitCastingInfo", "UnitClass", "UnitExists",
    "UnitFactionGroup", "UnitGUID", "UnitLevel", "UnitName", "UpdateAddOnMemoryUsage", "date",
    "debugprofilestop", "debugstack", "canaccesstable", "hooksecurefunc", "issecretvalue", "issecurevariable", "time",
    table = { fields = { "create", "freeze" } }, -- the game adds them
}

-- Forms that are meant where they stand, and only there.
-- The Classic tab clears the display mode of the game's auction house when the player opens it.
files["ForeverFlip/Classic/ClassicTab.lua"] = { ignore = { "122/AuctionHouseFrame" } }
-- A won bid is written into the one lot that matches it.
files["ForeverFlip/Core/Data.lua"] = { ignore = { "331/match" } }
-- M.missed starts its list at the first check a deal does not pass.
files["ForeverFlip/Modules/Market.lua"] = { ignore = { "321/out" } }
-- `key, m, min, n, days = nil` drops a whole record that did not parse.
files["ForeverFlip/Modules/Share.lua"] = { ignore = { "532" } }
-- `not a.usable == not b.usable` compares two flags as booleans.
files["ForeverFlip/UI/UIHouseBuy.lua"] = { ignore = { "582" } }
