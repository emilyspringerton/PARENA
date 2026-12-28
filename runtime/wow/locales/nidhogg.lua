-- runtime/wow/locales/nidhogg.lua -- Nidhogg's catalogue. Data, not code; enUS fallback. Whole words and no colours: these lines are also read aloud.
local _, ns = ...
local enUS = {
    HELP = "Nidhogg commands. Slash junk: the button, and what it would drop. Slash junk hide and slash junk show: the button.",
    MISSING = "%s: RefluxCore's collection/nidhogg module is missing, so there is no button.",
    BUTTON_NONE = "No junk", BUTTON_DROP = "Drop junk: %d", BUTTON_SELL = "Sell junk: %d", BINDING = "Nidhogg: drop junk",
    TIP_HEAD = "Junk", TIP_NEXT = "Next to go: %s, %d", TIP_LOSE = "A vendor would give %s for all of it", TIP_WORTH = "All of it brings %s", TIP_KEPT = "Grey weapons kept: %d.", TIP_MOVE = "Drag to move",
    DROPPED = "%s: dropped %s. %d left.", DROPPED_LAST = "%s: dropped %s. No junk left.", NONE = "%s: no junk in your bags.", NONE_SELL = "%s: no junk to sell.",
    SOLD = "%s: sold %d for %s.", STATUS = "%s: %d stacks of junk, worth %s to a vendor. Press the button once for each.",
    HANDS_FULL = "%s: you are holding something. Put it down first.", NOT_THAT = "%s: that was not %s any more, so I put it back.", REFUSED = "%s: the game would not let me drop %s. Press the button itself, or a key set to it.",
    HIDDEN = "%s: the button is hidden. Slash junk show brings it back.",
    GOLD = "%d gold", SILVER = "%d silver", COPPER = "%d copper",
}
ns.catalogue = { enUS = enUS }
