# Использование: python3 tools/patch_place.py ПоследнийРейс_v188.rbxlx ПоследнийРейс_v190.rbxlx .
# Работает с .rbxlx (Studio: File → Save to File As → .rbxlx).
# Текстовая правка .rbxlx: заменить Source у скриптов и добавить новые модули. Остальной файл не трогается.
import re, sys, uuid
src_path, dst_path, repo = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src_path, encoding='utf-8', newline='').read()

def cdata(text):
    return '<![CDATA[' + text.replace(']]>', ']]]]><![CDATA[>') + ']]>'

def find_item_by_name(cls, name, service):
    # все Item нужного класса с этим именем; оставить те, что внутри сервиса
    hits = []
    for m in re.finditer(r'<string name="Name">' + re.escape(name) + r'</string>', s):
        start = s.rfind('<Item class="', 0, m.start())
        if not s.startswith(f'<Item class="{cls}"', start):
            continue
        hits.append(start)
    svc = s.find(f'<Item class="{service}"')
    assert svc >= 0, service
    # сервис закрывается там, где начинается следующий сервис верхнего уровня: берём ближайший по позиции хит после svc
    hits = [h for h in hits if h > svc]
    return hits

def replace_source(cls, name, service, text):
    global s
    hits = find_item_by_name(cls, name, service)
    assert len(hits) >= 1, (name, hits)
    start = hits[0]
    props_end = s.find('</Properties>', start)
    a = s.find('<ProtectedString name="Source">', start)
    assert 0 <= a < props_end, name
    b = s.find('</ProtectedString>', a)
    s = s[:a] + '<ProtectedString name="Source">' + cdata(text) + s[b:]
    print('обновлён', name, len(text))

def add_module(name, service, text):
    global s
    if find_item_by_name('ModuleScript', name, service):
        replace_source('ModuleScript', name, service, text)
        return
    svc = s.find(f'<Item class="{service}"')
    pe = s.find('</Properties>', svc) + len('</Properties>')
    ref = 'RBX' + uuid.uuid4().hex.upper()
    item = (f'\n\t\t<Item class="ModuleScript" referent="{ref}">\n\t\t\t<Properties>\n'
            f'\t\t\t\t<string name="Name">{name}</string>\n'
            f'\t\t\t\t<ProtectedString name="Source">{cdata(text)}</ProtectedString>\n'
            f'\t\t\t</Properties>\n\t\t</Item>')
    s = s[:pe] + item + s[pe:]
    print('добавлен', name, 'в', service)

R = lambda p: open(repo + '/' + p, encoding='utf-8').read()
add_module('ShopCatalog', 'ReplicatedStorage', R('src/shared/ShopCatalog.lua'))
add_module('ShopService', 'ServerScriptService', R('src/server/ShopService.lua'))
for cls, name, svc, path in [
    ('Script', 'FlyCrashServer', 'ServerScriptService', 'src/server/FlyCrashServer.lua'),
    ('Script', 'OutbreakServer', 'ServerScriptService', 'src/server/OutbreakServer.lua'),
    ('Script', 'BotPilots', 'ServerScriptService', 'src/server/BotPilots.lua'),
    ('ModuleScript', 'MapFeatures', 'ServerScriptService', 'src/server/MapFeatures.lua'),
    ('Script', 'WorldBuilder', 'ServerScriptService', 'src/server/WorldBuilder.lua'),
    ('Script', 'TaxiRoute', 'ServerScriptService', 'src/server/TaxiRoute.lua'),
    ('ModuleScript', 'NaturalTerrain', 'ServerScriptService', 'src/server/NaturalTerrain.lua'),
    ('LocalScript', 'BotRace', 'StarterPlayer', 'src/client/BotRace.lua'),
    ('LocalScript', 'FlyCrashClient', 'StarterPlayer', 'src/client/FlyCrashClient.lua'),
]:
    replace_source(cls, name, svc, R(path))
# надпись в зале лобби: зал сохранён в месте, BotPilots берёт его как есть
n = s.count('<string name="Text">Last Flight</string>')
assert n == 1, n
s = s.replace('<string name="Text">Last Flight</string>', '<string name="Text">Welcome to Serbia</string>')
print('надпись в лобби заменена')
open(dst_path, 'w', encoding='utf-8', newline='').write(s)
print('готово', dst_path)
