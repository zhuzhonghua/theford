;; types.scm — the is-a hierarchy of things in the world.
;;
;; Type ids are slash paths (item/tool/axe, as symbols), so the hierarchy is
;; encoded in the id itself. `is-a` is therefore a prefix check on the path: a
;; type is-a its ancestor when the ancestor is the type itself or a strict
;; prefix followed by "/".
;;
;; Each type carries default `props`, `tags`, and an optional `sprite` /
;; `solid`. Inheritance (merging props/tags down the chain) is left for the
;; rule/engine phases; this file only defines the nodes and answers is-a.
;;
;; Data DSL: `table` (util.scm); `props` nests another table.

(require "game.util")

;; Type registry: id -> table of (name tags props sprite solid).
(define *types*
  (table
    (actor/person/villager
      (name = "villager")
      (tags = '("faction:folk")))
    ;; The player is a real entity in the registry so a bite is just a strike
    ;; whose target happens to be "player" — no special case in the rule engine.
    ;; Its hp survives map travel (entities.scm) and resets on a hot reload.
    (actor/person/player
      (name = "你")
      (tags = '("person" "player" "faction:folk"))
      (props = (table
                 (hp = 10)
                 (maxHp = 10))))
    ;; Wild creatures are one base type plus per-species data rows. A row carries
    ;; the numbers the rule engine reads (hp / atk / xp / loot) and the lines the
    ;; player sees (bite-line / death-line); the body (speed, sight, leash, bite
    ;; cadence) stays in Godot, because that is where movement and geometry live.
    ;; Adding a species is a row here plus a spawn in the map data — the bite and
    ;; death rules are hosted on the base type and stay untouched.
    (actor/creature
      (name = "creature")
      (tags = '("creature" "faction:wild")))
    ;; The village slime is the tutorial pest: it bites, it drops gel, but it
    ;; hands out no xp — the dangerous maps are where experience comes from.
    ;; `body` declares the movement geometry Godot applies to the sprite:
    ;; speed (px/s), sight / leash / bite-reach (px), bite-cooldown (s).
    ;; Keeping it on the type row means a new species is one row defining both
    ;; its combat numbers and how it moves; the body script has no species list.
    (actor/creature/slime
      (name = "史莱姆")
      (tags = '("slime" "faction:wild"))
      (sprite = "creature:slime")
      (body = (table
                (speed = 28)
                (sight = 64)
                (leash = 80)
                (biteReach = 18)
                (biteCooldown = 1.4)))
      (props = (table
                 (hp = 8)
                 (maxHp = 8)
                 (atk = 1)
                 (xp = 0)
                 (drop-type = 'item/material/gel)
                 (drop-count = 1)
                 (bite-line = "史莱姆咬了你一口！")
                 (death-line = "史莱姆化作一滩凝胶。"))))
    ;; A swift low-hp flier of the mist paths: two axe blows, worth a little xp.
    ;; Fast and sharp-eyed, it notices the player from far off and closes in
    ;; quickly, but it is fragile and keeps a wider leash than the ground folk.
    (actor/creature/bat
      (name = "雾蝙蝠")
      (tags = '("bat" "faction:wild" "flying"))
      (sprite = "creature:bat")
      (body = (table
                (speed = 46)
                (sight = 96)
                (leash = 112)
                (biteReach = 16)
                (biteCooldown = 1.1)))
      (props = (table
                 (hp = 5)
                 (maxHp = 5)
                 (atk = 1)
                 (xp = 3)
                 (drop-type = 'item/material/gel)
                 (drop-count = 1)
                 (bite-line = "雾蝙蝠咬了你一口！")
                 (death-line = "雾蝙蝠化作一缕灰烬。"))))
    ;; The old ford's tank: it takes a real weapon and a level or two, hits
    ;; harder than a slime, and pays the best xp of the three. Slow, short-sighted
    ;; and home-bound — it cannot chase, but its cap reaches further and it bites
    ;; less often; getting close is the price of the best reward on the map.
    (actor/creature/mushroom
      (name = "毒伞菇")
      (tags = '("mushroom" "faction:wild" "plant"))
      (sprite = "creature:mushroom")
      (body = (table
                (speed = 16)
                (sight = 48)
                (leash = 64)
                (biteReach = 22)
                (biteCooldown = 2.0)))
      (props = (table
                 (hp = 12)
                 (maxHp = 12)
                 (atk = 2)
                 (xp = 8)
                 (drop-type = 'item/material/gel)
                 (drop-count = 2)
                 (bite-line = "毒伞菇咬了你一口！")
                 (death-line = "毒伞菇化作一堆孢子。"))))
    (item/tool
      (name = "tool")
      (tags = '("tool")))
    (item/tool/axe
      (name = "斧头")
      (tags = '("tool:axe"))
      (sprite = "item:axe")
      (props = (table
                 (power = 3))))
    ;; Reforging at the anvil: the plain axe is the base, not a thing you must
    ;; build from scratch. A wooden handle plus iron turns it into a better
    ;; tool, so the recipe can never ask for wood the player cannot cut yet.
    (item/tool/iron-axe
      (name = "铁斧")
      (tags = '("tool:axe" "tool:iron-axe"))
      (sprite = "item:iron-axe")
      (station = 'anvil)
      (makeup = '((item/tool/axe 1) (item/material/log 1) (item/material/ore 2)))
      (props = (table
                 (power = 4))))
    (item/material
      (name = "material")
      (tags = '("material")))
    (item/material/ore
      (name = "铁矿石")
      (tags = '("ore" "material:iron"))
      (sprite = "item:ore")
      (props = (table
                 (material = "iron"))))
    (item/material/log
      (name = "木头")
      (tags = '("wooden" "flammable"))
      (sprite = "item:log")
      (props = (table
                 (material = "wood"))))
    (item/material/stone
      (name = "石头")
      (tags = '("stone"))
      (sprite = "item:stone")
      (props = (table
                 (material = "stone"))))
    (item/material/gel
      (name = "凝胶")
      (tags = '("gelatinous"))
      (sprite = "item:gel"))
    (item/material/herb
      (name = "草药")
      (tags = '("herb" "material:herb"))
      (sprite = "item:herb"))
    ;; Consumables carry their on-use effect as data: `heal` is how much health
    ;; game:consume restores. Adding a pie or a potion is one more type row —
    ;; no new rule, panel or RPC. The effect never touches quest/fact state.
    (item/food/meat
      (name = "干粮")
      (tags = '("food"))
      (sprite = "item:meat")
      (props = (table
                 (heal = 3))))
    ;; Medicine is the second consumable family: the bag panel routes clicks on
    ;; both `item/food/` and `item/medicine/` cells to game:consume, and the
    ;; strength still comes only from this row's `heal`.
    (item/medicine
      (name = "medicine")
      (tags = '("medicine")))
    (item/medicine/salve
      (name = "药膏")
      (tags = '("medicine" "salve"))
      (sprite = "item:salve")
      ;; Gel from creature drops plus a herb makes a fresh salve at 陈婆's
      ;; mortar. This is the repeatable sink: salve is consumed, gel keeps
      ;; coming back from hunts.
      (station = 'mortar)
      (makeup = '((item/material/gel 1) (item/material/herb 1)))
      (props = (table
                 (heal = 5))))
    (item/weapon
      (name = "weapon")
      (tags = '("weapon")))
    (item/weapon/iron-sword
      (name = "铁剑")
      (tags = '("weapon:sword"))
      (sprite = "item:sword")
      ;; Craftable at the anvil: three ore and one gel. Slime gel quenches
      ;; the blade, so creature drops feed the forge instead of sitting in
      ;; the bag as a dead number.
      (station = 'anvil)
      (makeup = '((item/material/ore 3) (item/material/gel 1)))
      (props = (table
                 (power = 4))))
    (fixture/tree
      (name = "树")
      (tags = '("plant" "tree" "flammable" "wooden" "solid"))
      (solid = #t)
      (props = (table
                 (material = "wood")
                 (maxHp = 6)
                 (hp = 6))))
    (fixture/stump
      (name = "树桩")
      (tags = '("wooden" "flammable"))
      (solid = #f)
      ;; stage: what a transformed thing becomes again, and after how many
      ;; ticks (9600 = 16 game hours, matching the reference terrain data).
      (stage = (table
                  (into = 'fixture/tree)
                  (lasts = 9600)
                  (fx = "leaves"))))
    (fixture/container/chest
      (name = "箱子")
      (tags = '("wooden" "flammable"))
      (sprite = "fixture:chest")
      (props = (table
                 (capacity = 8))))
    (fixture/sign
      (name = "木牌")
      (tags = '("wooden" "readable"))
      (solid = #t)
      (sprite = "fixture:sign")
      (props = (table
                 (handsRange = 2))))
    ;; The village notice board posts the day's commissions. It is a station
    ;; fixture, not a readable sign: E opens the commission panel and the day's
    ;; rows come from commission.scm.
    (fixture/board
      (name = "委托板")
      (tags = '("wooden" "board" "workbench")))
    ;; Clues are authored interactables for the three-act story. They carry no
    ;; collision; E on one fires the same handle event as a sign.
    (fixture/clue
      (name = "clue")
      (tags = '("clue" "readable")))
    (fixture/clue/mud
      (name = "河滩泥印")
      (tags = '("clue" "mud")))
    (fixture/clue/rope
      (name = "断缆")
      (tags = '("clue" "rope")))
    (fixture/clue/winch
      (name = "绞盘")
      (tags = '("clue" "rope")))
    ;; A real authored landmark in the village square. It has no authored rule
    ;; on purpose: E on it is the first undefined event in normal play, so the
    ;; player can watch the world learn a rule for it.
    (fixture/stele
      (name = "渡口石碑")
      (tags = '("stone" "readable" "ferry"))
      (sprite = "item:stone"))
    ;; A fog-woods landmark on generated maps. Not an obstacle group member,
    ;; so the entity registry keeps its own type; E reaches it through the
    ;; interactable group and it has no authored rule.
    (fixture/ancient-tree
      (name = "雾林古树")
      (tags = '("tree" "ancient" "readable")))
    (fixture/furniture
      (name = "furniture")
      (tags = '("wooden"))
      (solid = #t))
    (fixture/furniture/bed
      (name = "bed")
      (tags = '("cloth"))
      (solid = #f)
      (sprite = "fixture:bed")
      (props = (table
                 (handsRange = 0))))
    (fixture/furniture/table
      (name = "table")
      (tags = '("surface"))
      (sprite = "fixture:table"))
    ;; The apothecary's mortar is the second crafting station. Same data
    ;; contract as the anvil: `fixture/mortar` names the station, and any
    ;; recipe with `(station = 'mortar)` shows up here.
    (fixture/mortar
      (name = "药臼")
      (tags = '("stone" "workbench")))
    ;; The smithy anvil is both scenery and a crafting station: its type name
    ;; labels the craft panel, and `(station = 'anvil)` on a type makes that
    ;; type craftable here (see craft.scm).
    (fixture/anvil
      (name = "铁砧")
      (tags = '("stone" "workbench")))))

;; (type-get id) — the table for a registered type, or #f. `id` is a symbol.
(define (type-get id)
  (table-ref *types* id))

;; Accessors with structural defaults: callers may use a type id that is not
;; registered (the rule engine treats an unregistered id as a leaf type).
(define (type-field id key default)
  (let ((t (type-get id)))
    (if t (table-ref t key default) default)))

(define (type-name id)
  (type-field id 'name (symbol->string id)))

(define (type-tags id)
  (type-field id 'tags '()))

(define (type-has-tag? id tag)
  (if (member tag (type-tags id)) #t #f))

;; Default props as a hash table (or #f).
(define (type-props id)
  (type-field id 'props #f))

(define (type-prop id key default)
  (let ((p (type-props id)))
    (if p (table-ref p key default) default)))

;; A creature's `body` table (movement geometry) lives on the species row, not
;; in the Godot script: `creature.gd` fetches it once at scene-build time so the
;; body script never needs a species list. Geometry stays with Godot in the end —
;; this is only the declaration of the numbers Godot should apply.
(define (type-body id)
  (type-field id 'body #f))

;; (game:creature-body type-id) → (speed sight leash biteReach biteCooldown name)
;; A flat, bridge-marshalable row of numbers plus the species display name.
;; Unknown types return #f so the caller keeps the script's exported defaults.
(define (game:creature-body type-id)
  (let* ((id (string->symbol type-id))
         (b (type-body id)))
    (if b
        (list (table-ref b 'speed 28)
              (table-ref b 'sight 64)
              (table-ref b 'leash 80)
              (table-ref b 'biteReach 18)
              (table-ref b 'biteCooldown 1.4)
              (type-name id))
        #f)))

;; A stage table (into/lasts/fx) for things that regrow after a transform.
(define (type-stage id)
  (type-field id 'stage #f))

;; Health of a freshly registered thing, from its type's props.
(define (type-hp id)
  (let ((p (type-props id)))
    (if p
        (or (table-ref p 'hp #f) (table-ref p 'maxHp 0))
        0)))

;; (is-a type ancestor) — true when `ancestor` is `type` itself or a strict
;; path prefix (i.e. an ancestor node). Both ids are symbols.
;; Uses string-index from util.scm; a hit at position 0 means prefix.
(define (is-a type ancestor)
  (or (eq? type ancestor)
      (equal? (string-index (symbol->string type)
                            (string-append (symbol->string ancestor) "/"))
              0)))

;; (game:debug-is-a type ancestor) — bridge-visible is-a for the 1.4 smoke
;; test. Ids arrive from GDScript as strings; convert once here.
;;   (game:debug-is-a "item/material/ore" "item/material") → #t
(define (game:debug-is-a type ancestor)
  (is-a (string->symbol type) (string->symbol ancestor)))

;; (game:debug-types) — whole registry, for the data-loading smoke test.
(define (game:debug-types)
  *types*)
