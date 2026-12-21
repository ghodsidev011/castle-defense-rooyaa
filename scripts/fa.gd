class_name Fa
extends RefCounted
## Helpers for Persian text: Persian digits and number formatting.

const DIGITS := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]


## Convert every ASCII digit in [param value] to a Persian digit.
static func num(value: Variant) -> String:
	var s := str(value)
	var out := ""
	for i in s.length():
		var ch := s[i]
		var code := ch.unicode_at(0)
		if code >= 48 and code <= 57:
			out += DIGITS[code - 48]
		elif ch == ".":
			out += "٫"
		else:
			out += ch
	return out


## Format a decimal number with at most [param decimals] digits after the point.
static func dec(value: float, decimals: int = 2) -> String:
	var s := String.num(value, decimals)
	if s.find(".") >= 0:
		s = s.rstrip("0").rstrip(".")
	return num(s)


## Convert a whole number to a Persian-digit string with thousands separators.
static func money(value: int) -> String:
	var s := str(absi(value))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "٬" + out
	if value < 0:
		out = "-" + out
	return num(out)
