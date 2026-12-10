import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import mu_formats as M
from mu_export import Exporter
from mu_skin import Skinned
D = "/home/claude/mu_raw/Mu Leyenda 99B/Data"; OUT = "/home/claude/mu-survivor-/assets/chars2"
P = Exporter(D, OUT, "Player"); pl = M.parse_bmd(D + "/Player/player.bmd")
parts = [M.parse_bmd(D + f"/Player/{k}Class01.bmd") for k in ("Helm", "Armor", "Pant", "Glove", "Boot")]
I = Exporter(D, OUT, "Item"); sw = M.parse_bmd(D + "/Item/Sword01.bmd")
print(Skinned(P).build("class01", pl, parts, {"idle": (1, 5), "walk": (15, 12), "atk1": (38, 14), "atk2": (39, 14), "atk3": (40, 14), "atk4": (41, 14), "cast": (50, 12), "die": (65, 10)}, attachments=[(sw, I, 33, (0, 0, 0), (0, 0, 0))]))
Mo = Exporter(D, OUT, "Monster")
mb = M.parse_bmd(D + "/Monster/Monster04.bmd") if os.path.exists(D + "/Monster/Monster04.bmd") else M.parse_bmd(D + "/Monster/monster04.bmd")
print(mb["acts"], len(mb["bones"]))
