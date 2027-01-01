class_name RunIcon
extends TextureRect

# The pictures of everything a run can throw at you: relics, items, curses,
# characters, rivals, bosses and boss rules. Each is a little SVG on a 64x64
# square, drawn once and kept. `make` gives one ready to put in a layout, and
# `texture_of` the picture alone, for a button.
#
# To add one, give it an entry in ART under its id in RunState (a boss goes by
# its "icon"). COLORS are the {letters} in the drawings.

const DRAWN_PX := 160

const COLORS := {
	"g": "#ffd75a", "b": "#66ccff", "o": "#ff9452", "r": "#ff5d66", "n": "#6fdc8c", "p": "#e78ae0",
	"v": "#9a7bff", "s": "#c9d0e0", "m": "#7d8499", "k": "#1b1b26", "w": "#f4f4fa", "t": "#b57b50",
	"d": "#6f4730", "c": "#f0c9a0", "i": "#bfe9ff", "u": "#2f6f9f", "e": "#3f8f5a", "f": "#8c2f3c",
}

# A person: a disc, shoulders and a head, then whatever makes them who they are.
const YOU := "<circle cx='32' cy='32' r='29.5' fill='#20384a' stroke='{b}' stroke-width='3'/>"
const RIVAL := "<circle cx='32' cy='32' r='29.5' fill='#43291f' stroke='{o}' stroke-width='3'/>"
const BOSS := "<circle cx='32' cy='32' r='29' fill='#3a1f3d' stroke='{g}' stroke-width='4'/>"
const HEAD := "<circle cx='32' cy='28' r='11.5' fill='{c}'/>"
const EYES := "<circle cx='27.5' cy='28' r='1.9' fill='{k}'/><circle cx='36.500' cy='28' r='1.9' fill='{k}'/>"
const SHOULDERS := "<path d='M13 53C14 43 22 39.500 32 39.500S50 43 51 53C41 61 23 61 13 53z' fill='%s'/>"

const ART := {
	# --- Relics ---
	"quiver": "<g transform='rotate(24 32 32)'><path d='M25 28V10M32 28V7M39 28V10' stroke='{s}' stroke-width='3'/><path d='M25 3l-4 9h8zM32 0l-4 9h8zM39 3l-4 9h8z' fill='{r}'/><rect x='19' y='21' width='26' height='40' rx='7' fill='{t}'/><path d='M19 27h26v6H19zM19 48h26v6H19z' fill='{g}'/></g>",
	"head_start": "<path d='M14 5v55' stroke='{s}' stroke-width='5' stroke-linecap='round'/><path d='M16 8c14-7 22 7 40 0v28c-18 7-26-7-40 0z' fill='{n}'/><path d='M36 13v17M27.500 21.500h17' stroke='{w}' stroke-width='5' stroke-linecap='round'/>",
	"momentum": "<path d='M48 46A21 21 0 1 1 52 27' fill='none' stroke='{b}' stroke-width='7' stroke-linecap='round'/><path d='M60 21L52 38L39 25z' fill='{b}'/><path d='M23 32h18M34 24l8 8-8 8' fill='none' stroke='{g}' stroke-width='5' stroke-linecap='round' stroke-linejoin='round'/>",
	"wraparound": "<rect x='17' y='13' width='30' height='38' rx='5' fill='#2a2a38' stroke='{s}' stroke-width='3'/><path d='M36 32h16' stroke='{b}' stroke-width='6'/><path d='M50 22l12 10-12 10z' fill='{b}'/><path d='M2 32h14' stroke='{b}' stroke-width='6'/><path d='M15 22l12 10-12 10z' fill='{b}'/>",
	"star_seeker": "<path d='M27 5l6.500 15 16 1.500-12 10.500 3.500 16L27 39.500 13 48l3.500-16-12-10.500 16-1.500z' fill='{g}'/><path d='M50 36l3.500 8 8.500 1-6.500 5.500 2 8.500-7.500-4.500-7.500 4.500 2-8.500-6.500-5.500 8.500-1z' fill='{w}'/>",
	"first_strike": "<path d='M8 14l18 18M26 14L8 32M38 34l18 18M56 34L38 52' stroke='{b}' stroke-width='6' stroke-linecap='round'/><path d='M40 2L21 35h11l-7 27 20-34H34z' fill='{g}' stroke='{k}' stroke-width='2' stroke-linejoin='round'/>",
	"lucky_charm": "<path d='M33 34c2 10 5 18 12 26' fill='none' stroke='{e}' stroke-width='5' stroke-linecap='round'/><g fill='{n}'><circle cx='23' cy='14' r='9'/><circle cx='41' cy='14' r='9'/><circle cx='50' cy='23' r='9'/><circle cx='50' cy='39' r='9'/><circle cx='14' cy='23' r='9'/><circle cx='14' cy='39' r='9'/><circle cx='23' cy='47' r='9'/><circle cx='41' cy='47' r='9'/><path d='M32 31L15 14h34zM32 31L15 47h34zM32 31L9 21v20zM32 31L55 21v20z'/></g><path d='M32 31L20 19M32 31l12-12M32 31L20 43M32 31l12 12' stroke='{e}' stroke-width='2.500'/>",
	"anchor": "<circle cx='32' cy='11' r='6' fill='none' stroke='{s}' stroke-width='5'/><path d='M32 17v40M20 25h24' stroke='{s}' stroke-width='6' stroke-linecap='round'/><path d='M10 38c1 13 10 20 22 20s21-7 22-20' fill='none' stroke='{s}' stroke-width='6'/><path d='M3 43l8-13 8 12zM61 43l-8-13-8 12z' fill='{s}'/>",
	"purse": "<path d='M22 17L16 4l9 4 7-4 7 4 9-4-6 13z' fill='{t}'/><path d='M22 19h20c10 9 16 18 16 28 0 9-7 13-26 13S6 56 6 47c0-10 6-19 16-28z' fill='{t}'/><path d='M20 18.500h24' stroke='{g}' stroke-width='5' stroke-linecap='round'/><circle cx='32' cy='40' r='11' fill='{g}'/><path d='M32 34v12M26 40h12' stroke='{d}' stroke-width='4' stroke-linecap='round'/>",
	"haggler": "<path d='M5 9L32 5l27 27-27 27L5 33z' fill='{n}' stroke='{n}' stroke-width='4' stroke-linejoin='round'/><circle cx='17' cy='18' r='5' fill='{k}'/><path d='M27 42l14-14' stroke='{k}' stroke-width='6' stroke-linecap='round'/>",
	"bandage": "<g transform='rotate(-42 32 32)'><rect x='2' y='20' width='60' height='24' rx='12' fill='{c}'/><rect x='21' y='20' width='22' height='24' fill='#d9a878'/><g fill='{w}'><circle cx='27' cy='27' r='2'/><circle cx='37' cy='27' r='2'/><circle cx='32' cy='32' r='2'/><circle cx='27' cy='37' r='2'/><circle cx='37' cy='37' r='2'/></g></g><path d='M50 50c-5-5-10-1-7 4l7 7 7-7c3-5-2-9-7-4z' fill='{r}'/>",
	"thick_skin": "<path d='M32 3l25 8v19c0 16-10 26-25 32C17 56 7 46 7 30V11z' fill='{m}'/><path d='M32 9l19 6v15c0 12-7 20-19 26C20 50 13 42 13 30V15z' fill='{s}'/><path d='M32 24c-6-7-15-1-10 7l10 12 10-12c5-8-4-14-10-7z' fill='{r}'/>",
	"tinkerer": "<g fill='{g}'><circle cx='40' cy='40' r='15'/><path d='M36 20h8v40h-8zM20 36h40v8H20zM51.300 23l5.700 5.700L28.700 57 23 51.300zM57 51.300L51.300 57 23 28.700l5.700-5.700z'/></g><circle cx='40' cy='40' r='6' fill='{k}'/><path d='M8 6l7 7-5 5-7-7c-3 9 4 17 12 14l17 17 6-6-17-17C24 11 17 3 8 6z' fill='{s}' stroke='{k}' stroke-width='2'/>",
	"grudge": "<path d='M32 6c16 0 26 11 26 26S47 59 32 59 6 47 6 32 16 6 32 6z' fill='{r}'/><path d='M13 21l15 9M51 21l-15 9' stroke='{k}' stroke-width='6' stroke-linecap='round'/><circle cx='22' cy='34' r='4' fill='{w}'/><circle cx='42' cy='34' r='4' fill='{w}'/><path d='M20 49c7-7 17-7 24 0' fill='none' stroke='{k}' stroke-width='5' stroke-linecap='round'/>",
	"whetstone": "<path d='M5 46l9-10h46l-7 10z' fill='{s}'/><path d='M5 46h48v13H5z' fill='{m}'/><path d='M60 36v12l-7 11V46z' fill='#5c6275'/><path d='M14 33L46 6l8 2-1 8-27 20z' fill='{i}'/><path d='M14 33L46 6l3 6-29 24z' fill='{w}'/><path d='M11 12v12M5 18h12M22 5v7M18.500 8.500h7' stroke='{g}' stroke-width='3.500' stroke-linecap='round'/>",
	"compass": "<circle cx='32' cy='35' r='25' fill='#24303c' stroke='{g}' stroke-width='6'/><rect x='27' y='1' width='10' height='9' rx='3' fill='{g}'/><path d='M46 21L37 40l-10-10z' fill='{r}'/><path d='M18 49l9-19 10 10z' fill='{w}'/><circle cx='32' cy='35' r='3' fill='{k}'/>",
	"second_wind": "<g fill='none' stroke-width='6' stroke-linecap='round'><path d='M4 23h34c12 0 11-17 1-16-5 0-7 4-6 7' stroke='{i}'/><path d='M4 35h47c14 0 12 20 0 18-5-1-7-5-5-8' stroke='{b}'/><path d='M12 47h17c10 0 8 13 0 12' stroke='{i}'/></g>",
	"piggy_bank": "<path d='M14 48h9v12h-9zM40 48h9v12h-9z' fill='#c96a9c'/><ellipse cx='32' cy='37' rx='25' ry='18' fill='{p}'/><path d='M40 22l12-9 1 16z' fill='#c96a9c'/><rect x='52' y='32' width='10' height='13' rx='4' fill='#c96a9c'/><circle cx='47' cy='33' r='2.600' fill='{k}'/><path d='M22 23h14' stroke='{k}' stroke-width='4' stroke-linecap='round'/><circle cx='29' cy='10' r='8' fill='{g}'/><path d='M8 33c-6 0-7-6-3-8' fill='none' stroke='#c96a9c' stroke-width='3' stroke-linecap='round'/>",
	"phoenix": "<path d='M52 3C28 6 10 24 13 48c12 4 25-1 32-12l-8 1 13-10-8 0C49 21 54 13 52 3z' fill='{o}'/><path d='M49 7C32 12 20 26 18 44c10 0 18-4 23-11l-9 1 13-11-8-1c6-4 10-9 12-15z' fill='{g}'/><path d='M44 14C28 26 17 42 9 60' fill='none' stroke='{r}' stroke-width='4' stroke-linecap='round'/>",
	"star_map": "<path d='M4 12l18-6 20 6 18-6v46l-18 6-20-6-18 6z' fill='#24405a' stroke='{s}' stroke-width='3' stroke-linejoin='round'/><path d='M22 6v46M42 12v46' stroke='{s}' stroke-width='2'/><path d='M13 42l12-16 14 8 12-16' fill='none' stroke='{i}' stroke-width='2.500' stroke-dasharray='4 3'/><path d='M39 24l3 7 7.500.800-5.500 5 1.500 7.500-6.500-4-6.500 4 1.500-7.500-5.500-5 7.500-.800z' fill='{g}'/><circle cx='13' cy='42' r='4' fill='{g}'/><circle cx='51' cy='18' r='4' fill='{g}'/>",
	"stubborn": "<path d='M15 58V38l-5-8 8-8 4 5V12h7v12h3V9h7v15h3V12h7v14h3V17h7v23c0 9-4 13-9 18z' fill='{c}' stroke='{d}' stroke-width='2.500' stroke-linejoin='round'/><path d='M15 50h37v9H15z' fill='{r}'/><path d='M22 27v9h7M32 24v9M42 24v9' fill='none' stroke='{d}' stroke-width='2.500'/>",
	"trophy": "<path d='M16 12H5c0 12 5 18 14 19M48 12h11c0 12-5 18-14 19' fill='none' stroke='{g}' stroke-width='5'/><path d='M15 5h34c0 20-5 32-17 32S15 25 15 5z' fill='{g}'/><path d='M28 36h8v11h-8z' fill='#c99a2a'/><path d='M18 47h28v11H18z' fill='{t}'/><path d='M32 25c-4-5-10-1-7 4l7 7 7-7c3-5-3-9-7-4z' fill='{r}' transform='translate(0 -6)'/>",
	"bedroll": "<path d='M18 17h36c6 0 8 6 8 15s-2 15-8 15H18z' fill='{u}'/><path d='M28 17h8v30h-8zM46 17h7v30h-7z' fill='{t}'/><circle cx='18' cy='32' r='15' fill='{b}'/><path d='M18 32c0-4 6-4 6 1 0 7-12 7-12-1 0-10 15-10 17 0' fill='none' stroke='{u}' stroke-width='3.500' stroke-linecap='round'/><path d='M6 54h52' stroke='{e}' stroke-width='5' stroke-linecap='round'/>",
	# --- Items ---
	"eraser": "<g transform='rotate(-35 32 32)'><rect x='4' y='20' width='56' height='25' rx='6' fill='{p}'/><path d='M27 20h27a6 6 0 0 1 6 6v13a6 6 0 0 1-6 6H27z' fill='{b}'/><rect x='24' y='20' width='6' height='25' fill='{w}'/></g><path d='M8 59h26' stroke='{m}' stroke-width='4' stroke-linecap='round'/>",
	"double_move": "<path d='M6 8l28 28M34 8L6 36' stroke='{u}' stroke-width='9' stroke-linecap='round'/><path d='M29 28l28 28M57 28L29 56' stroke='{b}' stroke-width='9' stroke-linecap='round'/>",
	"rotate": "<rect x='21' y='21' width='22' height='22' rx='3' fill='{s}' transform='rotate(18 32 32)'/><path d='M10 40A24 24 0 0 1 44 11' fill='none' stroke='{n}' stroke-width='6' stroke-linecap='round'/><path d='M40 2l16 13-18 6z' fill='{n}'/><path d='M54 24A24 24 0 0 1 20 53' fill='none' stroke='{n}' stroke-width='6' stroke-linecap='round'/><path d='M24 62L8 49l18-6z' fill='{n}'/>",
	"convert": "<circle cx='17' cy='18' r='12' fill='none' stroke='{o}' stroke-width='7'/><path d='M35 35l20 20M55 35L35 55' stroke='{b}' stroke-width='8' stroke-linecap='round'/><path d='M37 12c11 0 16 4 16 11' fill='none' stroke='{g}' stroke-width='5' stroke-linecap='round'/><path d='M44 21h18l-9 11z' fill='{g}'/>",
	"pin": "<path d='M31 36L10 58' stroke='{s}' stroke-width='5' stroke-linecap='round'/><path d='M36 4l24 24-7 3-9-1-9 9 1 9-5 4L12 33l4-5 9 1 9-9-1-9z' fill='{r}'/><path d='M39 12l13 13' stroke='{w}' stroke-width='4' stroke-linecap='round'/>",
	"swap": "<path d='M6 21h36' stroke='{b}' stroke-width='9' stroke-linecap='round'/><path d='M38 5l22 16-22 16z' fill='{b}'/><path d='M22 45h36' stroke='{o}' stroke-width='9' stroke-linecap='round'/><path d='M26 29L4 45l22 16z' fill='{o}'/>",
	"nudge": "<g fill='#4a4a5e'><rect x='3' y='4' width='16' height='16' rx='3'/><rect x='24' y='4' width='16' height='16' rx='3'/><rect x='45' y='4' width='16' height='16' rx='3'/><rect x='3' y='44' width='16' height='16' rx='3'/><rect x='24' y='44' width='16' height='16' rx='3'/><rect x='45' y='44' width='16' height='16' rx='3'/></g><path d='M4 32h42' stroke='{g}' stroke-width='9' stroke-linecap='round'/><path d='M42 19l20 13-20 13z' fill='{g}'/>",
	# --- Curses ---
	"crooked": "<path d='M7 57l15-9-4-14 18-2-3-15 21-10' fill='none' stroke='{r}' stroke-width='7' stroke-linecap='round' stroke-linejoin='round'/><circle cx='7' cy='57' r='6' fill='{s}'/><circle cx='55' cy='7' r='6' fill='{s}'/>",
	"rival_edge": "<path d='M57 4L52 26 28 46l-9-9L38 12z' fill='{s}'/><path d='M57 4L24 42l-5-5L38 12z' fill='{w}'/><path d='M12 32l20 20' stroke='{o}' stroke-width='7' stroke-linecap='round'/><path d='M19 45L7 57' stroke='{f}' stroke-width='8' stroke-linecap='round'/>",
	"short_quiver": "<path d='M6 58l18-18M38 26l14-14' stroke='{t}' stroke-width='6' stroke-linecap='round'/><path d='M44 4l17-1-1 17z' fill='{s}'/><path d='M4 50l10 10M10 44l10 10' stroke='{r}' stroke-width='5' stroke-linecap='round'/><path d='M22 30l8 4 0 9M34 21l8 1 1 9' fill='none' stroke='{r}' stroke-width='4' stroke-linecap='round'/>",
	"brittle": "<path d='M32 18C22 2 1 11 6 29c3 11 16 21 26 31 10-10 23-20 26-31C63 11 42 2 32 18z' fill='{r}'/><path d='M32 17l-6 11 11 6-9 9 5 16' fill='none' stroke='{k}' stroke-width='4.500' stroke-linejoin='round'/>",
	"heart": "<path d='M32 18C22 2 1 11 6 29c3 11 16 21 26 31 10-10 23-20 26-31C63 11 42 2 32 18z' fill='{r}'/><path d='M32 23v20M22 33h20' stroke='{w}' stroke-width='6' stroke-linecap='round'/>",
	# --- Characters ---
	"novice": YOU + "SHOULDERS:{u}" + HEAD + "<path d='M20 27c-1-17 25-17 24 0-3-6-6-8-12-8s-9 2-12 8z' fill='{t}'/><path d='M20.500 23.500h23' stroke='{b}' stroke-width='4'/>" + EYES + "<path d='M27 45l10 10M37 45L27 55' stroke='{w}' stroke-width='4' stroke-linecap='round'/>",
	"architect": YOU + "SHOULDERS:#a65f2e" + HEAD + "<path d='M19 23c0-18 26-18 26 0z' fill='{g}'/><path d='M15 23.500h34' stroke='{g}' stroke-width='4' stroke-linecap='round'/><path d='M32 10v10' stroke='#c99a2a' stroke-width='4'/>" + EYES + "<path d='M22 56l10-13 10 13z' fill='none' stroke='{w}' stroke-width='3.500' stroke-linejoin='round'/>",
	"gambler": YOU + "SHOULDERS:#4b2f7a" + HEAD + "<path d='M22 19V5h20v14z' fill='{v}'/><path d='M15 20h34' stroke='{v}' stroke-width='4.500' stroke-linecap='round'/><path d='M22 16h20' stroke='{g}' stroke-width='3'/><path d='M21 26h9v5h-7zM34 26h9l-2 5h-7z' fill='{k}'/><rect x='25' y='42' width='14' height='14' rx='3' fill='{w}'/><g fill='{r}'><circle cx='29' cy='46' r='1.700'/><circle cx='35' cy='52' r='1.700'/><circle cx='32' cy='49' r='1.700'/></g>",
	"archer": YOU + "SHOULDERS:{e}" + "<path d='M32 6C18 10 15 26 18 41h28C49 26 46 10 32 6z' fill='{e}'/><circle cx='32' cy='28' r='10' fill='{c}'/><path d='M22 26c2-8 18-8 20 0-6-3-14-3-20 0z' fill='#2b6640'/>" + EYES + "<path d='M52 15c-10 8-10 26 0 34' fill='none' stroke='{t}' stroke-width='4' stroke-linecap='round'/><path d='M52 15v34' stroke='{w}' stroke-width='1.500'/><path d='M38 50h19' stroke='{g}' stroke-width='3' stroke-linecap='round'/>",
	"tinker": YOU + "SHOULDERS:{t}" + HEAD + "<path d='M19 26c-4-8 1-10 2-13 4 1 5-4 9-4 3 1 6-1 9 2 5 0 5 4 6 7s-1 5 0 8c-4-7-22-7-26 0z' fill='{o}'/><path d='M20 27h24' stroke='{d}' stroke-width='3'/><circle cx='26.500' cy='28' r='5' fill='{i}' stroke='{g}' stroke-width='2.500'/><circle cx='37.500' cy='28' r='5' fill='{i}' stroke='{g}' stroke-width='2.500'/><circle cx='32' cy='50' r='6' fill='none' stroke='{s}' stroke-width='4' stroke-dasharray='3 1.700'/>",
	"exile": YOU + "SHOULDERS:#5a4a3a" + "<path d='M32 5C17 7 14 24 15 43h34C50 24 47 7 32 5z' fill='#6b5846'/><path d='M32 12c-9 2-12 12-11 27h22c1-15-2-25-11-27z' fill='{k}'/><circle cx='32' cy='29' r='9.500' fill='{c}'/>" + EYES + "<path d='M35 21l4 11' stroke='{r}' stroke-width='2.500' stroke-linecap='round'/><path d='M55 10v46' stroke='{t}' stroke-width='4' stroke-linecap='round'/><path d='M49 8h9v10h-9z' fill='{g}'/>",
	# --- Rivals ---
	"mirror": RIVAL + "<ellipse cx='32' cy='26' rx='15' ry='18' fill='{i}' stroke='{g}' stroke-width='4'/><path d='M32 45v14' stroke='{g}' stroke-width='6' stroke-linecap='round'/><path d='M32 10a13 16 0 0 1 0 32z' fill='{m}'/><circle cx='26' cy='24' r='2.200' fill='{k}'/><circle cx='38' cy='24' r='2.200' fill='{w}'/><path d='M25 33c2 3 5 4 7 4' fill='none' stroke='{k}' stroke-width='2.500'/><path d='M39 33c-2 3-5 4-7 4' fill='none' stroke='{w}' stroke-width='2.500'/>",
	"shifter": RIVAL + "<path d='M32 6l9 11H23zM32 58l9-11H23zM6 32l11-9v18zM58 32l-11-9v18z' fill='{g}'/><circle cx='32' cy='32' r='12' fill='{c}'/><circle cx='28' cy='31' r='2' fill='{k}'/><circle cx='36' cy='31' r='2' fill='{k}'/><path d='M27 37h10' stroke='{k}' stroke-width='2.500' stroke-linecap='round'/>",
	"hoarder": RIVAL + "<circle cx='32' cy='21' r='11' fill='{c}'/><path d='M20 20C20 5 44 5 44 20z' fill='{d}'/><circle cx='28' cy='23' r='2' fill='{k}'/><circle cx='36' cy='23' r='2' fill='{k}'/><path d='M12 38h40l-4 17c-9 6-23 6-32 0z' fill='{t}'/><g fill='none' stroke='{o}' stroke-width='4'><circle cx='20' cy='36' r='5'/><circle cx='32' cy='34' r='5'/><circle cx='44' cy='36' r='5'/></g><path d='M12 41h40' stroke='{g}' stroke-width='4'/>",
	"thief": RIVAL + "SHOULDERS:#2d2d3a" + HEAD + "<path d='M20 24C18 8 46 8 44 24z' fill='#2d2d3a'/><path d='M19 24h26v5c0 5-9 5-13 1-4 4-13 4-13-1z' fill='{k}'/><circle cx='26.500' cy='27.500' r='2.200' fill='{w}'/><circle cx='37.500' cy='27.500' r='2.200' fill='{w}'/><path d='M27 47l9 9M36 47l-9 9' stroke='{b}' stroke-width='4' stroke-linecap='round'/>",
	"twins": RIVAL + "<g fill='{p}'><path d='M9 52c1-10 5-13 12-13s11 4 12 15c-8 5-18 4-24-2z'/><path d='M31 54c1-11 5-15 12-15s11 3 12 13c-6 6-16 7-24 2z'/></g><circle cx='21' cy='28' r='10' fill='{c}'/><circle cx='43' cy='28' r='10' fill='{c}'/><path d='M11 27c0-15 20-15 20 0-5-5-15-5-20 0zM33 27c0-15 20-15 20 0-5-5-15-5-20 0z' fill='{d}'/><g fill='{k}'><circle cx='18' cy='30' r='1.800'/><circle cx='24' cy='30' r='1.800'/><circle cx='40' cy='30' r='1.800'/><circle cx='46' cy='30' r='1.800'/></g>",
	"copycat": RIVAL + "<path d='M13 11l13 8h12l13-8v24c0 11-9 18-19 18S13 46 13 35z' fill='{m}'/><path d='M32 19h6l13-8v24c0 11-9 18-19 18z' fill='{s}'/><ellipse cx='24' cy='32' rx='4' ry='5' fill='{n}'/><ellipse cx='40' cy='32' rx='4' ry='5' fill='{n}'/><path d='M24 28v8M40 28v8' stroke='{k}' stroke-width='2.500'/><path d='M29 40h6l-3 4z' fill='{p}'/><path d='M4 38l13 3M4 47l13-2M60 38l-13 3M60 47l-13-2' stroke='{w}' stroke-width='1.800'/>",
	"banker": RIVAL + "SHOULDERS:{k}" + HEAD + "<path d='M22 18V3h20v15z' fill='{k}'/><path d='M15 19h34' stroke='{k}' stroke-width='4.500' stroke-linecap='round'/><path d='M22 14h20' stroke='{r}' stroke-width='3'/><circle cx='27' cy='27' r='2' fill='{k}'/><circle cx='37.500' cy='27' r='4.500' fill='{i}' stroke='{g}' stroke-width='2'/><path d='M23 35c3-4 7-3 9-1 2-2 6-3 9 1-4 2-7 1-9 0-2 1-5 2-9 0z' fill='{w}'/><circle cx='32' cy='50' r='7' fill='{g}'/><path d='M32 46v8' stroke='{d}' stroke-width='3'/>",
	"arsonist": RIVAL + "SHOULDERS:{f}" + HEAD + "<path d='M19 28C13 17 21 14 21 5c6 3 6 7 7 9 2-4 2-8 7-11 0 6 3 8 5 12 1-2 1-4 1-6 6 6 7 12 4 19-5-8-21-8-26 0z' fill='{r}'/><path d='M23 22c-1-5 3-6 3-9 3 2 3 4 4 6 2-2 2-5 4-7 1 5 5 5 6 10-5-3-12-3-17 0z' fill='{g}'/><path d='M24 25l6 2M40 25l-6 2' stroke='{k}' stroke-width='2.500'/><circle cx='28' cy='29' r='1.800' fill='{k}'/><circle cx='36' cy='29' r='1.800' fill='{k}'/><path d='M26 33h12c-1 5-11 5-12 0z' fill='{w}'/>",
	"mason": RIVAL + HEAD + "<path d='M20 24C20 8 44 8 44 24z' fill='{s}'/><path d='M17 24h30' stroke='{m}' stroke-width='4' stroke-linecap='round'/>" + EYES + "<path d='M22 33c3 8 17 8 20 0-6 3-14 3-20 0z' fill='{d}'/><g fill='#c8583f'><path d='M9 42h14v8H11zM25 42h14v8H25zM41 42h14l-2 8H41z'/><path d='M15 52h14v7c-6-1-10-3-14-7zM31 52h18c-5 5-11 7-18 7z'/></g>",
	"riveter": RIVAL + "SHOULDERS:{u}" + HEAD + "<path d='M19 24c0-19 26-19 26 0-8-4-18-4-26 0z' fill='{r}'/><g fill='{w}'><circle cx='26' cy='15' r='1.700'/><circle cx='32' cy='18' r='1.700'/><circle cx='38' cy='15' r='1.700'/></g>" + EYES + "<path d='M27 35h10' stroke='{k}' stroke-width='2.500' stroke-linecap='round'/><path d='M40 44l14-8 3 6-14 8z' fill='{s}'/><path d='M44 47l6 11' stroke='{m}' stroke-width='5' stroke-linecap='round'/><g fill='{g}'><circle cx='18' cy='50' r='3.500'/><circle cx='29' cy='51' r='3.500'/></g>",
	# --- Bosses ---
	"grandmaster": BOSS + "<path d='M32 6v12M26.500 11h11' stroke='{g}' stroke-width='4.500' stroke-linecap='round'/><path d='M32 17c-8 0-18 1-18 10 0 6 5 9 7 15h22c2-6 7-9 7-15 0-9-10-10-18-10z' fill='{w}'/><path d='M20 44h24l5 11c-9 6-25 6-34 0z' fill='{s}'/><path d='M19 24l9 5M45 24l-9 5' stroke='{k}' stroke-width='3.500' stroke-linecap='round'/><circle cx='26' cy='32' r='2.800' fill='{r}'/><circle cx='38' cy='32' r='2.800' fill='{r}'/>",
	"warden": BOSS + "<path d='M15 52V28c0-22 34-22 34 0v24c-9 6-25 6-34 0z' fill='{m}'/><path d='M15 28c0-22 34-22 34 0z' fill='{s}'/><rect x='19' y='28' width='26' height='9' fill='{k}'/><circle cx='26' cy='32.500' r='2.600' fill='{r}'/><circle cx='38' cy='32.500' r='2.600' fill='{r}'/><path d='M24 40v16M32 28v29M40 40v16' stroke='{k}' stroke-width='3'/><path d='M32 4v9' stroke='{r}' stroke-width='6' stroke-linecap='round'/>",
	"frost_queen": BOSS + "<path d='M15 54C12 34 16 20 32 20s20 14 17 34c-9 7-25 7-34 0z' fill='{w}'/><path d='M14 22L11 7l11 8L32 2l10 13 11-8-3 15c-10-4-26-4-36 0z' fill='{b}'/><circle cx='32' cy='14' r='3' fill='{w}'/><path d='M22 28c4-4 16-4 20 0 1 12-3 19-10 19s-11-7-10-19z' fill='{i}'/><path d='M24 31l6 2M40 31l-6 2' stroke='{u}' stroke-width='2.500' stroke-linecap='round'/><circle cx='28' cy='35' r='1.900' fill='{u}'/><circle cx='36' cy='35' r='1.900' fill='{u}'/><path d='M29 42h6' stroke='{v}' stroke-width='2.500' stroke-linecap='round'/>",
	"dragon": BOSS + "<path d='M17 24C9 20 8 12 11 5c4 7 9 8 15 10zM47 24c8-4 9-12 6-19-4 7-9 8-15 10z' fill='{g}'/><path d='M32 11c12 0 18 7 17 17-1 7-5 10-6 17-1 8-6 13-11 13s-10-5-11-13c-1-7-5-10-6-17-1-10 5-17 17-17z' fill='{r}'/><path d='M32 11v22' stroke='{f}' stroke-width='4'/><path d='M18 25l11 5-3 5c-5 0-8-5-8-10zM46 25l-11 5 3 5c5 0 8-5 8-10z' fill='{g}'/><path d='M25 28v5M39 28v5' stroke='{k}' stroke-width='2.500'/><circle cx='28' cy='46' r='2' fill='{k}'/><circle cx='36' cy='46' r='2' fill='{k}'/><path d='M24 51l3 5 3-4h4l3 4 3-5' fill='{w}'/>",
	# --- Boss rules ---
	"quake": "<path d='M4 26h22l-5 10 11 6-7 18H4z' fill='{t}'/><path d='M60 26H36l-5 9 11 6-7 19h25z' fill='{d}'/><path d='M8 6v12M20 3v15M32 6v12M44 3v15M56 6v12' stroke='{p}' stroke-width='5' stroke-linecap='round'/>",
	"gravity": "<circle cx='32' cy='14' r='11' fill='{b}'/><path d='M32 29v17' stroke='{p}' stroke-width='8'/><path d='M17 41h30L32 56z' fill='{p}'/><path d='M6 60h52' stroke='{s}' stroke-width='5' stroke-linecap='round'/>",
	"fog": "<g fill='{s}'><circle cx='21' cy='24' r='13'/><circle cx='38' cy='20' r='15'/><circle cx='50' cy='28' r='10'/><path d='M10 24h48v12H18z'/></g><path d='M5 44h40M17 54h42' stroke='{m}' stroke-width='6' stroke-linecap='round'/><path d='M53 44h5M6 54h2' stroke='{m}' stroke-width='6' stroke-linecap='round'/>",
	"closing": "<path d='M4 4h56v56H4zM15 15v34h34V15z' fill='{m}' fill-rule='evenodd'/><path d='M4 32h11M49 32h11M32 4v11M32 49v11M18 4v11M46 49v11' stroke='{k}' stroke-width='2.500'/><path d='M32 29l-7-9h14zM32 35l-7 9h14zM29 32l-9-7v14zM35 32l9-7v14z' fill='{p}'/>",
	"wildfire": "<path d='M34 2c4 12 18 19 18 37 0 13-9 22-20 22S12 52 12 40c0-9 6-13 8-21 4 3 6 7 6 11 6-7 9-17 8-28z' fill='{o}'/><path d='M34 28c2 7 9 11 9 20 0 8-5 12-11 12s-11-4-11-11c0-5 4-8 5-12 2 2 3 4 3 6 3-4 5-9 5-15z' fill='{g}'/>",
	"sudden_death": "<path d='M32 4C16 4 6 14 6 28c0 9 4 14 10 17v12c0 5 32 5 32 0V45c6-3 10-8 10-17C58 14 48 4 32 4z' fill='{w}'/><circle cx='21' cy='29' r='7' fill='{k}'/><circle cx='43' cy='29' r='7' fill='{k}'/><path d='M32 35l5 9H27z' fill='{k}'/><path d='M26 50v11M32 50v11M38 50v11' stroke='{k}' stroke-width='3'/>",
	"double_time": "<path d='M5 12l25 20L5 52z' fill='{p}'/><path d='M32 12l27 20-27 20z' fill='{g}'/>",
}

static var _drawn: Dictionary = {}

static func has(id: String) -> bool:
	return ART.has(id)

static func svg_of(id: String) -> String:
	var art := String(ART[id])
	var at := art.find("SHOULDERS:")
	if at >= 0:
		# "SHOULDERS:" and a color, up to the next tag.
		var color := art.substr(at + 10, art.find("<", at) - at - 10)
		art = art.replace("SHOULDERS:" + color, SHOULDERS % color)
	return "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64' width='64' height='64'>%s</svg>" % art.format(COLORS)

# The picture of `id`, or null if it has none.
static func texture_of(id: String) -> Texture2D:
	if not ART.has(id):
		return null
	if not _drawn.has(id):
		var image := Image.new()
		if image.load_svg_from_string(svg_of(id), DRAWN_PX / 64.0) != OK:
			return null
		# It's mostly shown far smaller than it's drawn.
		image.generate_mipmaps()
		_drawn[id] = ImageTexture.create_from_image(image)
	return _drawn[id]

# A `px` square picture of `id`, with its name to hover for.
static func make(id: String, px: int, tip: String = "") -> RunIcon:
	var icon := RunIcon.new()
	icon.texture = texture_of(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.custom_minimum_size = Vector2(px, px)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.tooltip_text = tip
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE if tip == "" else Control.MOUSE_FILTER_PASS
	return icon

# Put the picture of `id` on `button`, before its words.
static func put_on(button: Button, id: String, px: int) -> void:
	button.icon = texture_of(id)
	button.add_theme_constant_override("icon_max_width", px)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
