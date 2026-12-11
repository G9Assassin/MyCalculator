"""Build the small factual seed catalog; no user data or copied descriptions."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CZ = 'https://www.czub.cz/download/4017/cz-general-catalog-2025-en-final.pdf'
HORNADY = 'https://static.hornady.media/presscenter/docs/1411009266-1771261936-2026-Hornady-International-Catalog---Italian-version.pdf'
FEDERAL = 'https://www.federalpremium.com/on/demandware.static/-/Library-Sites-VistaFederalSharedLibrary/default/ve1ee04a44271d744373155c0b4d7e4c993afc242/contentDocuments/catalog/2019/Federal2019-Ballistics.pdf'

def entry(identifier, kind, manufacturer, name, designation, source, title, **kwargs):
    result = dict(id=identifier, kind=kind, manufacturer=manufacturer, name=name,
                  designation=designation, material='Не вказано', coating='Не вказано',
                  construction='', sourceTitle=title, sourceURL=source, sourceDate='11.12.2026',
                  note='', isCustom=False)
    result.update(kwargs)
    return result

entries = []
for slug, name, length, material in [
    ('stainless', '457 Stainless', 525, 'Нержавіюча сталь'),
    ('varmint', '457 Varmint', 525, 'Не вказано'),
    ('american', '457 American', 630, 'Не вказано'),
]:
    entries.append(entry('cz-457-' + slug + '-22lr', 'rifle', 'CZ', name, '.22 LR', CZ,
                         'CZ · каталог 2025, таблиця Rimfire Rifles',
                         barrelLengthMM=length, twistInches=16, material=material,
                         note='Дані для модифікації .22 LR з указаного каталогу. Покриття каналу та точний сплав не визначалися за зовнішнім виглядом. Довжину збережено за метричною колонкою виробника.'))
for code, name, designation, mass, diameter, construction in [
    ('2267', 'FMJ-BT W/C · 55 gr', '22 Cal · .224″', 55, .224, 'FMJ-BT W/C'),
    ('22760B', 'FMJ · 62 gr', '22 Cal · .224″', 62, .224, 'FMJ'),
    ('3037', 'FMJ-BT · 150 gr', '30 Cal · .308″', 150, .308, 'FMJ-BT'),
]:
    entries.append(entry('hornady-' + code, 'bullet', 'Hornady', name, designation, HORNADY,
                         'Hornady · каталог 2026, Traditional & FMJ', massGrains=mass,
                         diameterInches=diameter, construction=construction,
                         note=f'Окрема куля, каталожний код {code}. Цей запис не описує готовий набій і не містить даних споряджання.'))
for code, name in [('711B', 'Gold Medal · 711B'), ('719', 'Gold Medal · 719'), ('510', 'Range & Field · 510')]:
    entries.append(entry('federal-' + code, 'cartridge', 'Federal', name, '.22 LR', FEDERAL,
                         'Federal · каталог 2019, Rimfire', massGrains=40, construction='Solid',
                         note=f'Заводський набій, код {code}. Маса 40 gr стосується кулі. Архівне видання 2019 року; актуальну упаковку та маркування перевіряйте окремо. Виробник окремої кулі в цьому записі не встановлений.'))
archive = dict(schemaVersion=1, entries=entries, profiles=[], favoriteIDs=[], activeProfileID=None)
(ROOT / 'Resources' / 'catalog.json').write_text(json.dumps(archive, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
