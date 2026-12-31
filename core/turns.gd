extends RefCounted
## Some thirty pages stand in the tower, and each of them thinks and draws a few times a second. When many of them come in the same picture, that picture is late and the game stumbles.
## So they share one small allowance for each picture: who does not fit in comes in the next one. The longer a page has waited, the more room it gets; the one somebody works on always comes.
##   if not Turns.may(_cost, waited): waited += d; return

const SHARE := 1500                      ## µs for all pages together in one picture (60 pictures a second leave 16 700 for everything)
static var on := DisplayServer.get_name() != "headless"      ## tests count pictures: there everybody comes at his own time
static var refused := 0                  ## how often somebody had to wait (tests/turns_test.gd)
static var _picture := -1
static var _spent := 0.0
static var _longest := 0.0               ## how long the one who waits longest had waited in the last picture, and so far in this one
static var _now := 0.0

## waited: s it has been turned away. INF = it has to come now
static func may(cost: float, waited := 0.0) -> bool:
	if not on: return true
	var n := Engine.get_process_frames(); if n != _picture: _picture = n; _spent = 0.0; _longest = _now; _now = 0.0
	var late := _longest > 0.1 and waited < _longest * 0.5      # first those who have waited, else the first ones in the tree would always win
	if late or _spent > 0.0 and _spent + cost > SHARE * (1.0 + 2.0 * waited): refused += 1; _now = maxf(_now, waited); return false
	_spent += cost; return true
