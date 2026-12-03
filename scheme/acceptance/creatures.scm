;;; 方向 3 敌人批验收：生物数据化、更强的野外生物、击杀经验。
;;; GM 中输入：load creatures
;;;
;;; 全程真实走位：河滩 → 雾林小径 → 林间空地，然后按 E 抡斧头。
;;; 断言只落在"数据真的生效"的地方：
;;;   - 物种数量（地图行按类型刷怪：1 雾蝙蝠 + 1 毒伞菇）
;;;   - 咬人台词（类型 bite-line 经由 prop 回退）
;;;   - 第一斧后的血量（雾蝙蝠 5、毒伞菇 12，来自类型行）
;;;   - 击杀经验（bat 3 + mushroom 8 = 11，从 38 垫到 49）
;;;   - 掉落数量（gel 1 + 2 = 3）与死亡台词（类型 death-line）
;;; 先垫 38 点经验：杀掉第一只就升级，顺带验证杀怪经验真的进成长链。

(define (acceptance:steps)
  (list
    (list "note" "敌人批：林间空地按地图数据刷出雾蝙蝠和毒伞菇；先暂停时间再动手" "2.8")
    ;; A live session may already carry quest xp, gel and corpses from an
    ;; earlier visit. `restart` reloads data and zeroes state, so this script
    ;; asserts the same numbers whether it is replayed from a fresh boot or
    ;; from a half-played save (`xp` is additive, not absolute).
    (list "note" "先重开一局，避免旧存档的经验/凝胶/已死怪物干扰断言" "2.2")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "note" "开箱拿斧太远，这里用 GM 给一把并装备（等同背包里点一下）" "2.2")
    (list "gm" "give axe 1")
    (list "gm" "equip axe")
    (list "assert-held" "item/tool/axe")
    (list "note" "先垫 38 点经验，离 Lv.2 只差 2 点：杀第一只怪就该升级" "2.4")
    (list "gm" "xp 38")
    (list "assert-level" "1")
    (list "assert-xp" "38")

    (list "note" "沿村道走到村东入口，进雾林小径，再一路走进林间空地" "2.4")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")

    (list "note" "空地里按地图行刷了两只：一只雾蝙蝠、一只毒伞菇，各是各的类型" "2.8")
    (list "assert-creature-count" "2")
    (list "assert-creature-count" "1" "actor/creature/bat")
    (list "assert-creature-count" "1" "actor/creature/mushroom")

    (list "note" "先找雾蝙蝠：走过去站着，让它先咬一口" "2.2")
    (list "walk-to-creature" "actor/creature/bat")
    (list "wait" "2.2")
    (list "assert-hp-at-most" "9")
    (list "assert-log" "雾蝙蝠咬了你一口")

    (list "note" "斧头 power 3，雾蝙蝠 hp 5：第一斧剩 2" "2.0")
    (list "attack")
    (list "assert-last-entity-type" "actor/creature/bat")
    (list "assert-last-entity-hp" "2")

    (list "note" "第二斧击杀：这次击杀给 3 点经验，38+3=41 正好升级" "2.4")
    (list "attack")
    ;; Check the card first: it fades 2.6s after the kill, and a human-paced
    ;; replay spends nearly that long on the four assertions below.
    (list "assert-levelup" "Lv.2")
    (list "assert-creature-count" "1")
    (list "assert-creature-count" "0" "actor/creature/bat")
    (list "assert-creature-count" "1" "actor/creature/mushroom")
    (list "assert-log" "雾蝙蝠化作一缕灰烬")
    (list "assert-xp" "41")
    (list "wait" "0.8")
    (list "assert-level" "2")
    (list "assert-log" "升到 2 级")
    (list "wait" "0.4")
    (list "assert-bag" "item/material/gel" "1")

    (list "note" "毒伞菇是新的硬骨头：hp 12、atk 2，Lv.2 的斧头 power 4 要三下" "2.6")
    (list "walk-to-creature" "actor/creature/mushroom")
    (list "wait" "2.2")
    (list "assert-log" "毒伞菇咬了你一口")
    (list "assert-hp-at-most" "10")
    (list "attack")
    (list "assert-last-entity-type" "actor/creature/mushroom")
    (list "assert-last-entity-hp" "8")

    (list "note" "第二斧剩 4" "1.8")
    (list "attack")
    (list "assert-last-entity-hp" "4")

    (list "note" "第三斧击杀：掉两块凝胶，再加 8 点经验" "2.4")
    (list "attack")
    (list "assert-creature-count" "0")
    (list "assert-log" "毒伞菇化作一堆孢子")
    (list "assert-xp" "49")
    (list "wait" "0.5")
    (list "assert-bag" "item/material/gel" "3")
    (list "gm" "heal")
    (list "assert-hp" "12")
    (list "assert-hp-max" "12")

    (list "note" "验收完成：类型刷怪、咬人/死亡台词、首斧血量、击杀经验与掉落都来自数据行" "2.8")))
