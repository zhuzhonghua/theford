;;; 方向 3 内容铺量批：生物等级与词缀（难度曲线）
;;; GM 中输入：load creature-level
;;;
;;; 敌人批/身体批把 hp/atk/xp/掉落/身体参数数据化后，等级与挥击加成仍没有
;;; 对手去验证：所有敌人都是固定数值。这一批让地图刷怪声明等级与词缀，
;;; 由 data/creature-levels.scm 的曲线从物种行派生真正带进战斗的数值。
;;; 验收落在可以确定断言的地方：
;;;   - game:creature-stats 的派生数据行（Lv.1 与原文一致，Lv.3+tough 缩放）
;;;   - 生成节点确实带着等级/词缀（声明真的传到了 Godot）
;;;   - 真实战斗：首斧剩血、击杀经验、掉落数量、带词缀的动词提示
;;;
;;; 全程真实走位：村口 → 雾林 → 空地 → 旧渡口；GM 只重开归零、给剑、垫经验。

(define (acceptance:steps)
  (list
    (list "note" "先重开一局，避免旧存档的经验/凝胶/已死怪物干扰断言" "2.2")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")

    (list "note" "等级曲线是纯数据：Lv.1 不带词缀时与原文逐值一致，先确认没有偷改旧怪" "2.6")
    (list "assert-creature-stats-data" "actor/creature/bat" "1" "none"
          "5" "1" "3" "1" "雾蝙蝠" "100")
    (list "assert-creature-stats-data" "actor/creature/mushroom" "1" "none"
          "12" "2" "8" "2" "毒伞菇" "100")

    (list "note" "旧渡口的怪：Lv.3 厚甲毒伞菇 28/3/22/掉3、Lv.2 迅捷雾蝙蝠 6/1/5/速度140%" "2.8")
    (list "assert-creature-stats-data" "actor/creature/mushroom" "3" "tough"
          "28" "3" "22" "3" "厚甲毒伞菇" "100")
    (list "assert-creature-stats-data" "actor/creature/bat" "2" "swift"
          "6" "1" "5" "1" "迅捷雾蝙蝠" "140")

    (list "note" "沿村道和两道门走到旧渡口，那里的怪按地图行的等级/词缀刷" "2.6")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")
    (list "walk" "gate-to-oldford")
    (list "move" "move_right" "oldford")
    (list "assert-map" "oldford")

    (list "note" "两只厚甲毒伞菇、一只迅捷雾蝙蝠：节点带着等级与词缀交给 Scheme 注册" "2.6")
    (list "assert-creature-count" "3")
    (list "assert-creature-count" "2" "actor/creature/mushroom")
    (list "assert-creature-count" "1" "actor/creature/bat")
    (list "assert-creature-tier" "actor/creature/mushroom" "3" "tough")
    (list "assert-creature-tier" "actor/creature/bat" "2" "swift")

    (list "note" "动词提示报词缀名；给剑并垫到 Lv.3，让挥击加成也有个对手" "2.4")
    (list "gm" "give sword 1")
    (list "gm" "equip sword")
    (list "assert-held" "item/weapon/iron-sword")
    (list "gm" "xp 100")
    (list "assert-level" "3")
    (list "walk-to-creature" "actor/creature/mushroom")
    (list "assert-verb-hint" "F 攻击厚甲毒伞菇")

    (list "note" "Lv.3 铁剑 power 4+2=6：28 血的厚甲毒伞菇第一剑应剩 22" "2.4")
    (list "attack")
    (list "assert-last-entity-type" "actor/creature/mushroom")
    (list "assert-last-entity-hp" "22")
    (list "gm" "heal")

    (list "note" "继续四剑砍倒：16 → 10 → 4 → 死，掉 3 块凝胶、给 22 点经验" "2.6")
    (list "attack")
    (list "assert-last-entity-hp" "16")
    (list "attack")
    (list "assert-last-entity-hp" "10")
    (list "attack")
    (list "assert-last-entity-hp" "4")
    (list "attack")
    (list "assert-creature-count" "2")
    (list "assert-creature-count" "1" "actor/creature/mushroom")
    (list "assert-log" "毒伞菇化作一堆孢子")
    (list "assert-xp" "122")
    (list "assert-bag" "item/material/gel" "3")

    (list "note" "验收完成：旧渡口的两只普通怪仍在，难度曲线来自数据而不是脚本" "2.6")))
