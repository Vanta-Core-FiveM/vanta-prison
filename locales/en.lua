local Translations = {
    error = {
        ["missing_something"] = "It looks like you are missing something...",
        ["not_enough_police"] = "Not enough Police..",
        ["door_open"] = "The door is already open..",
        ["cancelled"] = "Process Canceled..",
        ["didnt_work"] = "It did not work..",
        ["emty_box"] = "The Box Is Empty..",
        ["injail"] = "You're in jail for %{Time} months..",
        ["item_missing"] = "You are missing an Item..",
        ["escaped"] = "You escaped... Get the hell out of here.!",
        ["do_some_work"] = "Do some work for sentence reduction, instant job: %{currentjob} ",
        ["security_activated"] = "Highest security level is active, stay with the cell blocks!"
    },
    success = {
        ["found_phone"] = "You found a phone..",
        ["time_cut"] = "You've worked some time off your sentence.",
        ["free_"] = "You're free! Enjoy it! :)",
        ["timesup"] = "Your time is up! Check yourself out at the visitors center",
    },
    info = {
        ["timeleft"] = "You still have to... %{JAILTIME} months",
        ["lost_job"] = "You're Unemployed",
        ["job_interaction"] = "[E] Electricity Work",
        ["job_interaction_target"] = "Do %{job} Work",
        ["received_property"] = "You got your property back..",
        ["property_left"] = "Not everything fit. The rest is waiting at the front desk.",
        ["seized_property"] = "Your property has been seized, you'll get everything back when your time is up..",
        ["cells_blip"] = "Cells",
        ["freedom_blip"] = "Jail Front Desk",
        ["canteen_blip"] = "Canteen",
        ["work_blip"] = "Prison Work",
        ["target_freedom_option"] = "Check Time",
        ["target_canteen_option"] = "Get Food",
        ["freedom_interaction"] = "[E] Check Time",
        ["canteen_interaction"] = "[E] Canteen",
        ["police_alert_title"] = "New Call",
        ["police_alert_description"] = "Prison Outbreak",
        ["connecting_device"] = "Connecting Device",
        ["working_electricity"] = "Connecting Wires",
        ["system_lockdown"] = "SYSTEM LOCKDOWN",
        ["system_breach"] = "SYSTEM BREACH",
    },
    progress = {
        ["cancel_hint"] = "[X] Cancel",
    },
}

Lang = Lang or Locale:new({
    phrases = Translations,
    warnOnMissing = true
})
