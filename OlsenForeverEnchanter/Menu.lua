-- The Enchanter tab in the Olsen Forever window.
local ADDON = ...

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddHeader("Disenchant mode")
        page:AddRow("A button on the bag window, once you know Disenchant.")
        page:AddRow("On: what you can't disenchant dims.")
        page:AddRow("Click a bright item to disenchant it.")
        page:AddRow("Ends on a second click, in combat or closing the bags.")
    end,
})
