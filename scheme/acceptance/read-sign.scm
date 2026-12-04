;;; Phase 5 验收：走到村口木牌/渡口石碑，用 E 阅读。
;;; GM 中输入：load read-sign
;;;
;;; 阅读是叙述管线，不是动态规则：作者原文立刻出现，可选的模型细节走
;;; 和 NPC 对白相同的流式路径。这里用 read-stub 固定细节，验收不依赖模型。
;;; 木牌与石碑都走居中阅读弹窗（长文可滚动），不是底部对白翻页。
;;; 阅读不改动世界状态，可以反复运行。

(define (acceptance:steps)
  (let ((long-note
          (string-append
            "渡口石碑上的字被雨水洗得模糊，只剩几行旧事还能辨认。"
            "那晚缆绳被剪断，河面起雾，渡船从此停在浅滩。"
            "老渡工说，上游的货再也过不来，村里的药铺断了供货。"
            "有人把信送去了对岸，回信却一直没有回来。"
            "风从河面吹来，碑上的刻痕里嵌着细沙。"
            "再往下的一行字已经磨平，只能摸出浅浅的凹痕。"
            "石碑背面刻着渡口的旧规矩，字迹比正面清楚些。"
            "看完这些，河水的声音好像近了一点。"
            "渡口石碑上的字被雨水洗得模糊，只剩几行旧事还能辨认。"
            "那晚缆绳被剪断，河面起雾，渡船从此停在浅滩。"
            "老渡工说，上游的货再也过不来，村里的药铺断了供货。"
            "有人把信送去了对岸，回信却一直没有回来。"
            "风从河面吹来，碑上的刻痕里嵌着细沙。"
            "再往下的一行字已经磨平，只能摸出浅浅的凹痕。"
            "石碑背面刻着渡口的旧规矩，字迹比正面清楚些。"
            "看完这些，河水的声音好像近了一点。"
            "渡口石碑上的字被雨水洗得模糊，只剩几行旧事还能辨认。"
            "那晚缆绳被剪断，河面起雾，渡船从此停在浅滩。"
            "老渡工说，上游的货再也过不来，村里的药铺断了供货。"
            "有人把信送去了对岸，回信却一直没有回来。"
            "风从河面吹来，碑上的刻痕里嵌着细沙。"
            "再往下的一行字已经磨平，只能摸出浅浅的凹痕。"
            "石碑背面刻着渡口的旧规矩，字迹比正面清楚些。"
            "看完这些，河水的声音好像近了一点。")))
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
      (list "assert-read-panel" "open" "title:木牌" "skin:DialogueBoxSimple.png" "close:clear")
      (list "assert-dialog-text" "村口木牌")
      (list "assert-dialog-text" "旧缆绳的纤维")
      (list "assert-scene-entity" "fixture/sign")
      (list "close-dialog")
      (list "assert-dialog" "closed")
      (list "assert-read-panel" "closed")
      (list "note" "换到渡口石碑：长文用居中弹窗承载，可滚动而不是逐页按 E" "1.6")
      (list "read-stub" long-note)
      (list "place" "village" "village:ferry-stele")
      (list "walk" "ferry-stele")
      (list "press" "E")
      (list "assert-dialog" "open")
      (list "assert-read-panel" "open" "title:渡口石碑" "skin:DialogueBoxSimple.png" "scroll" "close:clear")
      (list "assert-dialog-text" "字迹被雨水洗得看不清")
      (list "assert-dialog-text" "看完这些，河水的声音好像近了一点")
      (list "assert-scene-entity" "fixture/stele")
      (list "close-dialog")
      (list "assert-dialog" "closed")
      (list "gm" "speed 1")
      (list "note" "验收完成：阅读走叙述，不生成规则、不改变物件" "2.0"))))
