;;; 支线池全量验收：串接七份「像玩家一样玩」的子脚本。
;;; GM 中输入：load quest-pool-all
;;;
;;; 旧版全量脚本直接用 qset-stage! / apply-intent-for / debug-give 推状态机，
;;; 看不到走位、对话和采集，也不能证明支线真的能被玩家玩到。这里改为依次
;;; 播放 quest-pool-smith / apothecary / innkeeper / axun / forester /
;;; ferryman / merchant 七份脚本；每份从新局开始，用走路、E、话题、采集、
;;; 砍树、打怪和目标交互完成该 NPC 的全部支线，共 23 条。
;;; GM 只做新局、时间速度，以及石头等无自然产出材料的补料。

(require "acceptance.quest-pool-play")
(require "acceptance.quest-pool-smith")
(require "acceptance.quest-pool-apothecary")
(require "acceptance.quest-pool-innkeeper")
(require "acceptance.quest-pool-axun")
(require "acceptance.quest-pool-forester")
(require "acceptance.quest-pool-ferryman")
(require "acceptance.quest-pool-merchant")

(define (acceptance:steps)
  (append
    (list (list "note" "支线池全量：七段真实玩法，从新局到交付走完 23 条支线" "3.2")
          (list "assert-quest-count" "39"))
    (qpp-smith:steps)
    (qpp-apothecary:steps)
    (qpp-innkeeper:steps)
    (qpp-axun:steps)
    (qpp-forester:steps)
    (qpp-ferryman:steps)
    (qpp-merchant:steps)
    (list (list "assert-quest-count" "39")
          (list "note" "验收完成：23 条支线都能被玩家走到、接到、做完、交掉" "3.2"))))
