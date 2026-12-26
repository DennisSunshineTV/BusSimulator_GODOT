class_name TestCase
extends Node
## Basisklasse für Tests. Jede Methode mit dem Präfix [code]test_[/code] ist ein Test
## und darf [code]await[/code] verwenden.

var failures: PackedStringArray = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_equal(actual: Variant, expected: Variant, message: String) -> void:
	var equal: bool = typeof(actual) == typeof(expected) and actual == expected
	check(
		equal,
		"%s: erwartet %s, erhalten %s" % [message, expected, actual]
	)


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(
		absf(actual - expected) <= tolerance,
		"%s: erwartet %f ± %f, erhalten %f" % [message, expected, tolerance, actual]
	)


## Wartet, bis [param condition] erfüllt ist; schlägt nach [param seconds] fehl.
func check_eventually(condition: Callable, seconds: float, message: String) -> void:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			check(false, "%s: Zeitüberschreitung nach %.1f s" % [message, seconds])
			return
		await get_tree().process_frame
	check(true, message)


## Der Anteil dieses Testlaufs ([code]--share=2/8[/code]) an einer langen Liste.
static func own_share(all: Array) -> Array:
	var share: PackedStringArray = LaunchOptions.current().share.split("/")
	if share.size() < 2:
		return all
	var number: int = share[0].to_int()
	var count: int = share[1].to_int()
	@warning_ignore("integer_division")
	return all.slice(all.size() * (number - 1) / count, all.size() * number / count)
