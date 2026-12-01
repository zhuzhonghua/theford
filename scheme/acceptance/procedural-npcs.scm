;;; 方向 3 批 3 验收：生成图上的 NPC、日程与 prompt 情境。
;;; GM 中输入：load procedural-npcs
;;;
;;; 生成图上有一位只在雾林出现的守林人：按日程站在 watcher 锚点，
;;; 走到他旁边按 E 能打开 LLM 对话；同一时辰的 prompt 情境行会带上
;;; 他的名字与活动（而不是村庄 NPC 的日程）。

(define (acceptance:steps)
  (list
    (list "note" "批 3：生成图上有自己的村民。固定在 10:00，方便看他的日程" "2.6")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "assert-npc" "forester" "watcher")
    (list "assert-prompt-contains" "forester" "village" "守林人正在晃悠")
    (list "note" "走到守林人旁边按 E：台词是本地模型按他的身份和当前情境生成的" "2.4")
    (list "walk" "watcher-near")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "wait" "1.2")
    (list "close-dialog")
    (list "assert-dialog" "closed")
    (list "note" "这张图的地名与活动也进了 prompt，对话不会串成村庄的日常" "2.0")
    (list "assert-prompt-contains" "forester" "village" "当前情境")
    (list "note" "回村，结束这一批" "1.6")
    (list "walk" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")
    (list "gm" "speed 1")
    (list "note" "验收完成：生成图上的 NPC 日程、对话与 prompt 情境都通过" "2.0")))
