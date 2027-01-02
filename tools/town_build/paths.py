"""Where the town scripts read and write. Nothing here depends on the computer.
Originals come from the repository; everything that can be made again goes to WORK (build/town_build, not in git)."""
import os, pickle
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')) + os.sep
SRC = ROOT + 'assets/terrain/source/'
WORK = os.path.abspath(os.environ.get('TOWN_WORK', ROOT + 'build/town_build')) + os.sep
BAKE = WORK + 'bake/'
os.makedirs(BAKE, exist_ok=True)

# Short names of the sheets in the scripts -> file in assets/terrain/source
TOWN = dict(AU='lift', BB='ground_blocks', BI='library', FE='festival', GB='tannery', GE='paddock', GR='green', HA='houses',
            KB='footbridges', KH='herbs', LE='lines', LO='hole_pieces', LO2='hole', MA='border', MK='market', NA='tailor',
            PF='paving', SD='street', SF='party', SI='seal_pillars', ST='stable', SW='smithy', TB='arches', UC='shore_corners',
            UE='transitions', WA='water', WH='homes', WI='homes_more', WK='workshop')
WOOD = dict(deco='green_forest_deco', deco2='green_forest_deco2', deco3='green_forest_deco3', deco4='green_forest_deco4',
            glo='green_forest_logs', gst='green_forest_stones', shd='stone_hills_deco')
ROOMS = {'AR': 'library_archive', 'GB': 'tannery_inside', 'GH': 'guild_hall', 'GK': 'guild_map', 'HR': 'healer_inside',
         'HZ': 'tavern_backroom', 'KH': 'herbalist_inside', 'KU': 'tavern_kitchen', 'LD': 'shop_inside', 'LS': 'library_hall',
         'NS': 'tailor_inside', 'SB': 'stable_inside', 'SF': 'workshop_grinding', 'SI': 'smithy_inside', 'TA': 'tavern_inside',
         'WB': 'workshop_bench', 'IN-BT': 'inside_building', 'IN-CA': 'inside_pieces_a', 'IN-CB': 'inside_pieces_b',
         'IN-CC': 'inside_pieces_c', 'IN-CD': 'inside_pieces_d', 'IN-CE': 'inside_pieces_e', 'IN-CF': 'inside_floors',
         'IN-EG': 'house_entrances', 'IN-RT': 'house_dividers', 'IN-SG': 'house_guild_rooms', 'IN-SR': 'inside_stalls',
         'IN-TR': 'house_stairs'}


def sheet(k):
    "file of an outdoor sheet"
    return SRC + (WOOD[k] if k in WOOD else 'town_' + TOWN[k]) + '.jpg'


def room(k):
    "file of an interior sheet"
    return SRC + 'town_' + ROOMS[k] + '.jpg'


def cached(name, make):
    "pickle in WORK, made once; delete the file after a change of its originals"
    f = WORK + name + '.pkl'
    if not os.path.exists(f):
        with open(f + '.part', 'wb') as o:
            pickle.dump(make(), o)
        os.replace(f + '.part', f)
    with open(f, 'rb') as i:
        return pickle.load(i)
