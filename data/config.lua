return {
    -- ACE groups that count as EMS
    ambulanceGroups = {
        "group.saems",
        "group.saemsc",
        "group.saemshc",
        "group.management",
    },

    -- command to toggle duty from anywhere
    dutyCommand = "emsduty",

    -- ACE groups allowed to use /revive
    reviveCommandGroups = { "group.admin" },

    -- seconds between ACE group re-checks
    permissionRefreshInterval = 30
}
