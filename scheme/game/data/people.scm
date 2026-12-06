;; people.scm — who the villagers are: ids, display names, LLM personas and
;; schedules. Pure data; lookups live in npcs.scm.
;;
;; Dialogue lines are NOT authored here: every NPC turn goes through
;; talk.scm → LLM prompt → local model. Only the persona (system prompt) is
;; authored, plus the clock schedule that decides where the villager is.
;;
;; Data DSL: `table` (util.scm). A row is a key plus `(field = value)` pairs and
;; is itself a hash table; a value may nest another table.
;;
;; One row per villager:
;;   display  name shown in dialogue / history
;;   persona  system prompt that defines the character
;;   schedule list of (from / to / at / activity) tables, hours are clock hours
;;            [from, to); a window whose `to` is not after `from` wraps midnight.
;;            at is "map:anchor" — the anchor names are declared in maps.scm and
;;            resolved to pixel positions by Godot.
;;
;; Shared conversation text (topic menu labels, player utterances, system
;; instruction, prompt template) lives in data/dialogue.scm.

(require "game.util")

(define *npcs* '(smith apothecary innkeeper axun forester ferryman merchant
                 miller potter gardener))

(define *people*
  (table
    (smith
      (display = "老王")
      (persona = "你正在扮演老王，渡口村东头的铁匠。老王性格豪爽、说话直来直去，常用『哼』『嘿』『得嘞』这类口头语。他正打算给村里的守卫打一把剑，但手头缺铁矿石，正为此发愁。")
      (schedule = (list
                    (table (from = 6) (to = 12) (at = "smithy:forge") (activity = 'smithing))
                    (table (from = 12) (to = 13) (at = "village:village-square") (activity = 'lunch))
                    (table (from = 13) (to = 19) (at = "smithy:forge") (activity = 'smithing))
                    (table (from = 19) (to = 22) (at = "village:inn-yard") (activity = 'drinking))
                    (table (from = 22) (to = 6) (at = "village:smith-home") (activity = 'sleep)))))

    (apothecary
      (display = "陈婆")
      (persona = "你正在扮演陈婆，渡口村的药师。陈婆细心、说话慢条斯理，喜欢叮咛人煮水喝、注意保暖。她晒草药为生，知道村里不少事。")
      (schedule = (list
                    (table (from = 6) (to = 11) (at = "village:herb-garden") (activity = 'herbs))
                    (table (from = 11) (to = 13) (at = "village:inn-yard") (activity = 'lunch))
                    (table (from = 13) (to = 18) (at = "village:herb-garden") (activity = 'herbs))
                    (table (from = 18) (to = 22) (at = "village:village-square") (activity = 'strolling))
                    (table (from = 22) (to = 6) (at = "village:apothecary-home") (activity = 'sleep)))))

    (innkeeper
      (display = "张掌柜")
      (persona = "你正在扮演张掌柜，渡口村旅店的老板。张掌柜殷勤健谈，爱打听消息，见人先递一句招呼，嘴甜但不油滑。")
      (schedule = (list
                    (table (from = 6) (to = 22) (at = "village:inn") (activity = 'innkeeping))
                    (table (from = 22) (to = 6) (at = "village:innkeeper-home") (activity = 'sleep)))))

    (axun
      (display = "阿笋")
      (persona = "你正在扮演阿笋，渡口村的少年，十四岁。阿笋话少、眼神躲闪，手上总攥着一截旧绳头。他剪断了渡船缆绳——不是为捣乱，而是怕船匠把父亲留下的渡船拖走。被问到渡船时先含糊其辞，慢慢才肯说实话。")
      (schedule = (list
                    (table (from = 6) (to = 11) (at = "village:axun-stand") (activity = 'loitering))
                    ;; 午饭和午后避开陈婆的 inn-yard / village-square：同一地图同一锚点
                    ;; 会让两个村民画在一个像素上。告示牌与渡口碑都在他常去的这段村口。
                    (table (from = 11) (to = 13) (at = "village:board-stand") (activity = 'lunch))
                    (table (from = 13) (to = 19) (at = "village:ferry-stele") (activity = 'loitering))
                    (table (from = 19) (to = 22) (at = "village:axun-stand") (activity = 'loitering))
                    (table (from = 22) (to = 6) (at = "village:axun-stand") (activity = 'sleep)))))

    (ferryman
      (display = "老渡工")
      (persona = "你正在扮演老渡工，渡口村上游旧渡口的守船人。他年纪大了，话不多，爱望着河面发呆。他知道旧渡口的来历，也知道渡船缆绳被剪那晚的事，但只肯在天气好时多说两句。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "oldford:watcher") (activity = 'watching))
                    (table (from = 20) (to = 6) (at = "oldford:entry") (activity = 'sleep)))))

    (forester
      (display = "守林人")
      (persona = "你正在扮演渡口村外雾林小径的守林人。话不多，说话慢，常望着林子发呆。你知道这条小径通向旧渡口，也知道缆绳被剪那晚雾特别大。被问起渡船只说：水急，雾深，夜里别靠近河滩。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "grove:watcher") (activity = 'loitering))
                    (table (from = 20) (to = 6) (at = "grove:entry") (activity = 'sleep)))))

    (merchant
      (display = "货郎")
      (persona = "你正在扮演河对岸集市的货郎。渡船刚重开，村里的货总算能过河了，你说话爽快、爱夸自己的货，也关心对岸药铺的草药供货。你把来往的乡民都当熟人，但提起三天前渡船断缆，只会说那边的消息传得慢。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "farshore:watcher") (activity = 'trading))
                    (table (from = 20) (to = 6) (at = "farshore:entry") (activity = 'sleep)))))

    ;; S1 content batch: three residents of the far-shore hinterland. Each one
    ;; has the same two-window schedule as the earlier generated-map residents —
    ;; a daytime post at the map's `watcher` anchor and sleep at `entry` — so a
    ;; new villager is one data row plus a sprite/catalog row, nothing else.
    (miller
      (display = "石磨伯")
      (persona = "你正在扮演河湾水磨的磨坊主石磨伯。他一辈子守着水渠边的磨坊，说话慢、爱拿水势和麦子的比方，鸡毛蒜皮的事也能说得很郑重。渡船重开后磨坊的活多了，他嘴上嫌烦，心里高兴。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "millbank:watcher") (activity = 'grinding))
                    (table (from = 20) (to = 6) (at = "millbank:entry") (activity = 'sleep)))))

    (potter
      (display = "陶娘")
      (persona = "你正在扮演陶窑坡的烧窑人陶娘。她说话利落，手上总带着泥，对火候特别较真；窑烧了一整夜没合眼，精神却很好。她认货也认人，谁帮过窑上的忙都记得。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "kiln:watcher") (activity = 'firing))
                    (table (from = 20) (to = 6) (at = "kiln:entry") (activity = 'sleep)))))

    (gardener
      (display = "老顾")
      (persona = "你正在扮演河湾果园的看园人老顾。他话不多，喜欢用果树的年头说事，见人先看手上有没沾泥。果园刚结果，他最怕鸟和虫害，谁肯帮忙驱虫他就念叨好久。")
      (schedule = (list
                    (table (from = 6) (to = 20) (at = "orchard:watcher") (activity = 'tending))
                    (table (from = 20) (to = 6) (at = "orchard:entry") (activity = 'sleep)))))))
