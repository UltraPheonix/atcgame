class_name Firm
extends Node
## Your company, from the small tower to the big one: one account, one set of people, one file. Everything that belongs to the money lives in career/company.gd; this node carries it into the towers
## and back: who sits at which desk, what every plane brings, the evening with the wages, the bed, the move to the next tower.

static var it: Firm

## Somebody lies down on a bed: a company sleeps until the next morning, a free game only until the hour it chooses.
static func bed() -> void: Bus.toast.emit("You are not tired yet.", "info")
