-- Format: turns numbers into short text for the UI.
local Format = {}

-- 75 -> "01:15", 3725 -> "1:02:05"
function Format.time(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local hours = s // 3600
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, (s % 3600) // 60, s % 60)
	end
	return string.format("%02d:%02d", s // 60, s % 60)
end

-- 1234 -> "1,234", 25300 -> "25.3K", 4200000 -> "4.2M"
local SUFFIX = { "", "K", "M", "B", "T", "Qa" }
function Format.number(n: number): string
	n = math.floor(n)
	if n < 10000 then
		local s = tostring(n)
		return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	end
	local i, v = 1, n
	while v >= 1000 and i < #SUFFIX do
		v /= 1000
		i += 1
	end
	if v < 100 then
		return string.format("%.1f%s", math.floor(v * 10) / 10, SUFFIX[i])
	end
	return string.format("%d%s", math.floor(v), SUFFIX[i])
end

return Format
