;;; 成长验收：经验 → 等级 → 生命上限 / 挥击加成 → 升级回满。
;;; GM 中输入：load level
;;;
;;; 等级曲线是数据（data/progress.scm），经验是唯一被存档的状态；这里用
;;; GM `xp` 确定性地跨过阈值，再验证 HUD、心跳上限、挥击伤害、热重载与
;;; 存档往返都跟着曲线走。走位与挥砍仍按“人玩”的节奏执行。

(define (acceptance:steps)
  (list
    (list "note" "成长验收：开局 Lv.1，生命 10，经验 0" "2.6")
    (list "delete-save")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "assert-level" "1")
    (list "assert-hp-max" "10")
    (list "assert-hp" "10")
    (list "assert-xp" "0")

    (list "note" "看底部中央：金色「经验 +40」浮起，紧接着升级卡片「升级！ Lv.2」，血条当场变长回满" "3.2")
    (list "gm" "xp 40")
    (list "assert-levelup" "Lv.2")
    (list "assert-level" "2")
    (list "assert-hp-max" "12")
    (list "assert-hp" "12")
    (list "assert-xp" "40")
    (list "assert-hud-message" "升到 2 级")

    (list "note" "掉 5 点血：12 → 7（升级的回满是真回满，不是把上限改掉）" "2.0")
    (list "gm" "hurt 5")
    (list "assert-hp" "7")

    (list "note" "再加 60 经验（共 100）：升级卡片再弹一次「Lv.3」，上限 14，挥击 +2，再次回满" "3.2")
    (list "gm" "xp 60")
    (list "assert-levelup" "Lv.3")
    (list "assert-level" "3")
    (list "assert-hp-max" "14")
    (list "assert-hp" "14")
    (list "assert-xp" "100")
    (list "assert-hud-message" "升到 3 级")

    (list "note" "攻击成长是真的：斧头 3 + 等级 2 = 5，史莱姆 8 血一斧剩 3" "2.6")
    (list "gm" "give axe 1")
    (list "gm" "equip axe")
    (list "assert-held" "item/tool/axe")
    (list "walk-to-creature")
    (list "attack")
    (list "assert-last-entity-type" "actor/creature/slime")
    (list "assert-last-entity-hp" "3")

    (list "note" "第二斧击杀，凝胶落地" "2.0")
    (list "attack")
    (list "assert-creature-count" "1")
    (list "gm" "heal")
    (list "assert-hp" "14")

    (list "note" "存档只记经验（xp 100），等级由曲线在读取时重新推导" "2.4")
    (list "press" "F5")
    (list "wait" "1.2")
    (list "assert-save-text" "(xp 100)")
    (list "gm" "reload")
    (list "gm" "speed 0")
    (list "assert-level" "1")
    (list "assert-hp-max" "10")
    (list "assert-xp" "0")

    (list "note" "读档：经验回来，等级 / 上限也跟着回到 Lv.3 / 14，血是满的" "2.8")
    (list "press" "F9")
    (list "wait" "3.0")
    (list "assert-level" "3")
    (list "assert-xp" "100")
    (list "assert-hp-max" "14")
    (list "assert-hp" "14")

    (list "note" "验收完成：经验 → 等级 → 生命上限 / 挥击 → 回满整条链都成立" "2.6")))
