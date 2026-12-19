-- ShopService: сумка игрока (инвентарь), покупки и общий прилавок продавца.
-- Куда: ServerScriptService -> ModuleScript с именем ShopService.
--
-- Кто чем занимается:
--   FlyCrashServer — деньги и DataStore. Вызывает Shop.bind(...) один раз, Shop.load(p, saved.inv) при входе,
--                    кладёт Shop.dump(p) в сохранение и зовёт Shop.drop(p) при выходе.
--   OutbreakServer — бургерная и бар: ставят прилавки через Shop.stand{...}, едят через Shop.eat(p, id).
--   Этапы 2–6 (мебель, техника, аптека, рынок) берут Shop.give / Shop.take / Shop.count.
--
-- Правила:
--   * цену берём только из ShopCatalog; клиент шлёт лишь id товара;
--   * списание денег и выдача товара идут подряд, без ожиданий между ними: в памяти и в сохранении они всегда вместе;
--   * один игрок — одна покупка за раз, повторное нажатие на тот же товар в течение 0,6 с не считается.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("ShopCatalog", 60))
local Net = ReplicatedStorage:WaitForChild("FlyCrash", 60)

local Shop = {}
Shop.Catalog = Catalog

local CFG = {
	SAVE_EVERY = 6,     -- сек: как часто сбрасывать изменения сумки в DataStore (вместе с деньгами)
	REPEAT_GAP = 0.6,   -- сек: повторная покупка того же товара раньше — это двойное нажатие
	CALL_GAP = 0.15,    -- сек: не чаще одного запроса окна «Мои вещи»
	EAT_SEC = 3,        -- сколько длится еда
	KEEP_UNKNOWN = 200, -- сколько неизвестных товаров (из будущих версий) хранить нетронутыми
}

local hooks = {}              -- money, save, toast, spend, cart
local bags = {}               -- [player] = { c = { [id] = штук }, w = { [слот] = id }, ready = true }
local dirty = {}              -- [player] = true — есть несохранённые изменения
local lastBuy = {}            -- [player] = { id, время }
local lastCall = {}           -- [player] = время последнего запроса с клиента
local eating = {}             -- [player] = true, пока ест
local holding = {}            -- [player] = { id, model } — вещь в руке
local worn = {}               -- [player] = { [слот] = model }
local charCon = {}            -- [player] = подписка на CharacterAdded
local training, lastTrain = {}, {} -- тренировки в спортзале: идёт сейчас / когда закончил

local event = Net:FindFirstChild("Inventory") or Instance.new("RemoteEvent")
event.Name = "Inventory"
event.Parent = Net

---------------------------------------------------------------- служебное
local function toast(p, text)
	if hooks.toast and p.Parent then pcall(hooks.toast, p, text) end
end

local function markDirty(p)
	dirty[p] = true
end

local function push(p) -- отправить игроку состояние сумки
	local b = bags[p]
	if not b or not p.Parent then return end
	local c = {}
	for id, n in pairs(b.c) do
		if Catalog.get(id) and n > 0 then c[id] = n end
	end
	local w = {}
	for slot, id in pairs(b.w) do w[slot] = id end
	event:FireClient(p, "state", { c = c, w = w, h = holding[p] and holding[p].id or nil, e = eating[p] == true })
end

local function alive(p)
	local ch = p.Character
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then return nil end
	return ch, h
end

local function handOf(ch) return ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm")) end

---------------------------------------------------------------- внешность и вещь в руке
local function clearWorn(p)
	for _, m in pairs(worn[p] or {}) do
		if m.Parent then m:Destroy() end
	end
	worn[p] = {}
end

local function applyLooks(p)
	clearWorn(p)
	local b = bags[p]
	local ch = p.Character
	local head = ch and ch:FindFirstChild("Head")
	if not b or not head then return end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	local r6 = hum and hum.RigType == Enum.HumanoidRigType.R6
	local k = r6 and 1.05 or math.clamp(head.Size.Y / 1.2, 0.6, 2.5) -- голова R6 — деталь 2×1×1, а видна как 1,25
	for slot, id in pairs(b.w) do
		local shape = Catalog.SHAPES[id]
		if slot == "head" and shape then
			local top = head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.12 * k, 0)
			local m = Instance.new("Model")
			m.Name = "Look_" .. id
			for _, d in ipairs(shape) do
				local q = Instance.new("Part")
				q.Size, q.Color, q.Material = d[2] * k, d[3], Enum.Material.SmoothPlastic
				q.CFrame = top * CFrame.new((d[5] or 0) * k, d[4] * k, (d[6] or 0) * k)
				if d[1] then
					q.Shape = d[1]
					q.CFrame = q.CFrame * CFrame.Angles(0, 0, math.rad(90))
				end
				q.CanCollide, q.CanQuery, q.CanTouch, q.Massless, q.Anchored = false, false, false, true, false
				local wc = Instance.new("WeldConstraint")
				wc.Part0, wc.Part1 = head, q
				wc.Parent = q
				q.Parent = m
			end
			m.Parent = ch
			worn[p][slot] = m
		end
	end
end

local function setHolding(p, id)
	local h = holding[p]
	if h and h.model and h.model.Parent then h.model:Destroy() end
	holding[p] = nil
	local ch = id and alive(p)
	local hand = ch and handOf(ch)
	if id and hand then
		local m = Catalog.build(id, hand.CFrame * CFrame.new(0, -0.5, -0.5) * CFrame.Angles(math.rad(-90), 0, 0), hand)
		if m then
			m.Parent = ch
			holding[p] = { id = id, model = m, ch = ch }
		end
	end
	if p.Parent then p:SetAttribute("FCInvHold", holding[p] and id or nil) end
end

---------------------------------------------------------------- загрузка и сохранение
-- saved — то, что лежало в DataStore в поле inv (или nil у старых сохранений: тогда сумка пустая)
function Shop.load(p, saved)
	local b = { c = {}, w = {}, extra = 0 }
	if type(saved) == "table" then
		local unknown = 0
		for id, n in pairs(type(saved.c) == "table" and saved.c or {}) do
			n = math.floor(tonumber(n) or 0)
			if type(id) == "string" and n > 0 then
				if Catalog.get(id) then
					b.c[id] = math.min(n, Catalog.maxOf(id))
				elseif unknown < CFG.KEEP_UNKNOWN then -- товар из новой версии, которой нет на этом сервере: не теряем
					b.c[id] = n
					unknown += 1
				end
			end
		end
		for slot, id in pairs(type(saved.w) == "table" and saved.w or {}) do
			local it = Catalog.get(id)
			if type(slot) == "string" and it and it.kind == "look" and it.slot == slot and (b.c[id] or 0) > 0 then
				b.w[slot] = id
			end
		end
	end
	-- сила, выносливость, сытость (0..100) и холодильник дома
	local fit = type(saved) == "table" and type(saved.fit) == "table" and saved.fit or {}
	local function num(v, d) v = tonumber(v) return v and math.clamp(v, 0, 100) or d end
	b.fit = { s = num(fit.s, 0), e = num(fit.e, 0), f = num(fit.f, 80) }
	b.fr = {}
	for id, n in pairs(type(saved) == "table" and type(saved.fr) == "table" and saved.fr or {}) do
		n = math.floor(tonumber(n) or 0)
		if type(id) == "string" and n > 0 and Catalog.get(id) then b.fr[id] = math.min(n, 200) end
	end
	b.ready = true
	bags[p] = b
	local cnt = 0
	for _, v in pairs(b.c) do cnt += v end
	print(("FlyCrash: магазины: сумка %s загружена, вещей %d"):format(p.Name, cnt))
	if charCon[p] then charCon[p]:Disconnect() end
	charCon[p] = p.CharacterAdded:Connect(function(ch)
		ch:WaitForChild("Head", 10)
		task.wait(0.3)
		if bags[p] then applyLooks(p) end
		setHolding(p, nil)
		if Shop.showLife then Shop.showLife(p) end
	end)
	task.defer(function() if Shop.showLife then Shop.showLife(p) end end)
	if p.Character then task.spawn(applyLooks, p) end
	push(p)
end

-- что положить в DataStore. nil — сумка не загрузилась, старое поле трогать нельзя
function Shop.dump(p)
	local b = bags[p]
	if not b or not b.ready then return nil end
	local c, w = {}, {}
	for id, n in pairs(b.c) do
		if n > 0 then c[id] = n end
	end
	for slot, id in pairs(b.w) do w[slot] = id end
	dirty[p] = nil
	local f, fr = b.fit, {}
	for id, n in pairs(b.fr or {}) do
		if n > 0 then fr[id] = n end
	end
	local function r1(v) return math.floor(v * 10 + 0.5) / 10 end
	return { v = 1, c = c, w = w, fit = f and { s = r1(f.s), e = r1(f.e), f = r1(f.f) } or nil, fr = fr }
end

function Shop.drop(p)
	setHolding(p, nil)
	clearWorn(p)
	if charCon[p] then charCon[p]:Disconnect() end
	bags[p], dirty[p], lastBuy[p], lastCall[p], eating[p], holding[p], worn[p], charCon[p] = nil, nil, nil, nil, nil, nil, nil, nil
	training[p], lastTrain[p] = nil, nil
end

-- hooks: { money = function(p) -> IntValue, save = function(p), toast = function(p, text) }
function Shop.bind(h)
	hooks = h or {}
end

---------------------------------------------------------------- сумка для других модулей
function Shop.ready(p) return bags[p] ~= nil and bags[p].ready == true end
function Shop.count(p, id)
	local b = bags[p]
	return b and b.c[id] or 0
end
function Shop.isEating(p) return eating[p] == true end
function Shop.holding(p) return holding[p] and holding[p].id or nil end

-- положить n штук (награда, подарок). Возвращает, сколько влезло
function Shop.give(p, id, n)
	local b = bags[p]
	if not b or not b.ready or not Catalog.get(id) then return 0 end
	n = math.floor(tonumber(n) or 1)
	local room = Catalog.maxOf(id) - (b.c[id] or 0)
	n = math.clamp(n, 0, room)
	if n > 0 then
		b.c[id] = (b.c[id] or 0) + n
		markDirty(p)
		push(p)
	end
	return n
end

-- забрать n штук. false — столько нет (ничего не забрано)
function Shop.take(p, id, n)
	local b = bags[p]
	n = math.floor(tonumber(n) or 1)
	if not b or not b.ready or n < 1 or (b.c[id] or 0) < n then return false end
	b.c[id] -= n
	if b.c[id] <= 0 then
		b.c[id] = nil
		for slot, w in pairs(b.w) do
			if w == id then b.w[slot] = nil end
		end
		if holding[p] and holding[p].id == id then setHolding(p, nil) end
		applyLooks(p)
	end
	markDirty(p)
	push(p)
	return true
end

---------------------------------------------------------------- съесть: еда в руке, три укуса, здоровье частями
function Shop.eat(p, id)
	local it = Catalog.get(id)
	local ch, h = alive(p)
	if not it or not ch or eating[p] then return false end
	eating[p] = true
	setHolding(p, nil)
	push(p)
	local hand = handOf(ch)
	local f = hand and Catalog.build(id, hand.CFrame * CFrame.new(0, -0.5, -0.5) * CFrame.Angles(math.rad(-90), 0, 0), hand)
	if f then f.Parent = ch end
	local track
	pcall(function()
		local a = Instance.new("Animation")
		a.AnimationId = "rbxassetid://507768375" -- рука с предметом
		track = (h:FindFirstChildOfClass("Animator") or h):LoadAnimation(a)
		track:Play(0.2)
	end)
	local heal = it.heal or 0
	for k = 1, 3 do
		task.wait(CFG.EAT_SEC / 3)
		if not ch.Parent or h.Health <= 0 then break end
		h.Health = math.min(h.MaxHealth, h.Health + heal / 3)
		if f and f.Parent and k < 3 then -- откусил: сверху вниз
			local kids = f:GetChildren()
			for i = 1, math.ceil(#kids / 3) do
				if kids[#kids - i + 1] then kids[#kids - i + 1]:Destroy() end
			end
		end
	end
	if f then f:Destroy() end
	if track then pcall(function() track:Stop(0.2) end) end
	eating[p] = nil
	local b = bags[p]
	if b and b.fit then -- поел — сытость растёт
		b.fit.f = math.min(100, b.fit.f + heal * 0.5)
		markDirty(p)
		Shop.showLife(p)
	end
	push(p)
	return true
end

---------------------------------------------------------------- применить вещь из сумки
function Shop.use(p, id)
	local b = bags[p]
	local it = Catalog.get(id)
	if not b or not b.ready or not it or (b.c[id] or 0) < 1 then return false end
	if it.kind == "consumable" then
		if eating[p] then toast(p, "Сначала доешь") return false end
		if not alive(p) then return false end
		if not Shop.take(p, id, 1) then return false end -- сначала списали, потом эффект: выход посреди еды не вернёт штуку
		task.spawn(Shop.eat, p, id)
		return true
	elseif it.kind == "look" then
		local slot = it.slot or "head"
		if b.w[slot] == id then
			b.w[slot] = nil
			toast(p, "Снято: " .. it.name)
		else
			b.w[slot] = id
			toast(p, "Надето: " .. it.name)
		end
		applyLooks(p)
		markDirty(p)
		push(p)
		return true
	elseif it.kind == "item" then
		if not it.hand then toast(p, "Эту вещь можно только хранить") return false end
		if eating[p] then return false end
		setHolding(p, holding[p] and holding[p].id == id and nil or id)
		push(p)
		return true
	end
	return false
end

---------------------------------------------------------------- покупка
-- shop — id прилавка (товар должен там продаваться); how = "now" — сразу съесть или надеть, иначе в сумку
function Shop.buy(p, id, shop, how)
	local it = Catalog.get(id)
	local b = bags[p]
	if not it or typeof(p) ~= "Instance" or not p.Parent then return false end
	if shop and not table.find(it.shops or {}, shop) then return false end
	if not b or not b.ready then toast(p, "Сумка ещё загружается, попробуй через пару секунд") return false end
	local now = os.clock()
	local lb = lastBuy[p]
	if lb and lb[1] == id and now - lb[2] < CFG.REPEAT_GAP then return false end -- двойное нажатие
	lastBuy[p] = { id, now }
	local have = b.c[id] or 0
	if have >= Catalog.maxOf(id) then
		if it.kind == "consumable" then
			toast(p, ("В сумке уже %d × %s — больше не унести"):format(have, it.name))
		else
			toast(p, it.name .. " уже есть в сумке")
		end
		return false
	end
	local m = hooks.money and hooks.money(p)
	if not m then toast(p, "Магазин ещё открывается") return false end
	if m.Value < it.price then
		toast(p, "Не хватает денег: нужно $" .. it.price)
		return false
	end
	-- без ожиданий: списали и выдали одним шагом
	m.Value -= it.price
	b.c[id] = have + 1
	markDirty(p)
	if hooks.spend then pcall(hooks.spend, p, it.price, it.name) end
	if how == "now" and it.kind == "consumable" and not eating[p] and alive(p) then
		Shop.use(p, id)
	elseif how == "now" and it.kind == "look" then
		b.w[it.slot or "head"] = id
		applyLooks(p)
		toast(p, "Надето: " .. it.name .. ". Снять — в «Мои вещи»")
		push(p)
	else
		toast(p, it.name .. " — в сумке. Открой «Мои вещи»")
		push(p)
	end
	return true
end

---------------------------------------------------------------- сила, выносливость, сытость
-- Атрибуты игрока: FCStr, FCSta, FCFood (0..100), FCWalk — скорость шага. Сила 60+ валит зомби с одного удара (OutbreakServer).
-- Выносливость прибавляет скорость шага (до +8). Сытость тает со временем и на тренировках; на нуле здоровье понемногу уходит.
local LIFE = { TICK = 120, HUNGRY = 35, STARVE_HP = 3, TRAIN_CD = 6, TRAIN_SEC = 5, TRAIN_FOOD = 3, WALK = 16, FRIDGE_MAX = 80 }
function Shop.showLife(p)
	local b = bags[p]
	local f = b and b.fit
	if not f or not p.Parent then return end
	p:SetAttribute("FCStr", math.floor(f.s))
	p:SetAttribute("FCSta", math.floor(f.e))
	p:SetAttribute("FCFood", math.floor(f.f))
	local speed = LIFE.WALK + math.floor(f.e * 0.08) - (f.f <= 0 and 4 or 0)
	local was = p:GetAttribute("FCWalk")
	p:SetAttribute("FCWalk", speed)
	local _, h = alive(p)
	if h and not h.SeatPart and not training[p] and (h.WalkSpeed == LIFE.WALK or h.WalkSpeed == was) then h.WalkSpeed = speed end
end
local ANIM = { run = "rbxassetid://913376220", bag = "rbxassetid://522635514" }
-- тренировка: kind = "run" (выносливость) или "lift" / "bag" (сила); cf — куда поставить игрока
function Shop.train(p, kind, cf)
	local b = bags[p]
	local f = b and b.fit
	local ch, h = alive(p)
	if not f or not ch or h.SeatPart or training[p] or eating[p] then return end
	if os.clock() - (lastTrain[p] or -99) < LIFE.TRAIN_CD then toast(p, "Отдышись пару секунд") return end
	if f.f < 10 then toast(p, "Слишком голодный для тренировки. Поешь") return end
	training[p] = true
	setHolding(p, nil)
	local root = ch:FindFirstChild("HumanoidRootPart")
	if cf and root then ch:PivotTo(cf) end
	if root then root.Anchored = true end
	local track
	if ANIM[kind] then
		pcall(function()
			local a = Instance.new("Animation")
			a.AnimationId = ANIM[kind]
			track = (h:FindFirstChildOfClass("Animator") or h):LoadAnimation(a)
			track.Looped = true
			track:Play(0.2)
		end)
	end
	toast(p, kind == "run" and "Бежим…" or kind == "bag" and "Бьём грушу…" or "Жмём штангу…")
	task.wait(LIFE.TRAIN_SEC)
	if track then pcall(function() track:Stop(0.2) end) end
	if root and root.Parent then root.Anchored = false end
	training[p], lastTrain[p] = nil, os.clock()
	if not alive(p) or not bags[p] then return end
	local key = kind == "run" and "e" or "s"
	local gain = math.max(0.5, 3 * (1 - f[key] / 110))
	f[key] = math.min(100, f[key] + gain)
	f.f = math.max(0, f.f - LIFE.TRAIN_FOOD)
	markDirty(p)
	Shop.showLife(p)
	toast(p, ("%s: %d/100 (+%.1f) · сытость %d%%"):format(key == "e" and "Выносливость" or "Сила", math.floor(f[key]), gain, math.floor(f.f)))
	if key == "s" and f.s >= 60 and f.s - gain < 60 then toast(p, "Сила 60! Теперь зомби падает с одного удара") end
end
-- голод: раз в 120 секунд сытость −1 (от 100 до 0 — ~3.3 часа); предупреждение с 35%
task.spawn(function()
	while true do
		task.wait(LIFE.TICK)
		for p, b in pairs(bags) do
			local f = b.fit
			local _, h = alive(p)
			if f and b.ready and h and p:GetAttribute("FCInLobby") ~= true then
				local was = f.f
				f.f = math.max(0, f.f - 1)
				if f.f <= 0 then
					if h.Health > 25 then h:TakeDamage(LIFE.STARVE_HP) end
					if was > 0 then toast(p, "Критический голод: здоровье уходит. Беги к еде!") end
				elseif was > LIFE.HUNGRY and f.f <= LIFE.HUNGRY then
					toast(p, "Проголодался. Стрелка ведёт к Макдоналдсу, Бруно или продуктам")
				end
				if math.floor(was / 5) ~= math.floor(f.f / 5) then markDirty(p) end
				Shop.showLife(p)
			end
		end
	end
end)


local function fridgeTotal(b)
	local n = 0
	for _, k in pairs(b and b.fr or {}) do n += k end
	return n
end

local function nearOwnFridge(p)
	local ch = p.Character
	local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
	if not root then return false end
	local cott = workspace:FindFirstChild("Cottages")
	if not cott then return false end
	for _, house in ipairs(cott:GetChildren()) do
		if house:GetAttribute("FCOwner") == p.UserId then
			for _, q in ipairs(house:GetDescendants()) do
				if q.Name == "Fridge" and q:IsA("BasePart") then
					if (q.Position - root.Position).Magnitude <= 16 then
						return true
					end
				end
			end
		end
	end
	return false
end

local function fridgeSnapshot(p)
	local b = bags[p]
	local fr, bag = {}, {}
	if b and b.ready then
		for id, n in pairs(b.fr or {}) do
			if n > 0 and Catalog.get(id) then fr[id] = n end
		end
		for id, n in pairs(b.c or {}) do
			local it = Catalog.get(id)
			if it and it.kind == "consumable" and n > 0 then bag[id] = n end
		end
	end
	return { fr = fr, bag = bag, total = fridgeTotal(b), max = LIFE.FRIDGE_MAX }
end

function Shop.fridgePush(p)
	if p and p.Parent then
		event:FireClient(p, "fridge", fridgeSnapshot(p))
	end
end

function Shop.fridgeOpen(p)
	local b = bags[p]
	if not b or not b.ready then toast(p, "Сумка ещё загружается, попробуй через пару секунд") return end
	if not nearOwnFridge(p) then toast(p, "Подойди к своему холодильнику") return end
	Shop.fridgePush(p)
end

function Shop.fridgeMove(p, dir, id, count)
	local b = bags[p]
	if not b or not b.ready then return end
	if not nearOwnFridge(p) then toast(p, "Подойди к своему холодильнику") return end
	local it = type(id) == "string" and Catalog.get(id)
	if not it or it.kind ~= "consumable" then return end
	count = math.floor(tonumber(count) or 1)
	if count < 1 then count = 1 end
	if dir == "put" then
		local have = b.c[id] or 0
		local room = LIFE.FRIDGE_MAX - fridgeTotal(b)
		local k = math.min(count, have, math.max(room, 0))
		if k <= 0 then
			toast(p, have <= 0 and "Этой еды нет в сумке" or "Холодильник полон")
			Shop.fridgePush(p)
			return
		end
		b.c[id] = have - k > 0 and have - k or nil
		b.fr[id] = (b.fr[id] or 0) + k
		markDirty(p)
		push(p)
		Shop.fridgePush(p)
		return
	end
	if dir == "take" then
		local have = b.fr[id] or 0
		local room = Catalog.maxOf(id) - (b.c[id] or 0)
		local k = math.min(count, have, math.max(room, 0))
		if k <= 0 then
			toast(p, have <= 0 and "Этой еды нет в холодильнике" or "В сумке нет места для этой еды")
			Shop.fridgePush(p)
			return
		end
		b.fr[id] = have - k > 0 and have - k or nil
		b.c[id] = (b.c[id] or 0) + k
		markDirty(p)
		push(p)
		Shop.fridgePush(p)
	end
end

---------------------------------------------------------------- холодильник: еда из сумки хранится дома (общий на все твои дома)
function Shop.fridgePut(p)
	local b = bags[p]
	if not b or not b.ready then return end
	local total, moved = 0, 0
	for _, n in pairs(b.fr) do total += n end
	for id, n in pairs(b.c) do
		local it = Catalog.get(id)
		if it and it.kind == "consumable" and n > 0 then
			local k = math.min(n, LIFE.FRIDGE_MAX - total)
			if k > 0 then
				b.c[id] = n - k > 0 and n - k or nil
				b.fr[id] = (b.fr[id] or 0) + k
				total += k
				moved += k
			end
		end
	end
	if moved == 0 then
		toast(p, total >= LIFE.FRIDGE_MAX and "Холодильник полон" or "В сумке нет еды. Купи в продуктовом")
		return
	end
	markDirty(p)
	push(p)
	toast(p, ("Положил в холодильник %d шт. Всего там %d"):format(moved, total))
end
function Shop.fridgeTake(p)
	local b = bags[p]
	if not b or not b.ready then return end
	local moved, left = 0, 0
	for id, n in pairs(b.fr) do
		local room = Catalog.maxOf(id) - (b.c[id] or 0)
		local k = math.clamp(n, 0, room)
		if k > 0 then
			b.c[id] = (b.c[id] or 0) + k
			b.fr[id] = n - k > 0 and n - k or nil
			moved += k
		end
		left += n - k
	end
	if moved == 0 then
		toast(p, left > 0 and "Сумка полна — сначала съешь что-нибудь" or "Холодильник пуст. Купи еду в продуктовом и положи сюда")
		return
	end
	markDirty(p)
	push(p)
	toast(p, ("Взял из холодильника %d шт.%s Еда — в «Моих вещах»"):format(moved, left > 0 and (" Осталось " .. left .. ".") or ""))
end
function Shop.fridgeCount(p)
	local b, n = bags[p], 0
	for _, k in pairs(b and b.fr or {}) do n += k end
	return n
end

---------------------------------------------------------------- касса: оплатить корзину целиком (продуктовый)
-- cart = { [id] = штук }, все товары должны продаваться в shop. Списание и выдача — одним шагом, без ожиданий.
-- Возвращает true, сумма — или false, причина
function Shop.checkout(p, cart, shop)
	local b = bags[p]
	if typeof(p) ~= "Instance" or not p.Parent then return false, "игрок вышел" end
	if not b or not b.ready then return false, "сумка ещё загружается, попробуй через пару секунд" end
	local total, n = 0, 0
	for id, k in pairs(cart) do
		local it = Catalog.get(id)
		if not it or (shop and not table.find(it.shops or {}, shop)) or type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
			return false, "в корзине чужой товар"
		end
		if (b.c[id] or 0) + k > Catalog.maxOf(id) then
			return false, ("%s: в сумке нет места (максимум %d)"):format(it.name, Catalog.maxOf(id))
		end
		total += it.price * k
		n += k
	end
	if n == 0 then return false, "корзина пуста" end
	local m = hooks.money and hooks.money(p)
	if not m then return false, "касса ещё открывается" end
	if m.Value < total then return false, "не хватает денег: нужно $" .. total end
	m.Value -= total
	for id, k in pairs(cart) do b.c[id] = (b.c[id] or 0) + k end
	markDirty(p)
	push(p)
	if hooks.spend then pcall(hooks.spend, p, total, "Касса") end
	return true, total
end

-- заплатить игроку за работу (кассир и т. п.)
function Shop.pay(p, amount)
	local m = hooks.money and hooks.money(p)
	amount = math.floor(tonumber(amount) or 0)
	if not m or amount <= 0 then return false end
	m.Value += amount
	markDirty(p)
	return true
end

function Shop.say(p, text) toast(p, text) end
function Shop.cart(p, name, extra)
	if hooks.cart and p and p.Parent then pcall(hooks.cart, p, name, extra) end
end

---------------------------------------------------------------- прилавок: товар, табличка с ценой и кнопки «купить»
-- o = { part = деталь для кнопок, id = товар, shop = id прилавка,
--       hold = значение атрибута Hold у кнопок (для BotRace), canBuy = function(p) -> можно ли сейчас, dist = 8 }
function Shop.stand(o)
	local it = Catalog.get(o.id)
	assert(it and o.part, "Shop.stand: нет товара или детали")
	local prompts = {}
	local function add(action, how, key, pad)
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "Buy_" .. how
		pr.ObjectText = it.name .. (it.heal and (" · +" .. it.heal .. " здоровья") or "")
		pr.ActionText = action .. " · $" .. it.price
		pr.MaxActivationDistance, pr.RequiresLineOfSight = o.dist or 8, false
		if key then pr.KeyboardKeyCode = key end
		if pad then pr.GamepadKeyCode = pad end
		if o.hold then pr:SetAttribute("Hold", o.hold) end
		pr:SetAttribute("ShopItem", o.id)
		pr.Parent = o.part
		pr.Triggered:Connect(function(p)
			if o.canBuy and not o.canBuy(p) then return end
			Shop.buy(p, o.id, o.shop, how)
		end)
		table.insert(prompts, pr)
	end
	if not o.quiet then print(("FlyCrash: магазины: прилавок «%s» — %s, $%d"):format(o.shop or "?", it.name, it.price)) end
	if it.kind == "consumable" then
		add("Съесть сразу", "now")
		add("В сумку", "bag", Enum.KeyCode.C, Enum.KeyCode.ButtonY)
	elseif it.kind == "look" then
		add("Купить и надеть", "now")
	else
		add("Купить", "bag")
	end
	return prompts
end

---------------------------------------------------------------- окно «Мои вещи»: запросы с клиента
event.OnServerEvent:Connect(function(p, action, id)
	local now = os.clock()
	if now - (lastCall[p] or 0) < CFG.CALL_GAP then return end
	lastCall[p] = now
	if action == "get" then
		push(p)
	elseif action == "use" and type(id) == "string" then
		Shop.use(p, id)
	elseif action == "hide" then -- убрать вещь из руки
		setHolding(p, nil)
		push(p)
	elseif action == "fridge" then
		Shop.fridgeOpen(p)
	elseif action == "fridgePut" and type(id) == "string" then
		Shop.fridgeMove(p, "put", id, 1)
	elseif action == "fridgeTake" and type(id) == "string" then
		Shop.fridgeMove(p, "take", id, 1)
	end
end)

-- вещь в руке пропадает, если игрок сел в транспорт или умер
task.spawn(function()
	while true do
		task.wait(0.5)
		for p, h in pairs(holding) do
			local ch, hum = alive(p)
			if not ch or ch ~= h.ch or hum.SeatPart then setHolding(p, nil) push(p) end
		end
	end
end)

-- изменения сумки сохраняются вместе с деньгами, не чаще раза в SAVE_EVERY секунд
task.spawn(function()
	while true do
		task.wait(CFG.SAVE_EVERY)
		for p in pairs(dirty) do
			dirty[p] = nil
			if p.Parent and hooks.save then task.spawn(hooks.save, p) end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	lastBuy[p], lastCall[p] = nil, nil
end)

local n = 0
for _ in pairs(Catalog.ITEMS) do n += 1 end
print(("FlyCrash: магазины: ShopService загружен, товаров в каталоге %d"):format(n))
return Shop
