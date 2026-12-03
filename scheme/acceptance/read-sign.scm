;;; Phase 5 验收：走到村口木牌/渡口石碑，用 E 阅读。
;;; GM 中输入：load read-sign
;;;
;;; 阅读是叙述管线，不是动态规则：作者原文立刻出现，可选的模型细节走
;;; 和 NPC 对白相同的流式路径。这里用 read-stub 固定细节，验收不依赖模型。
;;; 阅读不改动世界状态，可以反复运行。

(define (acceptance:steps)
  (list
    (list "note" "阅读验收：作者原文立刻出现，模型细节不改变世界" "2.4")
    (list "gm" "speed 0")
    (list "gm" "reload")
    (list "read-stub" "木纹里还夹着一点旧缆绳的纤维。")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "note" "沿村道往北，走到铁匠铺门口的木牌" "1.6")
    (list "walk" "smithy-door")
    (list "walk-interact")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "村口木牌")
    (list "assert-dialog-text" "旧缆绳的纤维")
    (list "assert-scene-entity" "fixture/sign")
    (list "close-dialog")
    (list "assert-dialog" "closed")
    (list "note" "换到渡口石碑：E 打开叙述框，而不是规则提案" "1.6")
    (list "place" "village" "village:ferry-stele")
    (list "walk" "ferry-stele")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "字迹被雨水洗得看不清")
    (list "assert-scene-entity" "fixture/stele")
    (list "close-dialog")
    (list "assert-dialog" "closed")
    (list "gm" "speed 1")
    (list "note" "验收完成：阅读走叙述，不生成规则、不改变物件" "2.0")))
