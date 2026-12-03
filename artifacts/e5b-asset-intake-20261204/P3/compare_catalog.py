"""Read the pinned source catalogs from git, without overwriting either revision."""
import json
from collections import Counter
from pathlib import Path
import subprocess
import sys

repo = Path(sys.argv[1])
path = 'assets/citizens/full-set/catalog.json'

def catalog(rev):
    return json.loads(subprocess.check_output(['git', '-C', str(repo), 'show', f'{rev}:{path}']))

def layers(c, age):
    return [r for r in c['parts'] if r['age_min'] <= age and (r['age_max'] is None or age < r['age_max'] + 1)]

old, new = catalog('5687639'), catalog('13e17af')
assert old['game_registered'] is new['game_registered'] is False
assert old['body_sources']['child'].startswith('assets/citizens/full-set/child/')
assert new['body_sources']['child'].startswith('assets/citizens/full-set/child-v2/')
assert new['child_revision'] == 2 and new['archived_catalogs']['child-v1'].endswith('/child/catalog.json')
assert old['body_sources']['adult-neutral'] == new['body_sources']['adult-neutral']
assert [r for r in old['parts'] if r['archetype'] != 'child'] == [r for r in new['parts'] if r['archetype'] != 'child']
for key in ['nominal_heights_m','canvas_px','foot_anchor_px','pixels_per_metre','physical_directions','mirror_directions','frames','cycle_seconds']:
    assert old[key] == new[key], key
for age in (0,11,11.99):
    before, after = layers(old,age), layers(new,age)
    assert all(r['archetype'] == 'child' and '/child/' in r['source'] for r in before)
    assert all(r['archetype'] == 'child' and '/child-v2/' in r['source'] for r in after)
    assert Counter(r['layer'] for r in before) == Counter(r['layer'] for r in after) == {'hair':6,'top':4,'bottom':3}
for age in (12,17,18):
    assert layers(old,age) == layers(new,age) and not any(r['archetype']=='child' for r in layers(new,age))
print('CATALOG comparison PASS: 5687639 -> 13e17af; both game_registered=false; ages [0,12): v1 -> v2, 6 hair / 4 tops / 3 bottoms; age 12+ unchanged; scale, foot anchor, directions and frames unchanged.')
