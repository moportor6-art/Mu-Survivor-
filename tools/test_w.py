import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import mu_formats as M
from mu_export import Exporter
from mu_skin import Skinned
D = "/home/claude/mu_raw/Mu Leyenda 99B/Data"; OUT = "/home/claude/mu-survivor-/assets/chars2"
P = Exporter(D, OUT, "Player"); pl = M.parse_bmd(D + "/Player/player.bmd"); I = Exporter(D, OUT, "Item"); sw = M.parse_bmd(D + "/Item/Sword01.bmd")
parts = [M.parse_bmd(D + f"/Player/{k}Class01.bmd") for k in ("Helm", "Armor", "Pant", "Glove", "Boot")]
for n, e in enumerate([(0,90,0),(0,-90,0),(90,0,0),(-90,0,0),(180,0,0),(0,0,90),(0,0,-90)]):
    Skinned(P).build("w%d" % n, pl, parts, {"idle": (1, 5), "atk1": (38, 14)}, attachments=[(sw, I, 33, (0, 0, 0), e)])
