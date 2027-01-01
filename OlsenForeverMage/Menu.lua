-- The Mage tab in the Olsen Forever window.
local ADDON = ...

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddHeader("Comprehend Scroll")
        page:AddRow("A button on the bag window, right of the bag slots.")
        page:AddRow("Each click deciphers the next scroll you can read.")
    end,
})
