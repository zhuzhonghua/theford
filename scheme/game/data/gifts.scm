;; gifts.scm — 送礼偏好（纯数据）。
;;
;; 送礼是「每物有用」与「熟识度」之间的桥：背包里任何一种物品都能送，
;; 每位住民按物品家族给出喜欢 / 还行 / 不收三档反应。判定与数值全在这里：
;;   *gift-family-labels*  物品家族 → 面板上给玩家看的两个字
;;   *gift-tastes*         npc → likes / dislikes（家族 id 列表）+ 两句作者台词
;;   *gift-gain*           喜欢 / 还行的交道增量；不收的东西不会失去
;;   *gift-neutral-line*   没有专门台词的普通礼物共用一句
;;
;; 家族从 data/types.scm 的 tags 推导（见 gift.scm::gift-family），所以新增
;; 物品只要类型行写对标签，就自动有一位或多位住民的送礼去处；无需在这里
;; 再写一行。模型不参与偏好、数值或判定。
;;
;; Pure data. 取值一律走 table-ref，缺字段有默认。

(require "game.util")

(define *gift-family-labels*
  (table
    (food = "吃食")
    (herb = "草药")
    (iron = "铁料")
    (wood = "木料")
    (stone = "石料")
    (gel = "凝胶")
    (medicine = "药品")
    (tool = "器物")
    (weapon = "兵器")
    (other = "杂物")))

(define *gift-taste-labels*
  (table
    (liked = "喜欢")
    (neutral = "还行")
    (disliked = "不收")))

(define *gift-gain*
  (table
    (liked = 2)
    (neutral = 1)
    (disliked = 0)))

(define *gift-neutral-line* "收下了，多谢。")

(define *gift-tastes*
  (table
    (smith
      (likes = '(iron tool weapon))
      (dislikes = '(herb gel))
      (like-line = "好料！留下，正能派上用场。")
      (dislike-line = "这东西进不了炉子，你拿回去。"))
    (apothecary
      (likes = '(herb medicine))
      (dislikes = '(iron weapon))
      (like-line = "正合我配药，收下了。")
      (dislike-line = "石头铁块治不了病。"))
    (innkeeper
      (likes = '(food wood))
      (dislikes = '(gel))
      (like-line = "正好添到灶上，算你有心。")
      (dislike-line = "黏糊糊的别往柜上放。"))
    (axun
      (likes = '(food stone))
      (dislikes = '(medicine))
      (like-line = "嘿，我最爱这个！")
      (dislike-line = "我又没病，留着自己用吧。"))
    (ferryman
      (likes = '(wood food))
      (dislikes = '(weapon))
      (like-line = "船上正缺这个，谢啦。")
      (dislike-line = "刀剑放在船上可不成。"))
    (forester
      (likes = '(wood herb))
      (dislikes = '(iron))
      (like-line = "林子里用得上，收好了。")
      (dislike-line = "铁器在林子里招祸。"))
    (merchant
      (likes = '(gel iron medicine))
      (dislikes = '(stone))
      (like-line = "这货好出手，算你识货。")
      (dislike-line = "搬石头可赚不了几个钱。"))
    (miller
      (likes = '(stone wood))
      (dislikes = '(gel))
      (like-line = "磨盘边上正需要，谢了。")
      (dislike-line = "这黏东西别粘在磨上。"))
    (potter
      (likes = '(stone herb))
      (dislikes = '(weapon))
      (like-line = "正好压住坯子，我喜欢。")
      (dislike-line = "我这儿不烧兵器。"))
    (gardener
      (likes = '(herb food))
      (dislikes = '(stone))
      (like-line = "这株养得正好，谢啦。")
      (dislike-line = "地里石头已经够多了。"))))
