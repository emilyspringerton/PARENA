-- runtime/wow/locales/wowbaby.lua -- Wow Baby's catalogue. Data, not code; enUS fallback. Whole words and no colours: these lines are also read aloud.
local _, ns = ...
local enUS = {
    HELP = "Wow Baby commands. Slash wowbaby sync: the same as pressing the Sync button. Slash wowbaby status: what is kept. Slash wowbaby hide and slash wowbaby show: the button.",
    MISSING = "%s: RefluxCore's collection/wowbaby module is missing, so there is no scanner.",
    BUTTON_SCAN = "Sync: scan", BUTTON_SAVE = "Sync: save", BUTTON_BUSY = "Scanning", BUTTON_PART = "Scanning %d%%",
    TIP = "At the auction house: scan the prices, then press again to save. Anywhere else: save. Drag to move.",
    ASKING = "%s: scanning the auction house. Keep the window open.",
    ASKING_LIST = "%s: scanning the list of items. The full scan is allowed again in %d minutes. Keep the window open.",
    LIST_INSTEAD = "%s: the full scan did not answer. Reading the list of items instead.",
    DONE = "%s: scan done. %d items in %d auctions. Press Sync again to save.",
    DONE_LIST = "%s: scan done. %d items. Press Sync again to save.",
    DROPPED = "%s: I keep the last %d scans, so %d old one is gone from the game's file. What you already put in the database stays there.",
    WAIT = "%s: still scanning. Wait until I say it is done.",
    CLOSED = "%s: the auction house closed before the scan was done. Nothing was kept. Open it and press Sync to try again.",
    NO_ANSWER = "%s: the auction house did not answer. Nothing was kept. Wait a minute and press Sync again.",
    PARTWAY = "%s: the auction house stopped answering partway. Nothing was kept. Wait a minute and press Sync again.",
    EMPTY = "%s: the auction house had nothing for sale that I could read.",
    BROKE = "%s: the scan went wrong and nothing was kept. The error was: %s",
    NO_API = "%s: this game has no auction house that I know how to read.",
    COMBAT = "%s: you are in combat. Press Sync again after the fight.",
    SAVING = "%s: saving. The screen will reload.",
    SAVED = "%s: saved. I am keeping %d scans, the newest from %s.",
    SAVED_NONE = "%s: saved. There are no auction scans yet.",
    STATUS = "%s: %d scans kept, the newest from %s, with %d items.", STATUS_NONE = "%s: no scans yet. Open the auction house and press Sync.",
    STATUS_FRESH = "The newest scan is not saved yet. Press Sync.", STATUS_FULL = "A full scan is allowed now.", STATUS_WAIT = "A full scan is allowed again in %d minutes. Until then I read the list of items.",
    HIDDEN = "%s: the button is hidden. Slash wowbaby show brings it back. Slash wowbaby sync does the same as the button.",
}
local enGB = {}
for k, v in pairs(enUS) do enGB[k] = v end
ns.catalogue = { enUS = enUS, enGB = enGB }
