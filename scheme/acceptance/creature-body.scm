;;; 方向 3 内容铺量批：生物身体参数数据化
;;; GM 中输入：load creature-body
;;;
;;; 敌人批只把战斗数值（hp/atk/xp/掉落）数据化，身体参数（速度/视野/拴绳/
;;; 咬人间隔）还写死在 creature.gd 的导出值里——三种生物跑得一样快、看得一样远。
;;; 这一批把 `body` 放进类型行，Godot 在搭身体时取一次，于是"加一种生物"=一行
;;; 数据同时定义战斗与行为。验收只落在可以确定断言的地方：
;;;   - game:creature-body 的桥接数据行（数据契约）
;;;   - Godot 节点实际套用的导出值（声明真的生效）
;;;   - 动词提示用物种名，不再一律"史莱姆"
;;;
;;; 全程真实走位：村口 → 雾林小径 → 林间空地；GM 只重开归零与暂停时间。

(define (acceptance:steps)
  (list
    (list "note" "身体参数数据化：先重开一局，保证三种生物都按新数据重新搭身体" "2.6")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")

    (list "note" "村口两只史莱姆：数据行 speed28 / sight64 / leash80 / reach18 / 间隔1.4 秒" "2.8")
    (list "assert-creature-count" "2" "actor/creature/slime")
    (list "assert-creature-body-data" "actor/creature/slime" "史莱姆")
    (list "assert-creature-body" "actor/creature/slime" "28" "64" "80" "18" "1.4")

    (list "note" "走到村东入口，穿雾林小径进林间空地，那里有另两种生物" "2.6")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")

    (list "note" "雾蝙蝠最快、视野最远：46 / 96 / 112 / 16 / 1.1" "2.6")
    (list "assert-creature-count" "1" "actor/creature/bat")
    (list "assert-creature-body-data" "actor/creature/bat" "雾蝙蝠")
    (list "assert-creature-body" "actor/creature/bat" "46" "96" "112" "16" "1.1")

    (list "note" "毒伞菇最慢、最近视，但触及更远、咬得更少：16 / 48 / 64 / 22 / 2.0" "2.8")
    (list "assert-creature-count" "1" "actor/creature/mushroom")
    (list "assert-creature-body-data" "actor/creature/mushroom" "毒伞菇")
    (list "assert-creature-body" "actor/creature/mushroom" "16" "48" "64" "22" "2.0")

    (list "note" "动词提示只在有手持武器时才报攻击目标，先给一把斧头并装备" "2.2")
    (list "gm" "give axe 1")
    (list "gm" "equip axe")
    (list "assert-held" "item/tool/axe")

    (list "note" "走到毒伞菇旁：底部动词提示应报它的名字，不再是通用的史莱姆" "2.6")
    (list "walk-to-creature" "actor/creature/mushroom")
    (list "assert-verb-hint" "F 攻击毒伞菇")
  ))
