extends Node
## Global signal bus. Emit from the owner, listen anywhere.

signal selection_changed(ac)                    ## Aircraft or null
signal aircraft_added(ac)
signal aircraft_removed(ac)
signal phase_changed(ac, old_phase, new_phase)
signal request_raised(ac)                       ## ac.request became non-empty
signal request_cleared(ac)
signal controller_changed(ac, old_pos, new_pos) ## StringName positions
signal command_executed(ac, cmd)                ## after the pilot acts on it
signal command_rejected(ac, cmd, reason)
signal radio_message(msg)                       ## Dictionary, see DESIGN.md
signal transmission_started(msg)
signal transmission_ended(msg)
signal weather_changed(wx)                      ## Weather object
signal atis_changed(letter, text)
signal runway_config_changed(cfg)
signal lighting_changed(state)
signal alert_raised(alert)                      ## Dictionary {id, level, kind, text, ac:[...], time}
signal alert_cleared(id)
signal score_event(ev)                          ## Dictionary {points, text, kind, ac, time}
signal emergency_started(ac, kind)
signal crash(ac_a, ac_b, pos)
signal thunder(pos)
signal staffing_changed()
signal active_position_changed(pos)
signal shift_started(cfg)
signal shift_ended(report)
signal game_state_changed(state)
signal settings_changed()
signal toast(text, kind)                        ## short HUD message; kind: info|good|warn|bad
signal ui_sound(name)                           ## click|hover|confirm|error|page|strip
signal player_focus_changed(panel_id)           ## "" when standing freely
signal crew_changed(crew)                       ## the colleagues change shift: {shift "early|late|night", out: [ids], in: [ids], desks: {position: id}}, ids of core/crew.gd STAFF
signal desks_joined(joined)                     ## at night one person works two desks: {position: the desk it is worked from}, {} when everybody is back
signal staff_said(id, text)                     ## a colleague in the tower speaks to the player
signal clock_hour_passed(entry)                 ## one clock hour of the endless airport: {day, h, landed, departed, points, ...} (core/freeplay.gd)
