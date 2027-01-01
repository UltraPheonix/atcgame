class_name SmallPlane
extends RefCounted
## One plane at the small airport. Where it really is (p, alt) only the window knows; the Tower computer knows what its pilot has said (said).

var cs := ""                       ## N52K, HBL204
var type := "C172"
var name := "Cessna"               ## how one speaks of it: "follow the Cessna"
var turboprop := false
var ifr := false                   ## flies by instruments: comes from Bay Center and leaves to it, needs a clearance and a release
var on_board := 2
var arriving := true
var place := "Bay City"            ## where it comes from or goes to
var due := 0.0                     ## planned landing or take-off, s of the day
var phase := &"away"               ## away inbound outside join downwind base final roll vacated taxi_in parked taxi_out holding lineup takeoff climb gone
var p := Vector2.ZERO              ## metres, east and south of the middle of the runway
var alt := 0.0                     ## metres
var v := 0.0                       ## m/s
var dir := Vector2.LEFT
var path: Array = []               ## [[Vector2, what happens there], ..]
var rwy := "27"                    ## the runway it was told to use
var said := {"p": Vector2.ZERO, "what": "", "at": -1.0}      ## what its pilot said last
var want := ""                     ## what it waits for: "" or a key of SmallField.WANTS
var want_at := 0.0
var again_at := 0.0                ## then it asks once more
var expect_at := -1.0              ## by then it should have said something
var calling := false               ## wants to say something and waits until the frequency is free
var cleared := false               ## to land, or for take-off
var number := 0
var long_way := false              ## flies on until somebody calls its turn
var orbit := 0.0                   ## s still to circle
var wait_until := 0.0
var stand := ""
var exit := ""
var squawk := ""
var clearance := false             ## has its instrument clearance
var released := 0.0                ## Bay Center lets it go until then
var deaf := false                  ## its radio has failed: it sees the light gun only
var trouble := ""                  ## what goes wrong with it today: mute engine ill tyre; with a "!" behind it has begun
var sink := 0.0                    ## m it loses in a second while its engine gives up
var told := ""                     ## the last order, for the strip
var around := 0                    ## how often it had to go around
var stays := true                  ## shown in the plan of the day before it calls
var gone_at := 0.0                 ## when it left the runway, for the one behind it
