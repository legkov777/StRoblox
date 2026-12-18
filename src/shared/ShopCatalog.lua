-- ShopCatalog: общий каталог товаров для сервера и клиента.
-- Куда: ReplicatedStorage -> ModuleScript с именем ShopCatalog.
-- Цены здесь — единственный источник: сервер берёт цену только отсюда, клиент только показывает.
--
-- Виды товаров:
--   item       — вещь: покупается один раз, лежит в сумке, её можно взять в руку
--   consumable — расходник: копится стопкой (до max), тратится по одному (съесть, выпить, применить)
--   look       — внешность: покупается один раз, надевается в свой слот (head, face, back…)
--
-- Как добавить товар: допиши строку в ITEMS. id — латиницей, менять его потом нельзя (он в сохранениях).
-- Внешний вид — список деталей в SHAPES: { форма или nil, размер, цвет, высота, сдвиг по X }.

local Catalog = {}

Catalog.KINDS = {
	item = { name = "Вещь", order = 2 },
	consumable = { name = "Расходник", order = 1 },
	look = { name = "Внешность", order = 3 },
}

Catalog.SLOTS = { head = "Голова" } -- куда надевается внешность; этап 3 добавит причёски

local CYL = Enum.PartType.Cylinder
local RED, WHITE, BUN = Color3.fromRGB(200, 30, 35), Color3.fromRGB(245, 245, 245), Color3.fromRGB(214, 150, 80)
local rgb = Color3.fromRGB

-- детали: [1] форма (nil — брусок), [2] размер, [3] цвет, [4] высота центра, [5] сдвиг вбок
Catalog.SHAPES = {
	burger = {
		{ CYL, Vector3.new(0.35, 1.7, 1.7), BUN, 0.18 }, { CYL, Vector3.new(0.14, 1.85, 1.85), rgb(90, 170, 60), 0.42 },
		{ CYL, Vector3.new(0.3, 1.75, 1.75), rgb(95, 55, 35), 0.63 }, { nil, Vector3.new(1.5, 0.1, 1.5), rgb(255, 200, 50), 0.83 },
		{ CYL, Vector3.new(0.3, 1.75, 1.75), BUN, 1.02 }, { CYL, Vector3.new(0.2, 1.35, 1.35), BUN, 1.26 },
	},
	fries = {
		{ nil, Vector3.new(1.2, 1.1, 0.7), RED, 0.55 }, { nil, Vector3.new(0.18, 1.3, 0.18), rgb(255, 215, 80), 1.1, -0.42 },
		{ nil, Vector3.new(0.18, 1.5, 0.18), rgb(255, 205, 70), 1.15, -0.2 }, { nil, Vector3.new(0.18, 1.35, 0.18), rgb(255, 220, 95), 1.15, 0.02 },
		{ nil, Vector3.new(0.18, 1.55, 0.18), rgb(255, 205, 70), 1.1, 0.23 }, { nil, Vector3.new(0.18, 1.25, 0.18), rgb(255, 215, 80), 1.1, 0.44 },
	},
	cola = {
		{ CYL, Vector3.new(1.5, 0.95, 0.95), RED, 0.75 }, { CYL, Vector3.new(0.14, 1.08, 1.08), WHITE, 1.55 },
		{ CYL, Vector3.new(0.9, 0.14, 0.14), WHITE, 1.95, 0.15 },
	},
	kvass = { -- кружка с пеной
		{ CYL, Vector3.new(1.2, 1.1, 1.1), rgb(120, 62, 24), 0.6 }, { CYL, Vector3.new(0.35, 1.2, 1.2), rgb(250, 244, 228), 1.35 },
		{ nil, Vector3.new(0.15, 0.8, 0.2), rgb(230, 225, 215), 0.65, 0.75 },
	},
	lemonade = { -- бутылка лимонада с трубочкой
		{ CYL, Vector3.new(1.2, 0.8, 0.8), rgb(250, 215, 70), 0.6 }, { CYL, Vector3.new(0.6, 0.35, 0.35), rgb(250, 225, 110), 1.45 },
		{ CYL, Vector3.new(0.4, 0.82, 0.82), rgb(90, 170, 60), 0.65 }, { CYL, Vector3.new(0.7, 0.12, 0.12), RED, 2, 0.05 },
	},
	coffee = { -- бумажный стакан с крышкой
		{ CYL, Vector3.new(1.3, 0.85, 0.85), rgb(245, 240, 230), 0.65 }, { CYL, Vector3.new(0.35, 0.75, 0.75), rgb(150, 100, 60), 0.75 },
		{ CYL, Vector3.new(0.2, 0.95, 0.95), rgb(60, 40, 30), 1.38 },
	},
	-- продуктовый
	bread = { { nil, Vector3.new(1.8, 0.8, 0.9), rgb(196, 140, 70), 0.4 }, { nil, Vector3.new(1.5, 0.12, 0.6), rgb(224, 176, 104), 0.84 } },
	burek = { { CYL, Vector3.new(0.5, 1.7, 1.7), rgb(225, 175, 95), 0.25 }, { CYL, Vector3.new(0.12, 1.2, 1.2), rgb(242, 204, 128), 0.55 } },
	chocolate = { { nil, Vector3.new(1.3, 0.18, 0.7), rgb(90, 50, 30), 0.1 }, { nil, Vector3.new(0.6, 0.2, 0.72), rgb(120, 50, 150), 0.1 } },
	apple = { { Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), rgb(200, 30, 30), 0.45 }, { nil, Vector3.new(0.1, 0.3, 0.1), rgb(90, 60, 30), 0.98 },
		{ Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), rgb(90, 170, 60), 0.45, 1.1 } },
	banana = { { nil, Vector3.new(1.4, 0.35, 0.35), rgb(250, 220, 60), 0.2 }, { nil, Vector3.new(1.3, 0.35, 0.35), rgb(250, 225, 80), 0.5, 0.1 },
		{ nil, Vector3.new(0.2, 0.2, 0.2), rgb(90, 60, 30), 0.35, -0.75 } },
	milk = { { nil, Vector3.new(0.8, 1.5, 0.8), WHITE, 0.75 }, { nil, Vector3.new(0.82, 0.45, 0.82), rgb(40, 110, 200), 1.0 },
		{ nil, Vector3.new(0.8, 0.3, 0.4), WHITE, 1.65 } },
	juice = { { nil, Vector3.new(0.7, 1.2, 0.5), rgb(255, 150, 40), 0.6 }, { nil, Vector3.new(0.06, 0.5, 0.06), WHITE, 1.4, 0.2 } },
	water = { { CYL, Vector3.new(1.6, 0.6, 0.6), rgb(150, 200, 240), 0.8 }, { CYL, Vector3.new(0.3, 0.3, 0.3), rgb(40, 90, 200), 1.75 } },
	cheese = { { nil, Vector3.new(1.4, 0.7, 1), rgb(250, 205, 70), 0.35 }, { nil, Vector3.new(0.3, 0.08, 0.3), rgb(230, 180, 50), 0.72, 0.3 } },
	sausage = { { nil, Vector3.new(1.8, 0.5, 0.5), rgb(150, 50, 40), 0.25 }, { nil, Vector3.new(0.1, 0.52, 0.52), WHITE, 0.25, 0.9 } },
	mug_bruno = { -- пустая сувенирная кружка бара
		{ CYL, Vector3.new(1.3, 1.15, 1.15), rgb(28, 120, 118), 0.65 }, { CYL, Vector3.new(0.12, 1.2, 1.2), rgb(255, 210, 60), 1.2 },
		{ nil, Vector3.new(0.16, 0.85, 0.22), rgb(28, 120, 118), 0.65, 0.78 },
	},
	cap_burger = { -- кепка: тулья и козырёк (козырёк смотрит вперёд, по -Z)
		{ nil, Vector3.new(1.25, 0.55, 1.25), RED, 0 }, { nil, Vector3.new(1.25, 0.12, 0.75), rgb(255, 200, 50), -0.22, 0, -0.95 },
	},
	bandana_bruno = { -- бандана: полоса вокруг головы и узел сзади
		{ nil, Vector3.new(1.3, 0.35, 1.3), rgb(28, 120, 118), 0 }, { nil, Vector3.new(0.4, 0.4, 0.3), rgb(255, 210, 60), -0.1, 0, 0.75 },
	},
}

-- price — сколько стоит в магазине; heal — сколько здоровья даёт расходник; max — сколько можно носить
-- shops — где продаётся (id прилавков); slot — для внешности; hand — вещь можно взять в руку
Catalog.ITEMS = {
	burger = { name = "Бургер", kind = "consumable", icon = "🍔", price = 15, heal = 45, max = 20, shops = { "cafe" },
		desc = "Горячий бургер. Возвращает 45 здоровья." },
	fries = { name = "Картошка", kind = "consumable", icon = "🍟", price = 10, heal = 30, max = 20, shops = { "cafe", "bar", "airport" },
		desc = "Картошка фри. Возвращает 30 здоровья." },
	cola = { name = "Кола", kind = "consumable", icon = "🥤", price = 6, heal = 20, max = 20, shops = { "cafe", "airport" },
		desc = "Холодная кола. Возвращает 20 здоровья." },
	lemonade = { name = "Лимонад", kind = "consumable", icon = "🍋", price = 12, heal = 35, max = 20, shops = { "bar" },
		desc = "Лимонад Бруно Бара. Возвращает 35 здоровья." },
	coffee = { name = "Кофе", kind = "consumable", icon = "☕", price = 9, heal = 20, max = 20, shops = { "airport" },
		desc = "Кофе в кафе «Взлёт» городского аэропорта. Возвращает 20 здоровья." },
	kvass = { name = "Квас", kind = "consumable", icon = "🥤", price = 8, heal = 25, max = 20, shops = { "bar" },
		desc = "Квас из бочки. Возвращает 25 здоровья." },

	-- продуктовый: дешевле кафе, но сытнее на доллар — еду берут с собой
	bread = { name = "Хлеб", kind = "consumable", icon = "🍞", price = 4, heal = 20, max = 20, shops = { "grocery" },
		desc = "Свежий хлеб. Возвращает 20 здоровья." },
	burek = { name = "Бурек", kind = "consumable", icon = "🥧", price = 8, heal = 35, max = 20, shops = { "grocery" },
		desc = "Горячий бурек с сыром. Возвращает 35 здоровья." },
	chocolate = { name = "Шоколадка", kind = "consumable", icon = "🍫", price = 5, heal = 15, max = 20, shops = { "grocery" },
		desc = "Плитка шоколада. Возвращает 15 здоровья." },
	apple = { name = "Яблоки", kind = "consumable", icon = "🍎", price = 3, heal = 12, max = 20, shops = { "grocery" },
		desc = "Пара яблок. Возвращает 12 здоровья." },
	banana = { name = "Бананы", kind = "consumable", icon = "🍌", price = 4, heal = 15, max = 20, shops = { "grocery" },
		desc = "Связка бананов. Возвращает 15 здоровья." },
	milk = { name = "Молоко", kind = "consumable", icon = "🥛", price = 5, heal = 18, max = 20, shops = { "grocery" },
		desc = "Пакет молока. Возвращает 18 здоровья." },
	juice = { name = "Сок", kind = "consumable", icon = "🧃", price = 5, heal = 18, max = 20, shops = { "grocery" },
		desc = "Апельсиновый сок. Возвращает 18 здоровья." },
	water = { name = "Вода", kind = "consumable", icon = "💧", price = 2, heal = 8, max = 20, shops = { "grocery" },
		desc = "Бутылка воды. Возвращает 8 здоровья." },
	cheese = { name = "Сыр", kind = "consumable", icon = "🧀", price = 10, heal = 35, max = 20, shops = { "grocery" },
		desc = "Кусок сыра. Возвращает 35 здоровья." },
	sausage = { name = "Колбаса", kind = "consumable", icon = "🌭", price = 12, heal = 40, max = 20, shops = { "grocery" },
		desc = "Палка колбасы. Возвращает 40 здоровья." },

	mug_bruno = { name = "Кружка Бруно", kind = "item", icon = "🏆", price = 60, max = 1, hand = true, shops = { "bar" },
		desc = "Сувенир Бруно Бара. Можно взять в руку и показать друзьям." },

	cap_burger = { name = "Кепка бургерной", kind = "look", icon = "🧢", price = 80, max = 1, slot = "head", shops = { "cafe" },
		desc = "Красная кепка с жёлтым козырьком." },
	bandana_bruno = { name = "Бандана Бруно", kind = "look", icon = "🎀", price = 70, max = 1, slot = "head", shops = { "bar" },
		desc = "Бирюзовая бандана с жёлтым узлом." },
}

function Catalog.get(id)
	return type(id) == "string" and Catalog.ITEMS[id] or nil
end

-- товары одного прилавка в порядке объявления в списке ids (или все, у кого shops содержит shop)
function Catalog.forShop(shop)
	local list = {}
	for id, it in pairs(Catalog.ITEMS) do
		if table.find(it.shops or {}, shop) then table.insert(list, id) end
	end
	table.sort(list, function(a, b)
		local ka, kb = Catalog.KINDS[Catalog.ITEMS[a].kind].order, Catalog.KINDS[Catalog.ITEMS[b].kind].order
		if ka ~= kb then return ka < kb end
		return Catalog.ITEMS[a].price < Catalog.ITEMS[b].price
	end)
	return list
end

-- сколько штук можно держать в сумке
function Catalog.maxOf(id)
	local it = Catalog.get(id)
	if not it then return 0 end
	return it.max or (it.kind == "consumable" and 20 or 1)
end

-- собрать модель товара из деталей. hand/head — к чему приварить (тогда модель не заякорена)
function Catalog.build(id, cf, attach)
	local shape = Catalog.SHAPES[id]
	if not shape then return nil end
	local m = Instance.new("Model")
	m.Name = "Item_" .. id
	local first
	for _, d in ipairs(shape) do
		local q = Instance.new("Part")
		q.Size, q.Color, q.Material = d[2], d[3], Enum.Material.SmoothPlastic
		q.CFrame = cf * CFrame.new(d[5] or 0, d[4], d[6] or 0)
		if d[1] then
			q.Shape = d[1]
			q.CFrame = q.CFrame * CFrame.Angles(0, 0, math.rad(90))
		end
		q.CanCollide, q.CanQuery, q.CanTouch, q.Massless = false, false, false, true
		q.Anchored = attach == nil
		q.Parent = m
		first = first or q
		if attach then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = attach, q
			w.Parent = q
		end
	end
	m.PrimaryPart = first
	return m
end

return Catalog
