-- The Snack Bar tab in the Olsen Forever window.
local ADDON, ns = ...

OlsenForever.RegisterModule(ADDON, {
    build = function(page)
        page:AddRow("Icon size"):AddSlider(ns.db, "size", 16, 80, ns.Update)
        page:AddRow("Spacing"):AddSlider(ns.db, "spacing", 0, 40, ns.Update)
        page:AddRow("Vertical"):AddSwitch(ns.db, "vertical", ns.Update)
        page:AddRow("Grow left or up"):AddSwitch(ns.db, "reverse", ns.Update)
        page:AddRow("Sit button at campfires"):AddSwitch(ns.db, "sit", ns.UpdateSit)
        page:AddRow("Stock up at vendors"):AddSwitch(ns.db, "stock", ns.UpdateStock)
    end,
})

SLASH_OLSENFOREVERSNACKBAR1 = "/snackbar"
SlashCmdList.OLSENFOREVERSNACKBAR = function() OlsenForever.Toggle(ADDON) end
