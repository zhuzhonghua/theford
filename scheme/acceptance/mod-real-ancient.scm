;;; 方向 2 正式玩法批 3：程序化地图里的真实物件也能学规则。
;;; GM 中输入：load mod-real-ancient
;;;
;;; 雾林小径的「雾林古树」是生成地图上的正式物件，没有作者规则。走到它前
;;; 面按 E → 桩模式给出合法补丁 → HUD 横幅出现。学到的规则随存档保留。

(define (acceptance:steps)
  (list
    (list "note" "批 3：走到程序化地图的雾林古树前，按 E 看世界学规则" "2.6")
    (list "gm" "speed 0")
    (list "gm" "mod clear")
    (list "gm" "mod mode stub-good")
    (list "place" "village" "village:riverbank")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "ancient-tree")
    (list "press" "E")
    (list "wait" "2.0")
    (list "assert-mod-rules" "1")
    (list "assert-learned-banner" "学会新规则")
    (list "assert-log" "[STUB] 古树的刻痕里渗出微光")
    (list "note" "学到的规则属于真实物件类型，不只测试用的试炼石" "2.0")
    (list "gm" "mod clear")
    (list "gm" "mod mode model")
    (list "gm" "speed 1")
    (list "note" "验收完成：程序化地图的真实物件也接入了 Mod 机制" "2.0")))
