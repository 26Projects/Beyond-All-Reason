S.nativeWidgets = {
	gui_spectator_hud = "Spectator HUD",
	gui_ecostats = "Ecostats",
	gui_chat = "Chat",
	gui_top_bar = "Top Bar",
	gui_converter_usage = "Converter Usage", gui_rejoinprogress = "Rejoin progress", gui_vote_interface = "Vote interface",
	gui_advplayerslist = "AdvPlayersList", gui_advplayerslist_gameinfo = "AdvPlayersList Game Info",
	gui_advplayerslist_unittotals = "AdvPlayersList Unit Totals", gui_advplayerslist_music_new = "AdvPlayersList Music Player New",
	camera_player_tv = "Player-TV", gui_clearmapmarks = "Clearmapmarks button", gui_info = "Info",
	gui_buildmenu = "Build menu", gui_gridmenu = "Grid menu", gui_ordermenu = "Order menu", gui_scouter = "Scouter",
}
S.componentOrder = { "core", "events", "vote", "teamArmy", "clock", "totals", "music", "rejoin", "camera", "clear", "info", "chat", "indicators", "player", "replay" }
if Spring.IsReplay() then
	S.nativeWidgets.gui_replaybuttons = "Replay buttons"
end
S.headerComponents = { clock = true, totals = true, camera = true, indicators = true, clear = true }
S.componentAPIs = { vote = "scouterVote", teamArmy = "scouterTeamArmy", core = "spectatorHUD", clock = "displayinfo", totals = "unittotals", music = "music", rejoin = "rejoin", camera = "playertv", clear = "clearmapmarks", info = "info", chat = "chat", indicators = "scouterIndicators", player = "scouterPlayer" }
S.preferences = { vertical = false, x = 0, y = 0.3 }

