--!strict
local Host = require("@volcren/host")
local game_state = Host.game_state
local sleep = Host.sleep
local time = Host.time
type ClientState = Host.ClientState
type Tile = Host.Tile
type Loc = Host.Loc
type Widget = Host.Widget
type Npc = Host.Npc
local Antiban = require("@volcren/antiban")
local AntibanTasks = require("@volcren/antiban_tasks")
local Bankmain = require("@volcren/bankmain")
local BankpinKeypad = require("@volcren/bankpin_keypad")
local Biometrics = require("@volcren/biometrics")
local BoatSelection = require("@volcren/boat_selection")
local CargoHold = require("@volcren/cargo_hold")
local Chat = require("@volcren/chat")
local ChatOptions = require("@volcren/chat_options")
local Cs2 = require("@volcren/cs2")
local DebugDraw = require("@volcren/debug_draw")
local Draw = require("@volcren/draw")
local GameState = require("@volcren/game_state")
local Handoff = require("@volcren/handoff")
local Interact = require("@volcren/interact")
local Inventory = require("@volcren/inventory")
local Log = require("@volcren/log")
local Login = require("@volcren/login")
local Npcs = require("@volcren/npcs")
local Objects = require("@volcren/objects")
local Player = require("@volcren/player")
local Random = require("@volcren/random")
local Sailing = require("@volcren/sailing")
local SailingSidepanel = require("@volcren/sailing_sidepanel")
local Shopmain = require("@volcren/shopmain")
local Stats = require("@volcren/stats")
local StatsReport = require("@volcren/stats_report")
local Toplevel = require("@volcren/toplevel")
local Walker = require("@volcren/walker")
local Widgets = require("@volcren/widgets")
local Wornitems = require("@volcren/wornitems")

local NAME = "Port Courier"

local CONST = {
	ROWS = { FIRST_TASK = 8664, LAST_TASK = 9261, CACHE_INDEX = 2, CACHE_ARCHIVE = 38 },
	COL = { INDEX = 0, NAME = 1, KIND = 2, LEVEL = 3, BOARD = 4, CARGO = 5, DEST = 6, ITEM = 17, PORT_LEVEL = 4 },
	COURIER_KIND = 0,
	VARBIT = {
		SLOT_ID = 19574,
		SLOT_STRIDE = 3,
		SLOTS = 5,
		CARRYING = 19134,
		LAST_BOAT = 18554,
		BOAT_PORT = 19260,
		BOAT_PORT_STRIDE = 38,
		BOATS = 5,
	},
	SLOT_LEVELS = { 1, 7, 28, 56, 84 },
	BOARD = { GROUP = 941, OFFERS = 3, SELECT = "Select" },
	INFO = { GROUP = 942, TEXT = 7, BACK = 8, ACCEPT = 10, ACCEPT_OPTION = "Accept task", BACK_OPTION = "Back" },
	ESCAPE_BELOW = 0.5,
	REPAIR = {
		KIT = 31964,
		BELOW = 0.5,
		UP_TO = 0.8,
		SAIL_ABOVE = 0.6,
		BEFORE_SAILING_MS = 90000,
		KEEP_MIN = 3,
		KEEP_MAX = 10,
		ORDER_MS = 8000,
	},
	SHIPYARD = {
		WRIGHT = "Shipwright ",
		SELLER = "Shipwright Seb",
		CUSTOMISE = "Customise-boat",
		PICKER = { GROUP = 934, RECENT = 21, BUTTON = "Customise" },
		PORTAL = "Shipyard Portal",
		EXIT = "Exit",
		MOVED = 50,
		TRAVEL_MS = 20000,
	},
	EQUIPMENT = { INV = 94, WEAPON = 3, SHIELD = 5 },
	OBJECT = { BOARD = "Notice board", LEDGER = "Ledger table", GANGPLANK = "Gangplank" },
	OPTION = {
		INSPECT = "Inspect",
		TAKE = "Take-cargo",
		DEPOSIT = "Deposit-cargo",
		DISEMBARK = "Disembark",
		BOARD = "Board-previous",
		BOARD_PICK = "Board",
	},
	CHAT = {
		DISEMBARK_ANYWAY = "Disembark anyway.",
		CAPSIZED = "has capsized",
		BOARDED = "You board your boat",
		RECOVERED = "now docked here",
	},
	RECOVERY = { OPTION = "Recover-boat", BUTTON = "Recover", COINS = 995, WAIT_MS = 15000 },
	SHIPWRIGHTS = {
		["The Pandemonium"] = { x = 3058, y = 2979 },
		["Port Sarim"] = { x = 3024, y = 3204 },
		["Land's End"] = { x = 1510, y = 3410 },
		["Musa Point"] = { x = 2946, y = 3147 },
		["Port Piscarilius"] = { x = 1819, y = 3685 },
		["Catherby"] = { x = 2802, y = 3415 },
		["Brimhaven"] = { x = 2763, y = 3227 },
		["Port Khazard"] = { x = 2662, y = 3155 },
		["Civitas illa Fortis"] = { x = 1779, y = 3125 },
		["Corsair Cove"] = { x = 2562, y = 2851 },
		["Aldarin"] = { x = 1446, y = 2965 },
		["Port Roberts"] = { x = 1883, y = 3296 },
		["Red Rock"] = { x = 2804, y = 2523 },
		["Rellekka"] = { x = 2638, y = 3686 },
		["Deepfin Point"] = { x = 1937, y = 2758 },
		["Prifddinas"] = { x = 2173, y = 3334 },
	} :: { [string]: Tile },
	PLAN = { SPEED = 4, DETOUR = 1.3, PORT_S = 45, CRATE_S = 12, MAX_OFFERS = 8 },
	ARRIVE = 2,
	BOARD_FRESH_MS = 30 * 60000,
	BOARD_SEEN_PENALTY = 5000,
	NEAR_PORT = 30,
	START_RANGE = 60,
	SHOW = {
		LAYER = "ports",
		RANGE = 64,
		AREA = Draw.color(80, 200, 255),
		PLANK = Draw.WHITE,
		SHIPWRIGHT = Draw.color(255, 200, 80),
	},
	BUOY = "buoy",
	DOCK_BUOY = "Dock buoy",
	DOCK_OPTION = "Dock",
	PLANK_REACH = 10,
	WAIT_MS = 4000,
	DISEMBARK_MS = 6000,
	POLL_MS = 150,
	REPORT = { counters_key = "" },
	BAGS = { "port coin bag", "port reward bag", "courier reward bag" },
	BANK_AT = 20,
	KEEP = "Coins",
}

local XP: { [number]: number } = {
	[8664] = 78,
	[8665] = 155,
	[8666] = 79,
	[8667] = 158,
	[8668] = 289,
	[8669] = 578,
	[8670] = 78,
	[8671] = 99,
	[8672] = 323,
	[8673] = 300,
	[8674] = 601,
	[8675] = 353,
	[8676] = 705,
	[8677] = 262,
	[8678] = 554,
	[8679] = 1011,
	[8680] = 655,
	[8681] = 6521,
	[8682] = 2500,
	[8683] = 78,
	[8684] = 155,
	[8685] = 89,
	[8686] = 178,
	[8687] = 300,
	[8688] = 601,
	[8689] = 78,
	[8690] = 99,
	[8691] = 304,
	[8692] = 296,
	[8693] = 592,
	[8694] = 655,
	[8695] = 1309,
	[8696] = 377,
	[8697] = 755,
	[8698] = 308,
	[8699] = 693,
	[8700] = 681,
	[8701] = 130,
	[8702] = 79,
	[8703] = 158,
	[8704] = 89,
	[8705] = 178,
	[8706] = 169,
	[8707] = 339,
	[8708] = 88,
	[8709] = 110,
	[8710] = 197,
	[8711] = 193,
	[8712] = 413,
	[8713] = 185,
	[8714] = 371,
	[8715] = 223,
	[8716] = 416,
	[8717] = 909,
	[8718] = 1001,
	[8719] = 4191,
	[8720] = 541,
	[8721] = 289,
	[8722] = 578,
	[8723] = 69,
	[8724] = 308,
	[8725] = 197,
	[8726] = 394,
	[8727] = 323,
	[8728] = 147,
	[8729] = 241,
	[8730] = 130,
	[8731] = 260,
	[8732] = 296,
	[8733] = 591,
	[8734] = 116,
	[8735] = 231,
	[8736] = 206,
	[8737] = 413,
	[8738] = 1078,
	[8739] = 3147,
	[8740] = 185,
	[8741] = 339,
	[8742] = 107,
	[8743] = 246,
	[8744] = 720,
	[8745] = 1246,
	[8746] = 180,
	[8747] = 157,
	[8748] = 808,
	[8749] = 285,
	[8750] = 601,
	[8751] = 131,
	[8752] = 231,
	[8753] = 1597,
	[8754] = 3287,
	[8755] = 277,
	[8756] = 69,
	[8757] = 945,
	[8758] = 3502,
	[8759] = 69,
	[8760] = 139,
	[8761] = 139,
	[8762] = 277,
	[8763] = 3635,
	[8764] = 7116,
	[8765] = 120,
	[8766] = 164,
	[8767] = 2323,
	[8768] = 1051,
	[8769] = 2068,
	[8770] = 1736,
	[8771] = 1736,
	[8772] = 99,
	[8773] = 164,
	[8774] = 1866,
	[8775] = 1046,
	[8776] = 1204,
	[8777] = 631,
	[8778] = 154,
	[8779] = 164,
	[8780] = 468,
	[8781] = 872,
	[8782] = 369,
	[8783] = 738,
	[8784] = 331,
	[8785] = 577,
	[8786] = 417,
	[8787] = 180,
	[8788] = 361,
	[8789] = 945,
	[8790] = 1926,
	[8791] = 982,
	[8792] = 1962,
	[8793] = 5527,
	[8794] = 977,
	[8795] = 260,
	[8796] = 246,
	[8797] = 468,
	[8798] = 872,
	[8799] = 509,
	[8800] = 926,
	[8801] = 2252,
	[8802] = 4349,
	[8803] = 577,
	[8804] = 670,
	[8805] = 7274,
	[8806] = 1628,
	[8807] = 2961,
	[8808] = 358,
	[8809] = 788,
	[8810] = 720,
	[8811] = 1440,
	[8812] = 655,
	[8813] = 1309,
	[8814] = 1216,
	[8815] = 1751,
	[8816] = 693,
	[8817] = 1386,
	[8818] = 789,
	[8819] = 1655,
	[8820] = 926,
	[8821] = 1851,
	[8822] = 880,
	[8823] = 1509,
	[8824] = 1498,
	[8825] = 347,
	[8826] = 616,
	[8827] = 1088,
	[8828] = 2175,
	[8829] = 1116,
	[8830] = 2154,
	[8831] = 1295,
	[8832] = 1116,
	[8833] = 3914,
	[8834] = 1885,
	[8835] = 625,
	[8836] = 1250,
	[8837] = 1180,
	[8838] = 2453,
	[8839] = 2647,
	[8840] = 5140,
	[8841] = 1034,
	[8842] = 2360,
	[8843] = 2727,
	[8844] = 1295,
	[8845] = 2500,
	[8846] = 3218,
	[8847] = 6302,
	[8848] = 2176,
	[8849] = 4258,
	[8850] = 1018,
	[8851] = 2529,
	[8852] = 1574,
	[8853] = 1019,
	[8854] = 789,
	[8855] = 1577,
	[8856] = 1226,
	[8857] = 1710,
	[8858] = 1001,
	[8859] = 2001,
	[8860] = 1041,
	[8861] = 1710,
	[8862] = 1250,
	[8863] = 1347,
	[8864] = 2616,
	[8865] = 2712,
	[8866] = 5348,
	[8867] = 3078,
	[8868] = 6155,
	[8869] = 4230,
	[8870] = 1462,
	[8871] = 3285,
	[8872] = 2001,
	[8873] = 1319,
	[8874] = 2639,
	[8875] = 3319,
	[8876] = 6479,
	[8877] = 1319,
	[8878] = 2639,
	[8879] = 1907,
	[8880] = 3500,
	[8881] = 1840,
	[8882] = 3513,
	[8883] = 7026,
	[8884] = 625,
	[8885] = 1157,
	[8886] = 4564,
	[8887] = 9129,
	[8888] = 4600,
	[8889] = 1736,
	[8890] = 1805,
	[8891] = 6716,
	[8892] = 91,
	[8893] = 183,
	[8894] = 253,
	[8895] = 506,
	[8896] = 810,
	[8897] = 1527,
	[8898] = 91,
	[8899] = 317,
	[8900] = 1174,
	[8901] = 2491,
	[8902] = 4823,
	[8903] = 2523,
	[8904] = 4374,
	[8905] = 3646,
	[8906] = 2411,
	[8907] = 1956,
	[8908] = 960,
	[8909] = 3827,
	[8910] = 2961,
	[8911] = 264,
	[8912] = 506,
	[8913] = 810,
	[8914] = 1619,
	[8915] = 2250,
	[8916] = 4501,
	[8917] = 330,
	[8918] = 1174,
	[8919] = 2161,
	[8920] = 193,
	[8921] = 385,
	[8922] = 2025,
	[8923] = 4231,
	[8924] = 997,
	[8925] = 2022,
	[8926] = 2253,
	[8927] = 990,
	[8928] = 2316,
	[8929] = 4156,
	[8930] = 1270,
	[8931] = 2463,
	[8932] = 453,
	[8933] = 908,
	[8934] = 486,
	[8935] = 1064,
	[8936] = 1528,
	[8937] = 436,
	[8938] = 772,
	[8939] = 2175,
	[8940] = 4191,
	[8941] = 2078,
	[8942] = 4156,
	[8943] = 1147,
	[8944] = 2223,
	[8945] = 2026,
	[8946] = 2025,
	[8947] = 2655,
	[8948] = 4444,
	[8949] = 212,
	[8950] = 424,
	[8951] = 1231,
	[8952] = 2463,
	[8953] = 1898,
	[8954] = 3795,
	[8955] = 347,
	[8956] = 1574,
	[8957] = 2037,
	[8958] = 1527,
	[8959] = 3055,
	[8960] = 4072,
	[8961] = 7082,
	[8962] = 2338,
	[8963] = 4674,
	[8964] = 2686,
	[8965] = 2406,
	[8966] = 4707,
	[8967] = 10443,
	[8968] = 856,
	[8969] = 2175,
	[8970] = 486,
	[8971] = 1064,
	[8972] = 810,
	[8973] = 1527,
	[8974] = 1703,
	[8975] = 705,
	[8976] = 1174,
	[8977] = 1819,
	[8978] = 4033,
	[8979] = 3015,
	[8980] = 6032,
	[8981] = 4952,
	[8982] = 9905,
	[8983] = 5060,
	[8984] = 2636,
	[8985] = 3837,
	[8986] = 8112,
	[8987] = 2094,
	[8988] = 4033,
	[8989] = 1819,
	[8990] = 1954,
	[8991] = 1819,
	[8992] = 3795,
	[8993] = 2157,
	[8994] = 1875,
	[8995] = 1956,
	[8996] = 2094,
	[8997] = 4349,
	[8998] = 3123,
	[8999] = 6246,
	[9000] = 3961,
	[9001] = 7921,
	[9002] = 4889,
	[9003] = 9605,
	[9004] = 2853,
	[9005] = 4997,
	[9006] = 1221,
	[9007] = 2445,
	[9008] = 1542,
	[9009] = 3637,
	[9010] = 2016,
	[9011] = 1441,
	[9012] = 1141,
	[9013] = 1620,
	[9014] = 3637,
	[9015] = 3558,
	[9016] = 3748,
	[9017] = 2411,
	[9018] = 4823,
	[9019] = 2333,
	[9020] = 4504,
	[9021] = 3676,
	[9022] = 3286,
	[9023] = 3460,
	[9024] = 5534,
	[9025] = 1141,
	[9026] = 2279,
	[9027] = 1671,
	[9028] = 3175,
	[9029] = 4482,
	[9030] = 8801,
	[9031] = 1440,
	[9032] = 1846,
	[9033] = 5131,
	[9034] = 6247,
	[9035] = 4721,
	[9036] = 3545,
	[9037] = 7082,
	[9038] = 1996,
	[9039] = 4156,
	[9040] = 2746,
	[9041] = 3134,
	[9042] = 3260,
	[9043] = 4319,
	[9044] = 870,
	[9045] = 1738,
	[9046] = 1265,
	[9047] = 2529,
	[9048] = 4778,
	[9049] = 9557,
	[9050] = 978,
	[9051] = 1386,
	[9052] = 5376,
	[9053] = 2708,
	[9054] = 5278,
	[9055] = 1935,
	[9056] = 3691,
	[9057] = 2245,
	[9058] = 4494,
	[9059] = 1107,
	[9060] = 2371,
	[9061] = 4583,
	[9062] = 6953,
	[9063] = 869,
	[9064] = 1581,
	[9065] = 988,
	[9066] = 2135,
	[9067] = 3004,
	[9068] = 6005,
	[9069] = 977,
	[9070] = 1182,
	[9071] = 3175,
	[9072] = 2569,
	[9073] = 5294,
	[9074] = 1423,
	[9075] = 2686,
	[9076] = 5294,
	[9077] = 10587,
	[9078] = 1935,
	[9079] = 4051,
	[9080] = 4662,
	[9081] = 6637,
	[9082] = 2025,
	[9083] = 4231,
	[9084] = 1575,
	[9085] = 3150,
	[9086] = 2746,
	[9087] = 5491,
	[9088] = 2464,
	[9089] = 1760,
	[9090] = 3168,
	[9091] = 4636,
	[9092] = 9092,
	[9093] = 2926,
	[9094] = 5851,
	[9095] = 3781,
	[9096] = 9337,
	[9097] = 6571,
	[9098] = 13143,
	[9099] = 4374,
	[9100] = 12671,
}

local GANGPLANKS: { [number]: Tile } = {
	[8587] = { x = 3051, y = 3193 },
	[8588] = { x = 3070, y = 2987 },
	[8589] = { x = 1507, y = 3403 },
	[8590] = { x = 2961, y = 3146 },
	[8591] = { x = 1726, y = 3452 },
	[8593] = { x = 2796, y = 3412 },
	[8594] = { x = 1845, y = 3687 },
	[8595] = { x = 2758, y = 3230 },
	[8596] = { x = 2671, y = 3265 },
	[8597] = { x = 2686, y = 3162 },
	[8599] = { x = 2879, y = 3336 },
	[8600] = { x = 1775, y = 3142 },
	[8601] = { x = 2580, y = 2844 },
	[8602] = { x = 2750, y = 2952 },
	[8603] = { x = 1512, y = 2974 },
	[8604] = { x = 3174, y = 2367 },
	[8605] = { x = 1452, y = 2970 },
	[8606] = { x = 3144, y = 2825 },
	[8607] = { x = 2651, y = 2678 },
	[8608] = { x = 1861, y = 3307 },
	[8609] = { x = 2809, y = 2509 },
	[8610] = { x = 2630, y = 3705 },
	[8611] = { x = 2613, y = 3840 },
	[8612] = { x = 2144, y = 3120 },
	[8613] = { x = 1923, y = 2758 },
	[8614] = { x = 2412, y = 3780 },
	[8615] = { x = 2309, y = 3782 },
	[8616] = { x = 2158, y = 3324 },
	[8617] = { x = 2304, y = 3689 },
	[8618] = { x = 2152, y = 3881 },
}

type Port = {
	row: number,
	index: number,
	name: string,
	level: number,
	plank: Tile,
	dock: Host.Corners,
	key: string,
}
type Task = {
	row: number,
	id: number,
	name: string,
	level: number,
	board: number,
	cargo: number,
	dest: number,
	item: number,
	qty: number,
	xp: number,
}
type Job = { slot: number, task: Task, taken: number, delivered: number }
type Offer = { task: Task, widget: Widget }

local Read, Game, Plan, Loop, Handler, Show = {}, {}, {}, {}, {}, {}

local CONFIG = {
	max_tasks = 0,
	ports = {} :: { [string]: boolean },
	timeouts = { idle_minutes = 25, max_failures = 5 },
}

local stats = { tasks = 0, failures = 0 }

type Hold = { capacity: number, other: number, kits: number, visit: number? }

type RunState = {
	finished: boolean,
	blocked: string?,
	antiban_began_at: number,
	last_progress_at: number,
	last_xp: number,
	failures_in_row: number,
	board_checked: { [number]: number },
	visit: number?,
	visit_checked: boolean,
	held: { [number]: boolean },
	hold: Hold?,
	repairing: boolean,
	repair_ordered: { at: number, store: number }?,
	no_kits_warned: boolean,
	voyage_hp: number,
	no_kits_for_sale: boolean,
	took_coins: boolean,
	no_shipwright: { [number]: boolean },
	capsized: boolean,
	shown_ports: string?,
	no_spare: { [number]: boolean },
}

local S: RunState = {
	finished = false,
	blocked = nil,
	antiban_began_at = 0,
	last_progress_at = 0,
	last_xp = 0,
	failures_in_row = 0,
	board_checked = {},
	visit = nil,
	visit_checked = false,
	held = {},
	hold = nil,
	repairing = false,
	repair_ordered = nil,
	no_kits_warned = false,
	voyage_hp = 0,
	no_kits_for_sale = false,
	took_coins = false,
	no_shipwright = {},
	capsized = false,
	no_spare = {},
}

local PORTS: { [number]: Port } = {}
local PORT_BY_INDEX: { [number]: Port } = {}
local TASK_BY_ID: { [number]: Task } = {}
local TASKS: { Task } = {}
local HAS_BOARD: { [number]: boolean } = {}

local report = StatsReport.new()

function Read.row(id: number): { [number]: Cs2.Column }?
	local bytes = Host.cache_file(CONST.ROWS.CACHE_INDEX, CONST.ROWS.CACHE_ARCHIVE, id)
	return if bytes then Cs2.dbrow(bytes) else nil
end

function Read.value(row: { [number]: Cs2.Column }, column: number, index: number?): (number | string)?
	local c = row[column]
	local tuple = c and c.values[1]
	return tuple and tuple[index or 1]
end

function Read.port_key(name: string): string
	return (string.gsub(string.lower(name), "[^%w]+", "_"))
end

function Read.dock_area(port: Port)
	local p, reach = port.plank, CONST.NEAR_PORT
	local around = { x1 = p.x - reach, y1 = p.y - reach, x2 = p.x + reach, y2 = p.y + reach }
	local dock = port.dock
	for _, loc in ipairs(Host.cache_locs(around, { names = { CONST.BUOY } }) or {}) do
		local marks = loc.name == CONST.DOCK_BUOY or table.find(loc.actions, CONST.DOCK_OPTION) ~= nil
		if marks and Read.nearest_port(loc) == port then
			dock.x1, dock.y1 = math.min(dock.x1, loc.x), math.min(dock.y1, loc.y)
			dock.x2 = math.max(dock.x2, loc.x + loc.size_x - 1)
			dock.y2 = math.max(dock.y2, loc.y + loc.size_y - 1)
		end
	end
end

function Read.load_data(): boolean
	for row_id, plank in pairs(GANGPLANKS) do
		local row = Read.row(row_id)
		if row == nil then
			return false
		end
		local name = Read.value(row, CONST.COL.NAME) :: string
		local port: Port = {
			row = row_id,
			index = Read.value(row, CONST.COL.INDEX) :: number,
			name = name,
			level = (Read.value(row, CONST.COL.PORT_LEVEL) :: number?) or 1,
			plank = plank,
			dock = { x1 = plank.x, y1 = plank.y, x2 = plank.x, y2 = plank.y },
			key = Read.port_key(name),
		}
		PORTS[row_id] = port
		PORT_BY_INDEX[port.index] = port
	end
	for _, port in pairs(PORTS) do
		Read.dock_area(port)
	end
	for row_id = CONST.ROWS.FIRST_TASK, CONST.ROWS.LAST_TASK do
		local row = Read.row(row_id)
		local xp = XP[row_id]
		if row and xp and Read.value(row, CONST.COL.KIND) == CONST.COURIER_KIND then
			local board = Read.value(row, CONST.COL.BOARD) :: number
			local cargo = Read.value(row, CONST.COL.CARGO) :: number
			local dest = Read.value(row, CONST.COL.DEST) :: number
			local item = Read.value(row, CONST.COL.ITEM, 1) :: number?
			if PORTS[board] and PORTS[cargo] and PORTS[dest] and item and cargo ~= dest then
				local task: Task = {
					row = row_id,
					id = Read.value(row, CONST.COL.INDEX) :: number,
					name = Read.value(row, CONST.COL.NAME) :: string,
					level = Read.value(row, CONST.COL.LEVEL) :: number,
					board = board,
					cargo = cargo,
					dest = dest,
					item = item,
					qty = (Read.value(row, CONST.COL.ITEM, 2) :: number?) or 1,
					xp = xp,
				}
				TASK_BY_ID[task.id] = task
				table.insert(TASKS, task)
				HAS_BOARD[board] = true
			end
		end
	end
	return #TASKS > 0
end

function Read.sailing_level(): number
	return Stats.real_level("Sailing") or 1
end

function Read.slot_count(): number
	local level, count = Read.sailing_level(), 0
	for _, needed in ipairs(CONST.SLOT_LEVELS) do
		if level >= needed then
			count += 1
		end
	end
	return count
end

function Read.slot_varbit(slot: number, offset: number): number
	return Host.varbit(CONST.VARBIT.SLOT_ID + slot * CONST.VARBIT.SLOT_STRIDE + offset) or 0
end

function Read.jobs(): ({ Job }, number)
	local jobs: { Job } = {}
	local used = 0
	for slot = 0, CONST.VARBIT.SLOTS - 1 do
		local id = Read.slot_varbit(slot, 0)
		if id > 0 then
			used += 1
			local task = TASK_BY_ID[id]
			if task then
				table.insert(jobs, {
					slot = slot,
					task = task,
					taken = Read.slot_varbit(slot, 1),
					delivered = Read.slot_varbit(slot, 2),
				})
			end
		end
	end
	return jobs, math.max(0, Read.slot_count() - used)
end

function Read.carrying(): boolean
	return Host.varbit(CONST.VARBIT.CARRYING) == 1
end

function Read.held_item(): number?
	for _, s in ipairs(Host.item_container(CONST.EQUIPMENT.INV) or {}) do
		if s.slot == CONST.EQUIPMENT.WEAPON and s.id > 0 then
			return s.id
		end
	end
	return nil
end

function Read.hands_free(): boolean
	if Read.carrying() then
		return true
	end
	for _, s in ipairs(Host.item_container(CONST.EQUIPMENT.INV) or {}) do
		if (s.slot == CONST.EQUIPMENT.WEAPON or s.slot == CONST.EQUIPMENT.SHIELD) and s.id > 0 then
			return false
		end
	end
	return true
end

function Read.allowed(port: number): boolean
	local p = PORTS[port]
	return p ~= nil and CONFIG.ports[p.key] ~= false and p.level <= Read.sailing_level()
end

function Read.where(): Tile?
	if Sailing.is_aboard() then
		local boat = Sailing.boat()
		return if boat then { x = boat.x, y = boat.y } else nil
	end
	local p = game_state().position
	return if p and p.x and p.y then { x = p.x, y = p.y } else nil
end

function Read.nearest_port(at: Tile): (Port?, number)
	local best: Port? = nil
	local best_d = math.huge
	for _, port in pairs(PORTS) do
		local d = math.max(math.abs(port.plank.x - at.x), math.abs(port.plank.y - at.y))
		if d < best_d then
			best, best_d = port, d
		end
	end
	return best, best_d
end

function Read.here(): Port?
	local at = Read.where()
	if at == nil then
		return nil
	end
	local port, d = Read.nearest_port(at)
	return if d <= CONST.NEAR_PORT then port else nil
end

function Read.boat_at(port: Port): number?
	local last = Host.varbit(CONST.VARBIT.LAST_BOAT) or 0
	local found: number? = nil
	for slot = 1, CONST.VARBIT.BOATS do
		if Host.varbit(CONST.VARBIT.BOAT_PORT + (slot - 1) * CONST.VARBIT.BOAT_PORT_STRIDE) == port.index then
			if slot == last then
				return slot
			end
			found = found or slot
		end
	end
	return found
end

function Read.boat_port(): Port?
	local slot = Host.varbit(CONST.VARBIT.LAST_BOAT) or 0
	if slot < 1 then
		return nil
	end
	local index = Host.varbit(CONST.VARBIT.BOAT_PORT + (slot - 1) * CONST.VARBIT.BOAT_PORT_STRIDE)
	return if index then PORT_BY_INDEX[index] else nil
end

function Read.near(name: string, option: string, range: number?): Loc?
	local view = if Sailing.is_aboard() then 0 else nil
	local at = Read.where()
	local best: Loc? = nil
	local best_d = math.huge
	for _, loc in ipairs(Objects.find(name) or {}) do
		if loc.view == view then
			local shown = Host.loc_shown({ loc.id })
			local actions = shown and shown[1] and shown[1].actions or {}
			if table.find(actions, option) then
				local d = if at then Objects.distance(loc, at) else 0
				if d < best_d and d <= (range or math.huge) then
					best, best_d = loc, d
				end
			end
		end
	end
	return best
end

function Read.visible(group: number, child: number): Widget?
	local w = Host.widget(group, child)
	return if w and not w.hidden then w else nil
end

function Plan.distance(a: number, b: number): number
	if a == b then
		return 0
	end
	local pa, pb = PORTS[a].plank, PORTS[b].plank
	return math.sqrt((pa.x - pb.x) ^ 2 + (pa.y - pb.y) ^ 2) * CONST.PLAN.DETOUR
end

type Step = { task: Task, pickup: boolean, delivery: boolean }

function Plan.route(from: number, jobs: { Job }, extra: { Task }): ({ number }, number, number)
	local steps: { Step } = {}
	local xp = 0
	for _, job in ipairs(jobs) do
		table.insert(steps, { task = job.task, pickup = job.taken < job.task.qty, delivery = true })
		xp += job.task.xp
	end
	for _, task in ipairs(extra) do
		table.insert(steps, { task = task, pickup = true, delivery = true })
		xp += task.xp
	end
	local stops: { number } = {}
	local at, seconds = from, 0
	while true do
		local best: number? = nil
		local best_d = math.huge
		for _, step in ipairs(steps) do
			local port = if step.pickup then step.task.cargo elseif step.delivery then step.task.dest else nil
			if port then
				local d = Plan.distance(at, port)
				if d < best_d then
					best, best_d = port, d
				end
			end
		end
		if best == nil then
			break
		end
		local crates = 0
		for _, step in ipairs(steps) do
			if step.pickup and step.task.cargo == best then
				step.pickup = false
				crates += step.task.qty
			elseif not step.pickup and step.delivery and step.task.dest == best then
				step.delivery = false
				crates += step.task.qty
			end
		end
		seconds += best_d / CONST.PLAN.SPEED + CONST.PLAN.PORT_S + crates * CONST.PLAN.CRATE_S
		table.insert(stops, best)
		at = best
	end
	return stops, seconds, xp
end

function Plan.baseline_rate(): number
	local rates: { number } = {}
	for _, task in ipairs(TASKS) do
		if task.level <= Read.sailing_level() and Read.allowed(task.cargo) and Read.allowed(task.dest) then
			local seconds = Plan.distance(task.cargo, task.dest) / CONST.PLAN.SPEED
				+ 2 * (CONST.PLAN.PORT_S + task.qty * CONST.PLAN.CRATE_S)
			table.insert(rates, task.xp / seconds)
		end
	end
	table.sort(rates)
	return rates[math.ceil(#rates / 2)] or 0
end

function Plan.choose(here: number, jobs: { Job }, offers: { Offer }, free: number, room: number): { Offer }
	local count = math.min(#offers, CONST.PLAN.MAX_OFFERS)
	local best: { Offer } = {}
	local best_gain = 0
	local rate = Plan.baseline_rate()
	local _, base_seconds, base_xp = Plan.route(here, jobs, {})
	for mask = 1, 2 ^ count - 1 do
		local picked: { Offer } = {}
		local tasks: { Task } = {}
		local widgets: { [Widget]: boolean } = {}
		local twice = false
		local crates = 0
		for i = 1, count do
			if bit32.btest(mask, 2 ^ (i - 1)) then
				crates += offers[i].task.qty
				twice = twice or widgets[offers[i].widget] == true
				widgets[offers[i].widget] = true
				table.insert(picked, offers[i])
				table.insert(tasks, offers[i].task)
			end
		end
		if #picked <= free and crates <= room and not twice then
			local _, seconds, xp = Plan.route(here, jobs, tasks)
			local gain = (xp - base_xp) - rate * (seconds - base_seconds)
			if gain > best_gain then
				best, best_gain = picked, gain
			end
		end
	end
	return best
end

function Plan.next_board(here: number?): number?
	local from = if here then PORTS[here].plank else Read.where()
	local best: number? = nil
	local best_score = math.huge
	for port in pairs(HAS_BOARD) do
		if port ~= here and Read.allowed(port) and from then
			local plank = PORTS[port].plank
			local d = math.sqrt((plank.x - from.x) ^ 2 + (plank.y - from.y) ^ 2)
			local checked = S.board_checked[port]
			local score = d
				+ (if checked and time() - checked < CONST.BOARD_FRESH_MS then CONST.BOARD_SEEN_PENALTY else 0)
			if score < best_score then
				best, best_score = port, score
			end
		end
	end
	return best
end

function Game.wait(check: () -> boolean, timeout_ms: number?): boolean
	return Widgets.wait_for(check, timeout_ms or CONST.WAIT_MS, CONST.POLL_MS)
end

function Game.close_interfaces()
	if Toplevel.has_interface() then
		Toplevel.escape_clear()
	end
end

function Game.board_boat(): boolean
	if Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	local plank = Read.near(CONST.OBJECT.GANGPLANK, CONST.OPTION.BOARD, CONST.NEAR_PORT)
	if plank == nil then
		Log.log(NAME, "No gangplank to board the boat from here")
		return false
	end
	local at = Read.where()
	if at and math.max(math.abs(plank.x - at.x), math.abs(plank.y - at.y)) > CONST.PLANK_REACH then
		Walker.walk({ x = plank.x, y = plank.y })
	end
	local here = Read.here()
	local slot = here and Read.boat_at(here)
	local option = if slot == nil or slot == Host.varbit(CONST.VARBIT.LAST_BOAT)
		then CONST.OPTION.BOARD
		else CONST.OPTION.BOARD_PICK
	local since = (Chat.last_message() or { uid = 0 }).uid
	if
		Objects.interact(plank, option)
		and Game.wait(function(): boolean
			return Sailing.is_aboard() or Read.capsized(since) or BoatSelection.is_open("board")
		end, CONST.DISEMBARK_MS)
		and BoatSelection.is_open("board")
	then
		local boarded, why = BoatSelection.board(slot)
		if not boarded then
			Log.log(NAME, `Couldn't pick a boat to board: {why}`)
			BoatSelection.close()
		end
	end
	if Sailing.is_aboard() then
		Player.wait_idle(CONST.DISEMBARK_MS)
		return true
	end
	if Read.capsized(since) then
		Log.log(NAME, "The boat has capsized")
		S.capsized = true
		return false
	end
	Log.log(NAME, "Couldn't board the boat")
	return false
end

function Game.disembark(): boolean
	if not Sailing.is_aboard() then
		return true
	end
	Game.close_interfaces()
	for attempt = 1, 2 do
		local plank = Read.near(CONST.OBJECT.GANGPLANK, CONST.OPTION.DISEMBARK, CONST.NEAR_PORT)
		if plank == nil then
			local here = Read.here()
			if attempt == 1 and here then
				if not Read.carrying() or Game.stow() then
					Sailing.sail_to(here.plank, { arrive = CONST.ARRIVE, within = here.dock })
				end
				continue
			end
			Log.log(NAME, "No gangplank to disembark at")
			return false
		end
		if Objects.interact(plank, CONST.OPTION.DISEMBARK, false) then
			Game.wait(function(): boolean
				return not Sailing.is_aboard() or ChatOptions.contains(CONST.CHAT.DISEMBARK_ANYWAY)
			end, CONST.DISEMBARK_MS)
			if ChatOptions.contains(CONST.CHAT.DISEMBARK_ANYWAY) then
				ChatOptions.select(CONST.CHAT.DISEMBARK_ANYWAY)
				Game.wait(function(): boolean
					return not Sailing.is_aboard()
				end, CONST.DISEMBARK_MS)
			end
			if not Sailing.is_aboard() then
				Player.wait_idle(CONST.DISEMBARK_MS)
				return true
			end
		end
		if attempt == 1 then
			Log.log(NAME, "Too far from the gangplank; sailing closer")
			if not Read.carrying() or Game.stow() then
				Sailing.sail_to({ x = plank.x, y = plank.y }, { arrive = 1 })
			end
		end
	end
	return false
end

function Game.open_hold(): boolean
	if CargoHold.open() then
		return true
	end
	if not Sailing.is_under_way() then
		return false
	end
	Log.log(NAME, "Missed the hold on the moving boat; stopping it first")
	return Sailing.stop() and CargoHold.open()
end

function Game.withdraw(items: { [number]: boolean }): boolean?
	if not Game.board_boat() or not Game.open_hold() then
		return false
	end
	for item in pairs(items) do
		if (CargoHold.count(item) or 0) > 0 then
			local ok = CargoHold.withdraw(item, 1) and Game.wait(Read.carrying)
			CargoHold.close()
			return ok
		end
	end
	CargoHold.close()
	return nil
end

function Game.stow(): boolean
	if
		Game.board_boat()
		and CargoHold.deposit_held()
		and Game.wait(function(): boolean
			return not Read.carrying()
		end)
	then
		return true
	end
	Log.log(NAME, "Couldn't put the cargo in the hold")
	return false
end

function Read.crates_aboard(jobs: { Job }): number
	local crates = 0
	for _, job in ipairs(jobs) do
		crates += job.taken - job.delivered
	end
	return crates
end

function Read.crates_to_collect(jobs: { Job }): number
	local crates = 0
	for _, job in ipairs(jobs) do
		crates += job.task.qty - job.taken
	end
	return crates
end

function Read.hold_room(jobs: { Job }, kits: number): number
	local hold = S.hold
	if hold == nil then
		return math.huge
	end
	return hold.capacity - hold.other - Read.crates_aboard(jobs) - Read.crates_to_collect(jobs) - kits
end

function Game.check_hold(here: Port): boolean
	if Read.carrying() and not Game.stow() then
		return false
	end
	if not Game.board_boat() or not Game.open_hold() then
		return false
	end
	local loose = Inventory.count_ex(CONST.REPAIR.KIT) or 0
	local space = CargoHold.space() or 0
	if loose > 0 and space > 0 and not CargoHold.deposit(CONST.REPAIR.KIT, math.min(loose, space)) then
		Log.log(NAME, "Couldn't put the repair kits in the hold")
	end
	local kits = CargoHold.count(CONST.REPAIR.KIT) or 0
	local used, capacity = CargoHold.used(), CargoHold.capacity()
	CargoHold.close()
	if used == nil or capacity == nil then
		return false
	end
	local jobs = Read.jobs()
	local carried = if Read.carrying() then 1 else 0
	S.hold = {
		capacity = capacity,
		other = used + carried - Read.crates_aboard(jobs) - kits,
		kits = kits,
		visit = here.row,
	}
	return true
end

function Game.repair()
	local hp, max = SailingSidepanel.hp()
	if hp == nil or max == nil or max <= 0 then
		return
	end
	if hp >= max * CONST.REPAIR.UP_TO then
		if S.repairing then
			Log.log(NAME, `Repaired the boat ({hp}/{max} hp)`)
		end
		S.repairing, S.no_kits_warned = false, false
		return
	end
	if hp < max * CONST.REPAIR.BELOW and not S.repairing then
		S.repairing = true
		Log.log(NAME, `Repairing the boat ({hp}/{max} hp)`)
	end
	if not S.repairing then
		return
	end
	local store = SailingSidepanel.repair_hp()
	if store <= 0 then
		if not S.no_kits_warned then
			Log.log(NAME, "The boat needs repairs but there are no repair kits in the hold")
			S.no_kits_warned = true
		end
		return
	end
	local ordered = S.repair_ordered
	if ordered and store >= ordered.store and time() - ordered.at < CONST.REPAIR.ORDER_MS then
		return
	end
	S.repair_ordered = { at = time(), store = store }
	if SailingSidepanel.repair() and S.hold then
		S.hold.kits = math.max(0, S.hold.kits - 1)
	end
end

function Show.paint(ports: { Port })
	for _, port in ipairs(ports) do
		local d = port.dock
		local x1, y1, x2, y2 = d.x1 - 0.5, d.y1 - 0.5, d.x2 + 0.5, d.y2 + 0.5
		local corners = { { x = x1, y = y1 }, { x = x2, y = y1 }, { x = x2, y = y2 }, { x = x1, y = y2 } }
		for i, corner in ipairs(corners) do
			DebugDraw.line(corner, corners[i % #corners + 1], CONST.SHOW.AREA, 2)
		end
		DebugDraw.outline({ port.plank }, CONST.SHOW.PLANK, 2)
		local wright = CONST.SHIPWRIGHTS[port.name]
		if wright then
			DebugDraw.outline({ wright }, CONST.SHOW.SHIPWRIGHT, 2)
		end
	end
end

function Show.ports()
	if not DebugDraw.on() then
		return
	end
	local at = Read.where()
	local near: { Port } = {}
	local rows: { number } = {}
	for _, port in pairs(PORTS) do
		if at and math.max(math.abs(port.plank.x - at.x), math.abs(port.plank.y - at.y)) <= CONST.SHOW.RANGE then
			table.insert(near, port)
			table.insert(rows, port.row)
		end
	end
	table.sort(rows)
	local shown = table.concat(rows, ";")
	if shown == S.shown_ports then
		return
	end
	S.shown_ports = shown
	DebugDraw.set(CONST.SHOW.LAYER, function()
		Show.paint(near)
	end)
end

function Game.underway()
	Show.ports()
	local hp, max = Player.hitpoints()
	if hp and max and max > 0 and hp < S.voyage_hp and hp < max * CONST.ESCAPE_BELOW then
		Log.log(NAME, `The player is losing hitpoints at sea ({hp}/{max}); escaping the boat`)
		Sailing.escape()
		S.capsized = true
		return
	end
	Game.repair()
end

function Game.kits_to_buy(jobs: { Job }): number
	local hold = S.hold
	if hold == nil or hold.kits >= CONST.REPAIR.KEEP_MIN then
		return 0
	end
	local room = Read.hold_room(jobs, hold.kits)
	local wanted = math.max(CONST.REPAIR.KEEP_MIN - hold.kits, math.min(CONST.REPAIR.KEEP_MAX - hold.kits, room))
	return math.max(0, math.min(wanted, Inventory.free_slots() or 0))
end

function Game.travel(act: () -> boolean): boolean
	local start = Read.where()
	if start == nil or not act() then
		return false
	end
	local moved = Game.wait(function(): boolean
		local at = Read.where()
		return at ~= nil and math.max(math.abs(at.x - start.x), math.abs(at.y - start.y)) > CONST.SHIPYARD.MOVED
	end, CONST.SHIPYARD.TRAVEL_MS)
	Player.wait_idle(CONST.DISEMBARK_MS)
	return moved
end

function Read.capsized(since: number?): boolean
	local sank, fine = since or -1, since or -1
	for _, m in ipairs(Chat.messages() or {}) do
		if string.find(m.text, CONST.CHAT.CAPSIZED, 1, true) then
			sank = math.max(sank, m.uid)
		elseif
			string.find(m.text, CONST.CHAT.BOARDED, 1, true) or string.find(m.text, CONST.CHAT.RECOVERED, 1, true)
		then
			fine = math.max(fine, m.uid)
		end
	end
	return sank > fine
end

function Read.shipwright(): Npc?
	local found: Npc? = nil
	Game.wait(function(): boolean
		for _, npc in ipairs(Npcs.find() or {}) do
			if
				string.sub(npc.name, 1, #CONST.SHIPYARD.WRIGHT) == CONST.SHIPYARD.WRIGHT
				and npc.name ~= CONST.SHIPYARD.SELLER
			then
				found = npc
				return true
			end
		end
		return false
	end)
	return found
end

function Read.shipwright_port(from: Tile): Port?
	local best: Port? = nil
	local best_d = math.huge
	for _, port in pairs(PORTS) do
		local wright = CONST.SHIPWRIGHTS[port.name]
		if wright and not S.no_shipwright[port.row] and Read.allowed(port.row) then
			local d = math.max(math.abs(wright.x - from.x), math.abs(wright.y - from.y))
			if d < best_d then
				best, best_d = port, d
			end
		end
	end
	return best
end

function Read.picker_button(label: string?, action: string?): Widget?
	local picker = CONST.SHIPYARD.PICKER
	for _, w in ipairs(Host.widget_children(picker.GROUP, picker.RECENT) or {}) do
		if not w.hidden and (label == nil or w.text == label) and (action == nil or w.action == action) then
			return w
		end
	end
	return nil
end

function Game.take_coins(amount: number): boolean
	Log.log(NAME, `Taking {amount} coins from the bank`)
	if not Bankmain.open() then
		Log.log(NAME, "Couldn't open a bank")
		return false
	end
	local banked = Bankmain.count_ex(CONST.RECOVERY.COINS) or 0
	local took = banked >= amount and Bankmain.withdraw(CONST.RECOVERY.COINS, amount, false)
	if not took then
		Log.log(NAME, `The bank holds {banked} coins`)
	end
	Bankmain.close()
	return took
end

function Game.walk_to_boat(port: Port): boolean
	Log.log(NAME, `The boat is moored at {port.name}; walking there`)
	local ok, walked = pcall(Walker.walk, port.plank, nil)
	if ok and walked then
		return true
	end
	Log.log(NAME, `Couldn't walk to {port.name}: {walked}`)
	S.capsized = true
	return false
end

function Game.recover(): boolean
	if Sailing.is_aboard() then
		S.capsized = false
		return true
	end
	Game.close_interfaces()
	local here = Read.here()
	if here and not S.no_spare[here.row] and Read.boat_at(here) then
		Log.log(NAME, `Boarding the boat moored at {here.name} instead of recovering the capsized one`)
		if Game.board_boat() then
			S.capsized, S.hold = false, nil
			return true
		end
		S.no_spare[here.row] = true
		return false
	end
	local wright = if here and S.no_shipwright[here.row] then nil else Read.shipwright()
	if wright == nil then
		local at = Read.where()
		local port = if at then Read.shipwright_port(at) else nil
		if port == nil or at == nil then
			S.blocked = "the boat capsized and no shipwright can be reached to recover it"
			S.finished = true
			return false
		end
		Log.log(NAME, `Going to the shipwright at {port.name} to recover the boat`)
		local ok, walked = pcall(Walker.walk, CONST.SHIPWRIGHTS[port.name], nil)
		if not ok then
			Log.log(NAME, `Can't get to {port.name}: {walked}`)
			S.no_shipwright[port.row] = true
			return true
		end
		if not walked then
			return false
		end
		here = Read.here()
		wright = Read.shipwright()
	end
	if wright == nil then
		if here then
			S.no_shipwright[here.row] = true
		end
		Log.log(NAME, "No shipwright here to recover the boat")
		return false
	end
	local shipwright: Npc = wright
	local picker = CONST.SHIPYARD.PICKER
	if
		not (
			Npcs.interact(shipwright, CONST.RECOVERY.OPTION)
			and Game.wait(function(): boolean
				return Read.visible(picker.GROUP, picker.RECENT) ~= nil
			end)
		)
	then
		Log.log(NAME, "The shipwright here didn't offer to recover the boat")
		if here then
			S.no_shipwright[here.row] = true
		end
		return false
	end
	local button = Read.picker_button(nil, CONST.RECOVERY.BUTTON)
	if button == nil then
		Game.close_interfaces()
		Log.log(NAME, "The boat doesn't need recovering")
		S.capsized = false
		return true
	end
	local cost = tonumber((string.gsub(button.text or "", "%D", ""))) or 0
	local coins = Inventory.count_ex(CONST.RECOVERY.COINS) or 0
	if coins < cost then
		Game.close_interfaces()
		if not S.took_coins and Game.take_coins(cost - coins) then
			S.took_coins = true
			return true
		end
		S.blocked = `the boat capsized and recovering it costs {cost} coins, but only {coins} are carried`
		S.finished = true
		return false
	end
	local since = (Chat.last_message() or { uid = 0 }).uid
	if not Interact.with(button, CONST.RECOVERY.BUTTON, nil, false) then
		return false
	end
	local recovered = Game.wait(function(): boolean
		if ChatOptions.contains_continue() then
			ChatOptions.continue_chat()
		end
		for _, m in ipairs(Chat.new_messages(since) or {}) do
			if string.find(m.text, CONST.CHAT.RECOVERED, 1, true) then
				return true
			end
		end
		return false
	end, CONST.RECOVERY.WAIT_MS)
	Game.close_interfaces()
	if not recovered then
		Log.log(NAME, "Couldn't recover the boat")
		return false
	end
	Log.log(NAME, `Recovered the boat for {cost} coins`)
	S.took_coins = false
	S.capsized, S.hold = false, nil
	return true
end

function Game.restock(amount: number): boolean
	if not Game.disembark() then
		return false
	end
	local here = Read.here()
	local wright = Read.shipwright()
	local post = if here then CONST.SHIPWRIGHTS[here.name] else nil
	if wright == nil and post then
		local ok, walked = pcall(Walker.walk, post, nil)
		if ok and walked then
			wright = Read.shipwright()
		end
	end
	local at = Read.where()
	if wright == nil or at == nil then
		Log.log(NAME, `No shipwright at {here and here.name or "this port"} to reach the Shipyard`)
		if here then
			S.no_shipwright[here.row] = true
		end
		return false
	end
	local picker = CONST.SHIPYARD.PICKER
	local shipwright: Npc = wright
	local reached = Game.travel(function(): boolean
		local function picked(): boolean
			return Read.visible(picker.GROUP, picker.RECENT) ~= nil
		end
		if
			not (
				Npcs.interact(shipwright, CONST.SHIPYARD.CUSTOMISE)
				and Game.wait(function(): boolean
					return picked() or BankpinKeypad.is_open()
				end)
			)
		then
			return false
		end
		if BankpinKeypad.is_open() then
			local pin = BankpinKeypad.enter()
			if pin ~= "entered" then
				Log.log(NAME, `The Shipyard asks for the bank PIN, which couldn't be entered ({pin})`)
				S.no_kits_for_sale = true
				return false
			end
			if not Game.wait(picked) then
				return false
			end
		end
		local button = Read.picker_button(picker.BUTTON, nil)
		return button ~= nil and (Interact.with(button, picker.BUTTON, nil, false))
	end)
	if not reached then
		Game.close_interfaces()
		Log.log(NAME, "Couldn't get to the Shipyard")
		return false
	end
	local bought = 0
	local seb = Npcs.nearest(CONST.SHIPYARD.SELLER, Read.where() or at)
	if seb and Shopmain.open(seb) then
		bought = Shopmain.buy(CONST.REPAIR.KIT, amount)
		Shopmain.close()
	end
	Log.log(NAME, `Bought {bought} repair kits at the Shipyard`)
	if bought == 0 then
		S.no_kits_for_sale = true
	end
	S.hold = nil
	local portal = Objects.find(CONST.SHIPYARD.PORTAL)
	if
		not (
			portal
			and portal[1]
			and Game.travel(function(): boolean
				return Objects.interact(portal[1], CONST.SHIPYARD.EXIT)
			end)
		)
	then
		Log.log(NAME, "Couldn't leave the Shipyard")
		S.blocked = "stuck at the Shipyard"
		S.finished = true
		return false
	end
	return true
end

function Game.ledger(option: string): Loc?
	if not Game.disembark() then
		return nil
	end
	return Read.near(CONST.OBJECT.LEDGER, option, CONST.NEAR_PORT)
end

function Game.deliver(): boolean
	local ledger = Game.ledger(CONST.OPTION.DEPOSIT)
	if ledger == nil then
		Log.log(NAME, "No ledger table takes this cargo")
		return false
	end
	if
		not (
			Objects.interact(ledger, CONST.OPTION.DEPOSIT)
			and Game.wait(function(): boolean
				return not Read.carrying()
			end)
		)
	then
		Log.log(NAME, "Couldn't hand the cargo to the ledger")
		return false
	end
	return true
end

function Game.pick_up(job: Job): boolean
	local ledger = Game.ledger(CONST.OPTION.TAKE)
	if ledger == nil then
		Log.log(NAME, "No ledger table hands out cargo here")
		return false
	end
	if not Objects.interact(ledger, CONST.OPTION.TAKE) then
		Log.log(NAME, "Couldn't take cargo from the ledger")
		return false
	end
	Game.wait(function(): boolean
		return Read.carrying() or ChatOptions.get() ~= nil
	end)
	if not Read.carrying() and ChatOptions.get() ~= nil then
		local item = Host.item_name(job.task.item) or job.task.name
		if not ChatOptions.select(item) then
			Log.log(NAME, `The ledger asked which cargo, and {item} isn't an option`)
			return false
		end
		Game.wait(Read.carrying)
	end
	return Read.carrying()
end

function Game.read_offers(here: number): { Offer }
	local offers: { Offer } = {}
	local jobs = Read.jobs()
	local held: { [number]: boolean } = {}
	for _, job in ipairs(jobs) do
		held[job.task.id] = true
	end
	for _, w in ipairs(Host.widget_children(CONST.BOARD.GROUP, CONST.BOARD.OFFERS) or {}) do
		if not w.hidden and w.action == CONST.BOARD.SELECT and w.name then
			local name = string.gsub(w.name, "<[^>]*>", "")
			for _, task in ipairs(TASKS) do
				if
					task.board == here
					and task.name == name
					and not held[task.id]
					and task.level <= Read.sailing_level()
					and Read.allowed(task.cargo)
					and Read.allowed(task.dest)
				then
					table.insert(offers, { task = task, widget = w })
				end
			end
		end
	end
	return offers
end

function Game.accept(offer: Offer): boolean
	if not Interact.with(offer.widget, CONST.BOARD.SELECT, nil, false) then
		return false
	end
	if not Game.wait(function(): boolean
		return Read.visible(CONST.INFO.GROUP, CONST.INFO.ACCEPT) ~= nil
	end) then
		return false
	end
	local info = Read.visible(CONST.INFO.GROUP, CONST.INFO.TEXT)
	local text = info and info.text or ""
	local task = offer.task
	local matches = string.find(text, `Location: {PORTS[task.cargo].name}`, 1, true) ~= nil
		and string.find(text, `Destination: {PORTS[task.dest].name}`, 1, true) ~= nil
		and string.find(text, `Quantity: {task.qty}`, 1, true) ~= nil
	local button = if matches
		then Read.visible(CONST.INFO.GROUP, CONST.INFO.ACCEPT)
		else Read.visible(CONST.INFO.GROUP, CONST.INFO.BACK)
	if button == nil then
		return false
	end
	local before = #Read.jobs()
	Interact.with(button, if matches then CONST.INFO.ACCEPT_OPTION else CONST.INFO.BACK_OPTION, nil, false)
	if not matches then
		Log.log(NAME, `{task.name} on the board isn't the one expected; skipped: {string.gsub(text, "<[^>]*>", " ")}`)
		return false
	end
	return Game.wait(function(): boolean
		return #Read.jobs() > before
	end)
end

function Game.take_tasks(here: Port): boolean
	S.board_checked[here.row] = time()
	S.visit_checked = true
	if not Game.disembark() then
		return false
	end
	local board = Read.near(CONST.OBJECT.BOARD, CONST.OPTION.INSPECT, CONST.NEAR_PORT)
	if board == nil then
		Log.log(NAME, `No notice board found at {here.name}`)
		return false
	end
	if
		not (
			Objects.interact(board, CONST.OPTION.INSPECT)
			and Game.wait(function(): boolean
				return Read.visible(CONST.BOARD.GROUP, CONST.BOARD.OFFERS) ~= nil
			end)
		)
	then
		Log.log(NAME, "Couldn't read the notice board")
		return false
	end
	local jobs, free = Read.jobs()
	local offers = Game.read_offers(here.row)
	local chosen = Plan.choose(
		here.row,
		jobs,
		offers,
		free,
		Read.hold_room(jobs, math.max(S.hold and S.hold.kits or 0, CONST.REPAIR.KEEP_MIN))
	)
	if #chosen == 0 then
		Log.log(NAME, `Nothing worth taking on the {here.name} board ({#offers} offers for this account)`)
	end
	for _, pick in ipairs(chosen) do
		for _, offer in ipairs(Game.read_offers(here.row)) do
			if offer.task.id == pick.task.id then
				if Game.accept(offer) then
					Log.log(NAME, `Took {offer.task.name} ({offer.task.xp} xp)`)
				end
				sleep(Random.int(400, 900))
				break
			end
		end
	end
	Game.close_interfaces()
	return true
end

function Read.bag_slot(): number?
	for _, s in ipairs(Inventory.items() or {}) do
		local name = s.name and string.lower(s.name)
		for _, bag in ipairs(CONST.BAGS) do
			if name and string.find(name, bag, 1, true) then
				return s.slot
			end
		end
	end
	return nil
end

function Game.open_bag(slot: number): boolean
	local before = Inventory.count_used() or 0
	local name = (Inventory.item(slot) or { name = "reward bag" }).name
	if
		not Inventory.interact_slot(slot, nil)
		or not Game.wait(function(): boolean
			local s = Inventory.item(slot)
			return s == nil or s.name ~= name or (Inventory.count_used() or 0) ~= before
		end)
	then
		Log.log(NAME, `Couldn't open the {name}`)
		return false
	end
	Log.log(NAME, `Opened the {name}`)
	return true
end

function Game.bank(port: Port): boolean
	if not Game.disembark() then
		return false
	end
	Log.log(NAME, `{Inventory.count_used()} inventory slots used; banking everything but coins`)
	if not Bankmain.open() then
		Log.log(NAME, "Couldn't open a bank")
		return false
	end
	local deposited = Bankmain.deposit_different(CONST.KEEP)
	Bankmain.close()
	if not deposited then
		Log.log(NAME, "Couldn't deposit the inventory")
		return false
	end
	local ok, walked = pcall(Walker.walk, port.plank, nil)
	if not (ok and walked) then
		Log.log(NAME, `Couldn't walk back to the {port.name} gangplank`)
		return false
	end
	return true
end

function Game.repair_before_sailing()
	local hp, max = SailingSidepanel.hp()
	if hp == nil or max == nil or max <= 0 or hp >= max * CONST.REPAIR.SAIL_ABOVE then
		return
	end
	Log.log(NAME, `Repairing before sailing ({hp}/{max} hp)`)
	S.repairing = true
	local deadline = time() + CONST.REPAIR.BEFORE_SAILING_MS
	while time() < deadline do
		Game.repair()
		local now = SailingSidepanel.hp()
		if now and now >= max * CONST.REPAIR.SAIL_ABOVE then
			Log.log(NAME, `Repaired enough to sail ({now}/{max} hp)`)
			return
		end
		if SailingSidepanel.repair_hp() <= 0 then
			break
		end
		sleep(Random.int(600, 1200))
	end
	Log.log(NAME, `Sailing with the boat at {SailingSidepanel.hp() or hp}/{max} hp`)
end

function Game.sail(port: Port): boolean
	if Read.carrying() and not Game.stow() then
		return false
	end
	if not Game.board_boat() then
		return false
	end
	Game.repair_before_sailing()
	Game.repair()
	Log.log(NAME, `Sailing to {port.name}`)
	S.visit = nil
	S.voyage_hp = Player.hitpoints() or 0
	local sailed, blocked = Sailing.sail_to(
		port.plank,
		{ arrive = CONST.ARRIVE, within = port.dock, underway = Game.underway, stop = false }
	)
	if blocked then
		Log.log(NAME, `Can't sail to {port.name}: {blocked}`)
		S.blocked = `can't sail to {port.name}: {blocked}`
		S.finished = true
	end
	return sailed
end

function Game.count_finished(jobs: { Job })
	local held: { [number]: boolean } = {}
	for _, job in ipairs(jobs) do
		held[job.task.id] = true
	end
	for id in pairs(S.held) do
		if not held[id] then
			stats.tasks += 1
			Log.log(NAME, `Finished {TASK_BY_ID[id].name} ({stats.tasks} so far)`)
		end
	end
	S.held = held
end

function Game.step(): boolean
	Show.ports()
	local here = Read.here()
	local jobs, free = Read.jobs()
	Game.count_finished(jobs)
	if here and S.visit ~= here.row then
		S.visit, S.visit_checked = here.row, false
	end
	if not S.capsized and not Sailing.is_aboard() then
		local moored = Read.boat_port()
		local at = Read.where()
		if Read.capsized() or moored == nil then
			Log.log(NAME, "The boat is lost; recovering it")
			S.capsized = true
		elseif
			at and math.max(math.abs(moored.plank.x - at.x), math.abs(moored.plank.y - at.y)) > CONST.START_RANGE
		then
			return Game.walk_to_boat(moored)
		end
	end
	if S.capsized then
		return Game.recover()
	end
	local docked = here or Read.boat_port()
	if S.hold == nil and docked then
		return Game.check_hold(docked)
	end
	if here and Sailing.is_aboard() and S.hold and S.hold.visit ~= here.row then
		return Game.check_hold(here)
	end
	if Sailing.is_aboard() then
		Game.repair()
	end
	local kits = Game.kits_to_buy(jobs)
	if here and kits > 0 and not S.no_kits_for_sale and not S.no_shipwright[here.row] and not Read.carrying() then
		return Game.restock(kits)
	end
	local board_due = here ~= nil and free > 0 and HAS_BOARD[here.row] == true and not S.visit_checked
	if here and board_due and not Sailing.is_aboard() then
		return Game.take_tasks(here)
	end
	if Read.carrying() then
		local item = Read.held_item()
		for _, job in ipairs(jobs) do
			if job.task.item == item and here and job.task.dest == here.row then
				return Game.deliver()
			end
		end
		return Game.stow()
	end
	local bag = Read.bag_slot()
	if bag then
		return Game.open_bag(bag)
	end
	if here and (Inventory.count_used() or 0) >= CONST.BANK_AT then
		return Game.bank(here)
	end
	if here then
		local drop: { [number]: boolean } = {}
		local any = false
		for _, job in ipairs(jobs) do
			if job.task.dest == here.row and job.taken > job.delivered then
				drop[job.task.item], any = true, true
			end
		end
		if any then
			local withdrew = Game.withdraw(drop)
			if withdrew ~= nil then
				return withdrew
			end
		end
		if board_due then
			return Game.take_tasks(here)
		end
		for _, job in ipairs(jobs) do
			if job.task.cargo == here.row and job.taken < job.task.qty then
				return Game.pick_up(job)
			end
		end
	end
	local from = here or Read.nearest_port(Read.where() or PORTS[8587].plank)
	if S.hold and S.hold.kits == 0 and kits > 0 and not S.no_kits_for_sale and from then
		local shipwright = Read.shipwright_port(from.plank)
		if shipwright and (here == nil or shipwright.row ~= here.row) then
			Log.log(NAME, `No repair kits in the hold; sailing to {shipwright.name} to buy some first`)
			return Game.sail(shipwright)
		end
	end
	local target: number? = nil
	if #jobs > 0 and from then
		for _, stop in ipairs((Plan.route(from.row, jobs, {}))) do
			if here == nil or stop ~= here.row then
				target = stop
				break
			end
		end
	end
	if target == nil then
		target = Plan.next_board(here and here.row)
	end
	if target == nil then
		S.blocked = "no port with a notice board is allowed"
		S.finished = true
		return false
	end
	return Game.sail(PORTS[target])
end

function Read.current_tick(state: ClientState): number
	return state.tick_count or time() // 600
end

function Read.scene_loading(s: ClientState): boolean
	return s.game_state == GameState.LOADING or s.game_state == GameState.HOPPING
end

function Game.apply_settings(values: { [string]: any })
	CONFIG.max_tasks = values.max_tasks or CONFIG.max_tasks
	if type(values.ports) == "table" then
		CONFIG.ports = values.ports
	end
end

function Game.poll_settings()
	local values = Host.form_update()
	if values then
		Game.apply_settings(values)
		Log.log(NAME, "Settings updated")
	end
end

function Game.sign_in(): boolean
	Log.log(NAME, "Logging in")
	if not Login.sign_in() then
		Log.log(NAME, "Login failed")
		sleep(5000)
		return false
	end
	return true
end

function Game.ensure_logged_in(s: ClientState): boolean
	if s.game_state == GameState.LOGGED_IN and s.position ~= nil then
		return true
	end
	if Read.scene_loading(s) then
		sleep(100)
		return false
	end
	return Game.sign_in()
end

function Game.setup_antiban()
	Biometrics.setup_player()
	local MINUTE, SECOND = Antiban.MINUTE, Antiban.SECOND
	AntibanTasks.skills = { "Sailing" }
	Antiban.add_task(AntibanTasks.handle_randoms, 30 * SECOND, 0.33)
	Antiban.add_task(AntibanTasks.random_mouse_task, 8 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.lose_focus, 10 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.random_game_tab_task, 12 * MINUTE, 0.33)
	Antiban.add_task(AntibanTasks.hover_skills, 18 * MINUTE, 0.33)
	Antiban.add_async_task(AntibanTasks.small_random_mouse, 40 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.random_tab, 60 * SECOND, 0.4, "outside")
	Antiban.add_async_task(AntibanTasks.hover_skills, 100 * SECOND, 0.4, "outside")
	Antiban.sync_config()
end

function Read.worn(slot: number): boolean
	for _, s in ipairs(Host.item_container(CONST.EQUIPMENT.INV) or {}) do
		if s.slot == slot and s.id > 0 then
			return true
		end
	end
	return false
end

function Game.free_hands(): boolean
	for _, slot in ipairs({ CONST.EQUIPMENT.WEAPON, CONST.EQUIPMENT.SHIELD }) do
		if Read.worn(slot) then
			if
				(Inventory.free_slots() or 0) < 1
				or not Wornitems.remove(slot)
				or not Game.wait(function(): boolean
					return not Read.worn(slot)
				end)
			then
				return false
			end
		end
	end
	Log.log(NAME, "Took off the weapon and shield to carry cargo")
	return true
end

function Game.check_start(): string?
	if not Read.hands_free() and not Game.free_hands() then
		return "couldn't take off your weapon and shield: cargo needs both hands"
	end
	if (Inventory.free_slots() or 0) < 1 then
		return "make room in the inventory for the reward bags"
	end
	if Sailing.is_aboard() then
		return nil
	end
	if Read.capsized() then
		S.capsized = true
		return nil
	end
	local at = Read.where()
	local port = if at then Read.nearest_port(at) else nil
	if
		at == nil
		or port == nil
		or Read.boat_at(port) == nil
		or math.max(math.abs(port.plank.x - at.x), math.abs(port.plank.y - at.y)) > CONST.START_RANGE
	then
		return "start aboard your boat or at the port where it's docked"
	end
	return nil
end

function Game.setup(): boolean
	while true do
		local state = game_state()
		if Game.ensure_logged_in(state) then
			break
		end
		sleep(100)
	end
	if not Read.load_data() then
		S.blocked = "couldn't read the port tasks from the game's cache"
		return false
	end
	local problem = Game.check_start()
	if problem then
		Log.log(NAME, `Can't start: {problem}`)
		S.blocked = problem
		return false
	end
	for _, job in ipairs((Read.jobs())) do
		S.held[job.task.id] = true
	end
	Game.setup_antiban()
	return true
end

function Loop.watch_progress(s: ClientState)
	StatsReport.update(report, s.skills)
	local xp = Stats.total_experience(s.skills) or S.last_xp
	if xp > S.last_xp then
		S.last_progress_at = time()
	end
	S.last_xp = xp
end

function Loop.report_counters()
	local key = `{stats.tasks}/{stats.failures}`
	if key == CONST.REPORT.counters_key then
		return
	end
	CONST.REPORT.counters_key = key
	Host.report_counters({
		{ id = "tasks", label = "Tasks", value = stats.tasks },
		{ id = "failures", label = "Failures", value = stats.failures },
	})
end

function Loop.check_timeouts()
	local t = CONFIG.timeouts
	local reason: string? = nil
	if time() - S.last_progress_at >= t.idle_minutes * 60000 then
		reason = `no xp for {t.idle_minutes} minutes`
	elseif S.failures_in_row >= t.max_failures then
		reason = `{S.failures_in_row} failures in a row`
	elseif (Inventory.free_slots() or 1) < 1 then
		reason = "the inventory is full"
	elseif CONFIG.max_tasks > 0 and stats.tasks >= CONFIG.max_tasks then
		Log.log(NAME, `Finished {CONFIG.max_tasks} tasks, stopping`)
		S.finished = true
		return
	end
	if reason then
		Log.log(NAME, `Stopping: {reason}`)
		S.blocked = reason
		S.finished = true
	end
end

function Loop.antiban_began()
	S.antiban_began_at = time()
end

function Loop.antiban_ended()
	S.last_progress_at += time() - S.antiban_began_at
end

Handler.step = function()
	if Game.step() then
		S.failures_in_row = 0
	else
		S.failures_in_row += 1
		stats.failures += 1
		Game.close_interfaces()
		sleep(Random.int(600, 1400))
	end
	Antiban.do_antiban()
end

function Loop.wrap_up()
	if S.blocked then
		Handoff.blocked(S.blocked)
	else
		Handoff.done()
	end
end

function Loop.run()
	Game.apply_settings(Host.settings())
	Log.log(NAME, `{NAME} started`)
	if not Game.setup() then
		Loop.wrap_up()
		return
	end
	Log.log(NAME, `{#TASKS} courier tasks known`)
	S.last_progress_at, S.failures_in_row = time(), 0
	Antiban.on_start_task, Antiban.on_finish_task = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_break, Antiban.on_finish_break = Loop.antiban_began, Loop.antiban_ended
	Antiban.on_start_sleep, Antiban.on_finish_sleep = Loop.antiban_began, Loop.antiban_ended
	while not S.finished do
		if Handoff.finishing() then
			break
		end
		Game.poll_settings()
		local s = game_state()
		if not Game.ensure_logged_in(s) then
			continue
		end
		Loop.watch_progress(s)
		Loop.report_counters()
		Loop.check_timeouts()
		if S.finished then
			break
		end
		Handler.step()
		Antiban.do_async_tasks("outside")
		sleep(Random.int(60, 140))
	end
	Loop.wrap_up()
	Log.log(NAME, "Done")
end

Loop.run()
