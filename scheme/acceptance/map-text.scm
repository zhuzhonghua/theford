;;; 方向 3 PCG 文本批：程序化地图的短地名。
;;; GM 中输入：load map-text
;;;
;;; 地名由本地模型按 seed/主题提议、Scheme 记住；作者地图名与木牌正文不变。
;;; 验收先注入确定性地名，真实走位到旧渡口读木牌断言标题与正文，再验证
;;; 存档往返与热重载清空；最后用真模型跑一次无字的题名 smoke。

(define (acceptance:steps)
  (list
    (list "note" "PCG 文本：生成图有自己记得住的地名，但任务与地图名仍以作者数据为准" "2.6")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "gm" "reload")
    (list "read-stub" "木牌上还留着一道旧缆绳磨出的痕。")

    (list "note" "热重载后地名缓存是空的；先断言 prompt 带着作者名与主题，不是让模型瞎猜" "2.2")
    (list "assert-map-title" "oldford" "" "none")
    (list "assert-map-title-prompt" "oldford" "旧渡口")
    (list "assert-map-title-prompt" "oldford" "渡口")
    (list "assert-map-title" "village" "" "none")
    (list "set-map-title" "oldford" "断缆湾")
    (list "assert-map-title" "oldford" "断缆湾" "stub")

    (list "note" "像平时一样穿三道门走到旧渡口；地名不改变过门与地图名" "2.4")
    (list "place" "village" "village:riverbank")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")
    (list "walk" "gate-to-oldford")
    (list "move" "move_right" "oldford")
    (list "assert-map" "oldford")
    (list "assert-map-name" "旧渡口")

    (list "note" "走到木牌前按 E：牌子的题名用地名，正文还是作者写的那句" "2.4")
    (list "walk" "center")
    (list "assert-near" "center")
    (list "walk-interact")
    (list "assert-dialog" "open")
    (list "assert-read-panel" "open" "title:断缆湾" "skin:DialogueBoxSimple.png")
    (list "assert-dialog-text" "旧渡口木牌")
    (list "close-dialog")

    (list "note" "地名随存档走，热重载回到开局则清空；两者都不碰任务/xp/剧情" "2.4")
    (list "assert-xp" "0")
    (list "gm" "save")
    (list "gm" "reload")
    ;; Reload rebuilds the current map, which may prime a fresh name; only
    ;; assert that the stub is gone, not that nobody asked the model.
    (list "assert-map-title" "oldford" "*" "!stub")
    (list "gm" "loadgame")
    (list "assert-map" "oldford")
    (list "assert-map-title" "oldford" "断缆湾" "stub")

    (list "note" "真模型 smoke：没被 stub 的空地另起一个短地名，只断言来源与非空" "2.4")
    (list "assert-map-title-live" "glade")

    (list "note" "验收完成：地名只是叙述层，地图/任务/存档照旧" "2.0")))
